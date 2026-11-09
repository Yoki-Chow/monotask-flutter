import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';
import 'enums.dart';

/// 判断归类的五选目标，唯一合法入口形态（judge.md 归类选择器）。
sealed class ClassifyTarget {
  const ClassifyTarget();
}

class ToAction extends ClassifyTarget {
  const ToAction();
}

/// 选「项目」：条目定义为行动（kind = action）并挂为 parentID 项目的子行动。
class ToProjectAction extends ClassifyTarget {
  final String projectID;
  const ToProjectAction(this.projectID);
}

class ToWaiting extends ClassifyTarget {
  const ToWaiting();
}

class ToSomeday extends ClassifyTarget {
  const ToSomeday();
}

class ToTrash extends ClassifyTarget {
  const ToTrash();
}

/// 状态迁移单点收敛：UI 各处发起的同类迁移走同一入口（contracts/schema.md）。
/// 每次迁移在事务内落库并打 hlc + updatedAt。
class TransitionService {
  final AppDatabase db;
  final int Function() _nowMillis;

  TransitionService(this.db, {int Function()? nowMillis})
    : _nowMillis = nowMillis ?? _defaultNow;

  static int _defaultNow() => DateTime.now().millisecondsSinceEpoch;

  Future<TaskItem> _reload(String id) async {
    final item = await db.taskItemById(id);
    if (item == null) {
      throw StateError('task_item $id vanished inside transition');
    }
    return item;
  }

  /// 判断归类：单条落库，确认即写。
  Future<TaskItem> classify(String id, ClassifyTarget target) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.kind != Kind.inbox || item.status != Status.inbox) {
        throw StateError(
          'classify only from inbox, got ${item.kind}/${item.status}',
        );
      }

      switch (target) {
        case ToAction():
          await _patch(id, kind: Value(Kind.action), status: Value(Status.active));
        case ToProjectAction(:final projectID):
          final project = await _reload(projectID);
          if (project.kind != Kind.project) {
            throw StateError(
              'classify target is not a project: $projectID (${project.kind})',
            );
          }
          await _patch(
            id,
            kind: Value(Kind.action),
            status: Value(Status.active),
            parentID: Value(projectID),
          );
        case ToWaiting():
          await _patch(id, kind: Value(Kind.waiting), status: Value(Status.active));
        case ToSomeday():
          await _patch(id, kind: Value(Kind.someday), status: Value(Status.active));
        case ToTrash():
          await _patch(
            id,
            status: Value(Status.trashed),
            trashedAt: Value(_nowMillis()),
          );
      }
      return _reload(id);
    });
  }

  /// 回炉 / 撤回共用端点：清 scheduledAt、脱离 parentID，trashed 清空。
  /// 撤回 = 归类的显式反向迁移（judge.md），回炉 = 活跃条目回 inbox（schema.md）。
  /// 项目回炉时子行动挂载一并脱离（projects.md demote-to-inbox）。
  Future<TaskItem> toInbox(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.active && item.status != Status.trashed) {
        throw StateError(
          'toInbox only from active/trashed, got ${item.status}',
        );
      }
      await _patch(
        id,
        kind: Value(Kind.inbox),
        status: Value(Status.inbox),
        parentID: const Value(null),
        scheduledAt: const Value(null),
        trashedAt: const Value(null),
      );
      if (item.kind == Kind.project) {
        await db.customStatement(
          'UPDATE task_items '
          'SET parentID = NULL, hlc = ?, updatedAt = ? '
          'WHERE parentID = ?',
          [db.hlcClock.tick().value, _nowMillis(), id],
        );
      }
      return _reload(id);
    });
  }

  /// 完成：active → completed；周期循环旧实例直达 archived 并派生新实例。
  /// 返回旧实例终态；recurring 时新实例在同一事务内落库。
  Future<TaskItem> complete(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.active) {
        throw StateError('complete only from active, got ${item.status}');
      }

      final isRecurring = item.recurrenceDays != null;
      await _patch(
        id,
        status: Value(isRecurring ? Status.archived : Status.completed),
      );

      if (isRecurring) {
        final completion = _nowMillis();
        final newId = const Uuid().v4();
        await db.into(db.taskItems).insert(
          TaskItemsCompanion.insert(
            id: newId,
            kind: Kind.action,
            title: item.title,
            note: Value(item.note),
            parentID: Value(item.parentID),
            status: Status.active,
            scheduledAt: Value(
              completion + item.recurrenceDays! * 24 * 60 * 60 * 1000,
            ),
            estimatedMinutes: Value(item.estimatedMinutes),
            recurrenceDays: Value(item.recurrenceDays),
            hlc: db.hlcClock.tick().value,
            updatedAt: _nowMillis(),
          ),
        );
        await db.customStatement(
          'INSERT INTO item_tags (itemID, tagID, hlc, updatedAt) '
          'SELECT ?, tagID, ?, ? FROM item_tags WHERE itemID = ?',
          [
            newId,
            db.hlcClock.tick().value,
            _nowMillis(),
            id,
          ],
        );
      }
      return _reload(id);
    });
  }

  /// 归档：completed → archived（自动或手动同入口）。
  Future<TaskItem> archive(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.completed) {
        throw StateError('archive only from completed, got ${item.status}');
      }
      await _patch(id, status: Value(Status.archived));
      return _reload(id);
    });
  }

  /// 恢复：archived → 原盒子原挂载（kind/parentID 归档期间不动，原路回 active）。
  Future<TaskItem> restore(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.archived) {
        throw StateError('restore only from archived, got ${item.status}');
      }
      await _patch(id, status: Value(Status.active));
      return _reload(id);
    });
  }

  /// 删除（软）：status → trashed + trashedAt。物理删除只发生在回收站到期 + purge 门控后。
  Future<TaskItem> trash(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status == Status.archived) {
        throw StateError('archived items must restore before trash');
      }
      if (item.status == Status.trashed) {
        return item;
      }
      await _patch(
        id,
        status: Value(Status.trashed),
        trashedAt: Value(_nowMillis()),
      );
      return _reload(id);
    });
  }

  // Value.absent() = 不动该列，Value(null) = 清空；hlc/updatedAt 每次必打。
  Future<void> _patch(
    String id, {
    Value<Kind> kind = const Value.absent(),
    Value<Status> status = const Value.absent(),
    Value<String?> parentID = const Value.absent(),
    Value<int?> scheduledAt = const Value.absent(),
    Value<int?> trashedAt = const Value.absent(),
  }) async {
    await (db.update(db.taskItems)..where((t) => t.id.equals(id))).write(
      TaskItemsCompanion(
        kind: kind,
        status: status,
        parentID: parentID,
        scheduledAt: scheduledAt,
        trashedAt: trashedAt,
        hlc: Value(db.hlcClock.tick().value),
        updatedAt: Value(_nowMillis()),
      ),
    );
  }
}
