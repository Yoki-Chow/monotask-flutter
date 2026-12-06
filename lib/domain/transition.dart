import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';
import 'app_clock.dart';
import 'enums.dart';

/// 判断归类的目标，唯一合法入口形态（judge.md 归类选择器 + 引导模式终点）。
sealed class ClassifyTarget {
  const ClassifyTarget();
}

class ToAction extends ClassifyTarget {
  /// 延迟执行选了日期 = 带日程行动（schema.md：日程是 action 的投影，不是 kind）。
  final int? scheduledAt;
  const ToAction({this.scheduledAt});
}

/// 选「项目」：条目定义为行动（kind = action）并挂为 parentID 项目的子行动。
class ToProjectAction extends ClassifyTarget {
  final String projectID;
  final int? scheduledAt;
  const ToProjectAction(this.projectID, {this.scheduledAt});
}

class ToWaiting extends ClassifyTarget {
  const ToWaiting();
}

class ToSomeday extends ClassifyTarget {
  const ToSomeday();
}

/// 引导 Q1b「参考资料」：判断是 kind = reference 的唯一到达路径（judge.md）。
class ToReference extends ClassifyTarget {
  const ToReference();
}

/// 「项目 → 新建」/ 引导多步骤：卡片本身转为项目容器（id/title 不变，标题即项目名），
/// 不是把卡片挂到新项目下当子行动（judge.md Gotchas）。
class ToNewProject extends ClassifyTarget {
  const ToNewProject();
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

  static int _defaultNow() => appNow().millisecondsSinceEpoch;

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
        case ToAction(:final scheduledAt):
          await _patch(
            id,
            kind: Value(Kind.action),
            status: Value(Status.active),
            scheduledAt: _nullableOrAbsent(scheduledAt),
          );
        case ToProjectAction(:final projectID, :final scheduledAt):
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
            scheduledAt: _nullableOrAbsent(scheduledAt),
          );
        case ToWaiting():
          await _patch(id, kind: Value(Kind.waiting), status: Value(Status.active));
        case ToSomeday():
          await _patch(id, kind: Value(Kind.someday), status: Value(Status.active));
        case ToReference():
          await _patch(id, kind: Value(Kind.reference), status: Value(Status.active));
        case ToNewProject():
          await _patch(id, kind: Value(Kind.project), status: Value(Status.active));
        case ToTrash():
          await _patch(
            id,
            status: Value(Status.trashed),
            trashedAt: Value(_nowMillis()),
            statusBeforeTrash: Value(item.status.name),
          );
      }
      return _reload(id);
    });
  }

  /// 引导「立即执行 → 完成」：归类 + 完成同事务一次过卡（judge.md Gotchas：
  /// 判断里唯一一次过卡改两次状态的路径）。inbox 卡无 recurrenceDays，
  /// 不走 complete 的周期派生；完成停在 completed，不接自动归档，
  /// 撤回依赖 toInbox 放行的 completed（从已完成直达收件箱）。
  /// projectID 非空 = 挂为该项目的已完成子行动（不能新建项目，judge.md）。
  Future<TaskItem> classifyAndComplete(String id, {String? projectID}) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.kind != Kind.inbox || item.status != Status.inbox) {
        throw StateError(
          'classifyAndComplete only from inbox, got ${item.kind}/${item.status}',
        );
      }
      if (projectID != null) {
        final project = await _reload(projectID);
        if (project.kind != Kind.project) {
          throw StateError(
            'classifyAndComplete target is not a project: $projectID (${project.kind})',
          );
        }
      }
      await _patch(
        id,
        kind: Value(Kind.action),
        status: Value(Status.completed),
        parentID:
            projectID == null ? const Value.absent() : Value(projectID),
      );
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
      if (item.status != Status.active &&
          item.status != Status.trashed &&
          item.status != Status.completed) {
        throw StateError(
          'toInbox only from active/trashed/completed, got ${item.status}',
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
      final completion = _nowMillis();
      await _patch(
        id,
        status: Value(isRecurring ? Status.archived : Status.completed),
        // 循环旧实例直达 archived（schema.md），归档时间一并落列。
        archivedAt: isRecurring ? Value(completion) : const Value.absent(),
      );

      if (isRecurring) {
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
            // 前驱指针（schema.md / AC-ACT-4）：后继指回旧实例，序列补偿靠它判定。
            spawnedFromID: Value(id),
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
      await _patch(
        id,
        status: Value(Status.archived),
        archivedAt: Value(_nowMillis()),
      );
      return _reload(id);
    });
  }

  /// 补挂 / 更换项目（actions.md attach-project）：只改 parentID，kind / status 不动。
  /// projectID 为空 = 脱离项目成为独立行动；目标必须是存活项目。
  Future<TaskItem> moveToProject(String id, String? projectID) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.active || item.kind == Kind.project) {
        throw StateError(
          'moveToProject only for active non-project items, '
          'got ${item.kind}/${item.status}',
        );
      }
      if (projectID != null) {
        final project = await _reload(projectID);
        if (project.kind != Kind.project ||
            project.status == Status.trashed ||
            project.status == Status.archived) {
          throw StateError(
            'moveToProject target is not a live project: $projectID '
            '(${project.kind}/${project.status})',
          );
        }
      }
      await _patch(id, parentID: Value(projectID));
      return _reload(id);
    });
  }

  /// 恢复：archived → 原盒子原挂载（kind/parentID 归档期间不动，原路回 active）。
  /// 循环旧实例按序列规则恢复（AC-ARC-7 / actions.md complete-hold）：序列末端
  /// 可恢复（同 [undoRecurringComplete]：本实例回 active，后继软删进回收站）；
  /// 更早实例不可恢复，抛 StateError 由调用方拒绝 / 跳过并点名。
  Future<TaskItem> restore(String id) async {
    await db.ensureReady();
    final existing = await db.taskItemById(id);
    if (existing != null && existing.recurrenceDays != null) {
      return undoRecurringComplete(id);
    }
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.archived) {
        throw StateError('restore only from archived, got ${item.status}');
      }
      // 原路恢复清归档时间（archive.md：恢复后状态回活跃、清归档时间）。
      await _patch(
        id,
        status: Value(Status.active),
        archivedAt: const Value(null),
      );
      return _reload(id);
    });
  }

  /// 完成撤销补偿（actions.md complete-hold，显示已完成开启档同款反向迁移）：
  /// 自动归档下 archived → active（同恢复迁移，清归档时间），手动归档下
  /// completed → active；kind / parentID / scheduledAt / 标签不动。
  /// 循环实例走 [undoRecurringComplete] 的序列规则，不进这里。
  Future<TaskItem> undoComplete(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      switch (item.status) {
        case Status.archived:
          await _patch(
            id,
            status: Value(Status.active),
            archivedAt: const Value(null),
          );
        case Status.completed:
          await _patch(id, status: Value(Status.active));
        default:
          throw StateError(
            'undoComplete only from completed/archived, got ${item.status}',
          );
      }
      return _reload(id);
    });
  }

  /// 归档里循环旧实例的恢复是否被序列规则拒绝（UI-ARC-4 禁用态的判定来源）：
  /// 序列末端（spawnedFromID 指向它的 active 后继恰一条）可恢复；更早实例、
  /// 后继已结清、回收站恢复造成的双活跃 zombie 都被拒绝。非循环条目恒为 false。
  Future<bool> recurringRestoreBlocked(String id) async {
    await db.ensureReady();
    final item = await db.taskItemById(id);
    if (item == null || item.recurrenceDays == null) return false;
    return (await _activeSuccessors(id)).length != 1;
  }

  /// spawnedFromID 指向 [id] 且仍为 active 的后继实例。
  Future<List<TaskItem>> _activeSuccessors(String id) =>
      (db.select(db.taskItems)
            ..where(
              (t) =>
                  t.spawnedFromID.equals(id) &
                  t.status.equalsValue(Status.active),
            ))
          .get();

  /// 循环实例的完成补偿（actions.md 序列规则）：只有序列末端可补偿——
  /// 「序列末端」= spawnedFromID 指向它的后继实例仍为 active。补偿 = 本实例
  /// 回 active（清归档时间），后继软删进回收站（系统回滚，不经用户确认，
  /// statusBeforeTrash = active，回收站内可恢复）。没有恰好一个 active 后继
  /// （历史物化的后继没有前驱指针 / 后继已结清 / 同批 zombie）视为不可补偿，
  /// 抛 StateError 由调用方跳过并点名。
  Future<TaskItem> undoRecurringComplete(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.recurrenceDays == null) {
        throw StateError('undoRecurringComplete only for recurring instances');
      }
      final successors = await _activeSuccessors(id);
      if (successors.length != 1) {
        throw StateError(
          'undoRecurringComplete: $id is not a sequence end '
          '(${successors.length} active successors)',
        );
      }
      await _patch(
        id,
        status: Value(Status.active),
        archivedAt: const Value(null),
      );
      await _patch(
        successors.single.id,
        status: Value(Status.trashed),
        trashedAt: Value(_nowMillis()),
        statusBeforeTrash: Value(Status.active.name),
      );
      return _reload(id);
    });
  }

  /// 删除（软）：status → trashed + trashedAt，statusBeforeTrash 记删除前状态
  ///（含 archived，回收站恢复按它回原状态）。物理删除只发生在回收站到期 + purge 门控后。
  /// 删除项目时，项目与在场的子行动同事务进回收站（schema.md 删除迁移），
  /// 同一批写同一个 trashedAt（P8：回收站恢复靠它区分是否同批）；
  /// 已单独删除的子行动不重复写。
  Future<TaskItem> trash(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status == Status.trashed) {
        return item;
      }
      final trashedAt = _nowMillis();
      await _patch(
        id,
        status: Value(Status.trashed),
        trashedAt: Value(trashedAt),
        statusBeforeTrash: Value(item.status.name),
      );
      if (item.kind == Kind.project) {
        await _trashProjectChildren(id, trashedAt);
      }
      return _reload(id);
    });
  }

  /// 项目删除的级联：在场子行动（status != trashed）同事务跟进回收站，
  /// 与项目写同一个 trashedAt，各自记 statusBeforeTrash；
  /// 先被单独删除的不动（AC-BOX-9）。
  Future<void> _trashProjectChildren(String projectID, int trashedAt) async {
    final children =
        await (db.select(
          db.taskItems,
        )..where((t) => t.parentID.equals(projectID))).get();
    for (final child in children) {
      if (child.status == Status.trashed) continue;
      await _patch(
        child.id,
        status: Value(Status.trashed),
        trashedAt: Value(trashedAt),
        statusBeforeTrash: Value(child.status.name),
      );
    }
  }

  /// 回收站恢复（schema.md「回收站恢复」）：trashed → statusBeforeTrash（删除前
  /// 状态），清 trashedAt 与 statusBeforeTrash；kind 与 parentID 删除时没动，
  /// 恢复即回原处（项目回项目列表、子行动回所属项目下、其余回删除前所在盒子，
  /// 归档条目回归档时间线）。statusBeforeTrash 为空（v3 迁移前的旧行）按
  /// glossary「trashed 回 active」兜底。恢复项目时，同批进回收站（同一 trashedAt）
  /// 的子行动一起恢复；先被单独删除（trashedAt 不同）的不跟随，留在回收站
  ///（AC-BOX-8/9，UX-BOX-7）。
  Future<TaskItem> restoreFromTrash(String id) async {
    await db.ensureReady();
    return db.transaction(() async {
      final item = await _reload(id);
      if (item.status != Status.trashed) {
        throw StateError(
          'restoreFromTrash only from trashed, got ${item.status}',
        );
      }
      await _restoreOne(id, item.statusBeforeTrash);
      if (item.kind == Kind.project && item.trashedAt != null) {
        final children = await (db.select(db.taskItems)..where((t) =>
              t.parentID.equals(id) &
              t.status.equalsValue(Status.trashed) &
              t.trashedAt.equals(item.trashedAt!)))
            .get();
        for (final child in children) {
          await _restoreOne(child.id, child.statusBeforeTrash);
        }
      }
      return _reload(id);
    });
  }

  Future<void> _restoreOne(String id, String? statusBeforeTrash) async {
    final status = statusBeforeTrash == null
        ? Status.active
        : Status.values.byName(statusBeforeTrash);
    await _patch(
      id,
      status: Value(status),
      trashedAt: const Value(null),
      statusBeforeTrash: const Value(null),
    );
  }

  // Value.absent() = 不动该列，Value(null) = 清空；hlc/updatedAt 每次必打。
  static Value<int> _nullableOrAbsent(int? millis) =>
      millis == null ? const Value.absent() : Value(millis);

  Future<void> _patch(
    String id, {
    Value<Kind> kind = const Value.absent(),
    Value<Status> status = const Value.absent(),
    Value<String?> parentID = const Value.absent(),
    Value<int?> scheduledAt = const Value.absent(),
    Value<int?> trashedAt = const Value.absent(),
    Value<int?> archivedAt = const Value.absent(),
    Value<String?> statusBeforeTrash = const Value.absent(),
  }) async {
    await (db.update(db.taskItems)..where((t) => t.id.equals(id))).write(
      TaskItemsCompanion(
        kind: kind,
        status: status,
        parentID: parentID,
        scheduledAt: scheduledAt,
        trashedAt: trashedAt,
        archivedAt: archivedAt,
        statusBeforeTrash: statusBeforeTrash,
        hlc: Value(db.hlcClock.tick().value),
        updatedAt: Value(_nowMillis()),
      ),
    );
  }
}
