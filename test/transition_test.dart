import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';

void main() {
  late AppDatabase db;
  late TransitionService tx;
  var now = 1700000000000;

  setUp(() {
    db = AppDatabase.memory();
    now = 1700000000000;
    tx = TransitionService(db, nowMillis: () => now);
  });

  tearDown(() async {
    await db.close();
  });

  Future<TaskItem> seedItem({
    required String id,
    Kind kind = Kind.inbox,
    Status status = Status.inbox,
    String? parentID,
    int? scheduledAt,
    int? recurrenceDays,
  }) async {
    await db.ensureReady();
    await db.into(db.taskItems).insert(
      TaskItemsCompanion.insert(
        id: id,
        kind: kind,
        title: 'T-$id',
        parentID: drift.Value(parentID),
        status: status,
        scheduledAt: drift.Value(scheduledAt),
        recurrenceDays: drift.Value(recurrenceDays),
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );
    return (await db.taskItemById(id))!;
  }

  test('classify to action: independent active action, hlc advances', () async {
    final captured = await db.captureInboxItem(title: '写周报');
    final before = captured.hlc;

    final result = await tx.classify(captured.id, const ToAction());

    expect(result.kind, Kind.action);
    expect(result.status, Status.active);
    expect(result.parentID, isNull);
    expect(result.hlc.compareTo(before), greaterThan(0));

    final inbox = await db.watchInbox().first;
    expect(inbox.where((i) => i.id == captured.id), isEmpty);
  });

  test('classify to project action: mounts under project', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(id: 'inbox-1');

    final result = await tx.classify(item.id, const ToProjectAction('proj-1'));

    expect(result.kind, Kind.action);
    expect(result.parentID, 'proj-1');
    expect(result.status, Status.active);
  });

  test('classify to waiting and someday set kind', () async {
    final a = await seedItem(id: 'w-1');
    final b = await seedItem(id: 's-1');

    expect((await tx.classify(a.id, const ToWaiting())).kind, Kind.waiting);
    expect((await tx.classify(b.id, const ToSomeday())).kind, Kind.someday);
  });

  test('classify to trash: status trashed + trashedAt stamped, kind untouched', () async {
    final item = await seedItem(id: 't-1');

    final result = await tx.classify(item.id, const ToTrash());

    expect(result.status, Status.trashed);
    expect(result.trashedAt, now);
    expect(result.kind, Kind.inbox);
    expect(result.statusBeforeTrash, 'inbox',
        reason: '删除写 statusBeforeTrash（schema.md），回收站恢复写回用');
  });

  test('classify rejects non-inbox items', () async {
    final item = await seedItem(id: 'x-1', kind: Kind.action, status: Status.active);
    await expectLater(
      tx.classify(item.id, const ToAction()),
      throwsA(isA<StateError>()),
    );
  });

  test('toInbox clears scheduledAt and parentID (回炉 / 撤回)', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
      scheduledAt: 12345,
    );

    final result = await tx.toInbox(item.id);

    expect(result.kind, Kind.inbox);
    expect(result.status, Status.inbox);
    expect(result.parentID, isNull);
    expect(result.scheduledAt, isNull);
    expect(result.trashedAt, isNull);
  });

  test('complete keeps parentID/scheduledAt and sets completed', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
      scheduledAt: 999,
    );

    final result = await tx.complete(item.id);

    expect(result.status, Status.completed);
    expect(result.parentID, 'proj-1');
    expect(result.scheduledAt, 999);
  });

  test('complete recurring: old → archived, new instance derived +N days, tags copied', () async {
    await db.ensureReady();
    await db.into(db.tags).insert(
      TagsCompanion.insert(
        id: 'tag-1',
        name: '在家中',
        isGroup: false,
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );
    final item = await seedItem(
      id: 'r-1',
      kind: Kind.action,
      status: Status.active,
      scheduledAt: now,
      recurrenceDays: 7,
    );
    await db.into(db.itemTags).insert(
      ItemTagsCompanion.insert(
        itemID: item.id,
        tagID: 'tag-1',
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );

    final old = await tx.complete(item.id);
    expect(old.status, Status.archived);
    expect(old.archivedAt, now,
        reason: '循环旧实例直达 archived，归档时间一并落列');

    final children = await db.customSelect(
      'SELECT * FROM task_items WHERE id != ? AND title = ?',
      variables: [
        drift.Variable.withString(item.id),
        drift.Variable.withString(item.title),
      ],
    ).get();
    expect(children, hasLength(1));
    final row = children.single;
    final newId = row.read<String>('id');
    expect(newId, isNot(item.id));
    expect(row.read<String>('status'), 'active');
    expect(row.read<int>('scheduledAt'), now + 7 * 24 * 60 * 60 * 1000);
    expect(row.read<int?>('recurrenceDays'), 7);

    final tagRows = await db.customSelect(
      'SELECT tagID FROM item_tags WHERE itemID = ?',
      variables: [drift.Variable.withString(newId)],
    ).get();
    expect(tagRows.map((r) => r.read<String>('tagID')), ['tag-1']);
  });

  /// 循环链上某实例当前 active 后继的 id（恰一条时）。
  Future<String> activeSuccessorIdOf(String id) async {
    final rows = await db.customSelect(
      "SELECT id FROM task_items WHERE spawnedFromID = ? AND status = 'active'",
      variables: [drift.Variable.withString(id)],
    ).get();
    return rows.single.read<String>('id');
  }

  /// 造一条 r-1 → s1 → s2 的循环链（各完成一次，s2 仍 active）。
  Future<(String, String, String)> seedRecurringChain() async {
    final first = await seedItem(
      id: 'r-1',
      kind: Kind.action,
      status: Status.active,
      scheduledAt: now,
      recurrenceDays: 7,
    );
    await tx.complete(first.id);
    final second = await activeSuccessorIdOf(first.id);
    await tx.complete(second);
    final third = await activeSuccessorIdOf(second);
    return (first.id, second, third);
  }

  test('restore recurring: 序列末端可恢复，后继软删进回收站（AC-ARC-7）', () async {
    final (first, second, third) = await seedRecurringChain();

    // 此时 first、second 都 archived，third active。补偿 second（序列末端）。
    final restored = await tx.restore(second);

    expect(restored.status, Status.active, reason: '序列末端恢复回活跃');
    expect(restored.archivedAt, isNull, reason: '恢复清归档时间');
    expect(restored.recurrenceDays, 7);
    final succAfter = await db.taskItemById(third);
    expect(succAfter!.status, Status.trashed, reason: '后继实例软删进回收站（系统回滚）');
    expect(succAfter.statusBeforeTrash, 'active', reason: '回收站内按现有规则可恢复');
    expect(succAfter.trashedAt, now);
    final firstAfter = await db.taskItemById(first);
    expect(firstAfter!.status, Status.archived, reason: '更早实例不受影响');
  });

  test('restore recurring: 更早实例不可恢复被拒绝，链条状态不变（AC-ARC-7）', () async {
    final (first, second, third) = await seedRecurringChain();

    await expectLater(
      tx.restore(first),
      throwsA(isA<StateError>()),
      reason: 'first 的后继 second 是 archived，不是序列末端',
    );
    expect((await db.taskItemById(first))!.status, Status.archived);
    expect((await db.taskItemById(second))!.status, Status.archived);
    expect((await db.taskItemById(third))!.status, Status.active);
  });

  test('undoRecurringComplete: 更早实例（无 active 后继）不可补偿被拒绝', () async {
    final (first, second, third) = await seedRecurringChain();

    await expectLater(
      tx.undoRecurringComplete(first),
      throwsA(isA<StateError>()),
      reason: 'AC-ACT-8：撤销 1 被拒绝（序列末端是 third）',
    );
    expect((await db.taskItemById(first))!.status, Status.archived);
    expect((await db.taskItemById(third))!.status, Status.active);
  });

  test('restore recurring: 双活跃后继（zombie）不可恢复', () async {
    final first = await seedItem(
      id: 'r-1',
      kind: Kind.action,
      status: Status.archived,
      scheduledAt: now,
      recurrenceDays: 7,
    );
    // 前置直写（非用户路径）：回收站恢复软删后继造成的双活跃 zombie。
    for (final id in ['z-1', 'z-2']) {
      await db.into(db.taskItems).insert(
        TaskItemsCompanion.insert(
          id: id,
          kind: Kind.action,
          title: 'T-$id',
          status: Status.active,
          scheduledAt: drift.Value(now),
          recurrenceDays: drift.Value(7),
          spawnedFromID: drift.Value(first.id),
          hlc: db.hlcClock.tick().value,
          updatedAt: now,
        ),
      );
    }

    await expectLater(tx.restore(first.id), throwsA(isA<StateError>()));
    expect((await db.taskItemById(first.id))!.status, Status.archived);
  });

  test('classify to project action rejects non-project target', () async {
    final notAProject = await seedItem(id: 'plain-1', kind: Kind.action, status: Status.active);
    final item = await seedItem(id: 'inbox-1');

    await expectLater(
      tx.classify(item.id, ToProjectAction(notAProject.id)),
      throwsA(isA<StateError>()),
    );
    expect((await db.taskItemById(item.id))!.status, Status.inbox,
        reason: '迁移应整体失败，收件箱条目不变');
  });

  test('complete accepts projects (archive.md 归档内容含项目)', () async {
    final project = await seedItem(id: 'p-1', kind: Kind.project, status: Status.active);

    final result = await tx.complete(project.id);

    expect(result.status, Status.completed);
    expect(result.kind, Kind.project);
  });

  test('archive only from completed; restore round-trips kind and parentID', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
    );

    await expectLater(tx.archive(item.id), throwsA(isA<StateError>()));

    await tx.complete(item.id);
    final archived = await tx.archive(item.id);
    expect(archived.status, Status.archived);
    expect(archived.archivedAt, now, reason: '归档写 archivedAt（schema.md）');

    final restored = await tx.restore(item.id);
    expect(restored.status, Status.active);
    expect(restored.archivedAt, isNull,
        reason: '原路恢复清归档时间（archive.md）');
    expect(restored.kind, Kind.action);
    expect(restored.parentID, 'proj-1');
  });

  test('trash: active/archived ok（AC-BOX-4 各条目详情都可删）, project 级联子行动, repeat idempotent', () async {
    final active = await seedItem(id: 'a-1', kind: Kind.action, status: Status.active);
    final archivedItem = await seedItem(id: 'a-2', kind: Kind.action, status: Status.archived);

    final trashed = await tx.trash(active.id);
    expect(trashed.status, Status.trashed);
    expect(trashed.trashedAt, now);
    expect(trashed.statusBeforeTrash, 'active',
        reason: '删除写删除前状态（schema.md）');

    final again = await tx.trash(active.id);
    expect(again.trashedAt, trashed.trashedAt);
    expect(again.statusBeforeTrash, 'active',
        reason: '重复删除不改 statusBeforeTrash');

    // 2026-12-07 已确认（AC-BOX-4 每个条目的详情面板都有「移到回收站」）：
    // archived 也可删除，statusBeforeTrash = archived 供回收站恢复回原状态。
    final archivedTrashed = await tx.trash(archivedItem.id);
    expect(archivedTrashed.status, Status.trashed);
    expect(archivedTrashed.statusBeforeTrash, 'archived');

    // 删除项目：在场子行动同事务进回收站（schema.md 删除迁移）；
    // 已单独删除的子行动不重复写（AC-BOX-9）。
    await seedItem(id: 'proj-x', kind: Kind.project, status: Status.active);
    final childAlone = await seedItem(id: 'c-3', kind: Kind.action, status: Status.trashed, parentID: 'proj-x');
    await seedItem(id: 'c-1', kind: Kind.action, status: Status.active, parentID: 'proj-x');
    await seedItem(id: 'c-2', kind: Kind.action, status: Status.completed, parentID: 'proj-x');
    await seedItem(id: 'c-4', kind: Kind.action, status: Status.active);

    final projectTrashed = await tx.trash('proj-x');
    expect(projectTrashed.status, Status.trashed);
    final dbChildren = await (db.select(db.taskItems)
          ..where((t) => t.id.isIn(['proj-x', 'c-1', 'c-2', 'c-3', 'c-4'])))
        .get();
    final byId = {for (final r in dbChildren) r.id: r};
    expect(byId['c-1']!.status, Status.trashed, reason: '在场子行动级联');
    expect(byId['c-1']!.statusBeforeTrash, 'active');
    expect(byId['c-2']!.status, Status.trashed);
    expect(byId['c-2']!.statusBeforeTrash, 'completed');
    expect(byId['c-3']!.trashedAt, childAlone.trashedAt,
        reason: '先单独删除的子行动不重复写（trashedAt 不变）');
    expect(byId['c-4']!.status, Status.active, reason: '非子行动不受影响');
  });

  test('trash project: 同批进回收站的子行动与项目写同一个 trashedAt（P8，恢复靠它区分同批）', () async {
    // 时钟每次调用前进：旧实现逐条取 now 会得到互不相同的 trashedAt。
    var calls = 0;
    final ticking = TransitionService(db, nowMillis: () => now + calls++);
    await seedItem(id: 'proj-b', kind: Kind.project, status: Status.active);
    await seedItem(id: 'cb-1', kind: Kind.action, status: Status.active, parentID: 'proj-b');
    await seedItem(id: 'cb-2', kind: Kind.action, status: Status.completed, parentID: 'proj-b');

    await ticking.trash('proj-b');

    final rows = await (db.select(db.taskItems)
          ..where((t) => t.id.isIn(['proj-b', 'cb-1', 'cb-2'])))
        .get();
    final trashedAts = rows.map((r) => r.trashedAt).toSet();
    expect(trashedAts, hasLength(1), reason: '项目与在场子行动同一事务写同一个 trashedAt');
  });

  test('restoreFromTrash: someday 回 someday，status 回删除前、清 trashedAt/statusBeforeTrash（UX-BOX-7 回原处）', () async {
    final item = await seedItem(id: 's-9', kind: Kind.someday, status: Status.active);
    await tx.trash(item.id);

    final restored = await tx.restoreFromTrash(item.id);

    expect(restored.status, Status.active);
    expect(restored.kind, Kind.someday, reason: '删除不改动 kind，回原盒子');
    expect(restored.trashedAt, isNull);
    expect(restored.statusBeforeTrash, isNull, reason: '恢复清 statusBeforeTrash（schema.md）');
  });

  test('restoreFromTrash: 删除前是 inbox 的收集条目回到收件箱（AC-BOX-7）', () async {
    final item = await seedItem(id: 'i-9');
    await tx.trash(item.id);

    final restored = await tx.restoreFromTrash(item.id);

    expect(restored.status, Status.inbox);
    expect(restored.kind, Kind.inbox);
    expect(restored.trashedAt, isNull);
  });

  test('restoreFromTrash: 删除前是 archived 的条目回归档（archivedAt 不动，原路回原处）', () async {
    final item = await seedItem(id: 'a-9', kind: Kind.action, status: Status.active);
    await tx.complete(item.id);
    await tx.archive(item.id);
    final archived = await db.taskItemById(item.id);
    await tx.trash(item.id);

    final restored = await tx.restoreFromTrash(item.id);

    expect(restored.status, Status.archived);
    expect(restored.archivedAt, archived!.archivedAt, reason: '删除不动 archivedAt，恢复回原月度时间线');
    expect(restored.trashedAt, isNull);
  });

  test('restoreFromTrash: 恢复项目，同批（同 trashedAt）子行动一起恢复仍挂载；先单独删除的不跟随（AC-BOX-8/9）', () async {
    await seedItem(id: 'proj-r', kind: Kind.project, status: Status.active);
    final alone = await seedItem(id: 'rc-0', kind: Kind.action, status: Status.active, parentID: 'proj-r');
    await tx.trash(alone.id); // 先被单独删除，trashedAt = now
    final batchAt = now + 1000;
    final batch = TransitionService(db, nowMillis: () => batchAt);
    await seedItem(id: 'rc-1', kind: Kind.action, status: Status.active, parentID: 'proj-r');
    await seedItem(id: 'rc-2', kind: Kind.action, status: Status.completed, parentID: 'proj-r');
    await batch.trash('proj-r'); // 项目与 rc-1/rc-2 同批，trashedAt = batchAt

    final restored = await batch.restoreFromTrash('proj-r');

    expect(restored.status, Status.active);
    final byId = {
      for (final r in await (db.select(db.taskItems)
            ..where((t) => t.id.isIn(['rc-0', 'rc-1', 'rc-2'])))
          .get())
        r.id: r,
    };
    expect(byId['rc-1']!.status, Status.active, reason: '同批子行动一起恢复');
    expect(byId['rc-1']!.parentID, 'proj-r', reason: '仍挂在项目下（AC-BOX-8）');
    expect(byId['rc-1']!.trashedAt, isNull);
    expect(byId['rc-1']!.statusBeforeTrash, isNull);
    expect(byId['rc-2']!.status, Status.completed, reason: '恢复写回各自的删除前状态');
    expect(byId['rc-2']!.parentID, 'proj-r');
    expect(byId['rc-0']!.status, Status.trashed, reason: '先单独删除的子行动不跟随，留在回收站（AC-BOX-9）');
    expect(byId['rc-0']!.trashedAt, now, reason: '单独删除的 trashedAt 不变');
  });

  test('restoreFromTrash: statusBeforeTrash 为空的旧行兜底回 active', () async {
    final item = await seedItem(id: 'legacy-1', kind: Kind.someday, status: Status.active);
    await tx.trash(item.id);
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(statusBeforeTrash: const drift.Value(null)),
    );

    final restored = await tx.restoreFromTrash(item.id);

    expect(restored.status, Status.active, reason: 'glossary：trashed 回 active');
    expect(restored.kind, Kind.someday);
  });

  test('restoreFromTrash rejects non-trashed', () async {
    final item = await seedItem(id: 'x-9', kind: Kind.someday, status: Status.active);
    await expectLater(
      tx.restoreFromTrash(item.id),
      throwsA(isA<StateError>()),
    );
    expect((await db.taskItemById(item.id))!.status, Status.active);
  });

  test('moveToProject: 只改 parentID，可脱离；项目自身与归档项目被拒', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    await seedItem(id: 'proj-2', kind: Kind.project, status: Status.archived);
    final item = await seedItem(id: 'a-1', kind: Kind.action, status: Status.active, scheduledAt: 5);
    final project = await seedItem(id: 'p-1', kind: Kind.project, status: Status.active);

    final moved = await tx.moveToProject(item.id, 'proj-1');
    expect(moved.parentID, 'proj-1');
    expect(moved.kind, Kind.action);
    expect(moved.status, Status.active);
    expect(moved.scheduledAt, 5, reason: '日程不动');
    expect(moved.hlc, isNot(item.hlc), reason: 'hlc 推进');

    final detached = await tx.moveToProject(item.id, null);
    expect(detached.parentID, isNull);

    await expectLater(tx.moveToProject(item.id, 'proj-2'), throwsA(isA<StateError>()), reason: '归档项目不是合法目标');
    await expectLater(tx.moveToProject(project.id, 'proj-1'), throwsA(isA<StateError>()), reason: '项目不能挂到项目下');
  });

  // ---- 引导模式领域扩展（judge.md 判据 9-17 的数据层地基） ----

  test('classify to reference: kind=reference active（判据10，reference 唯一到达路径）', () async {
    final item = await seedItem(id: 'ref-1');

    final result = await tx.classify(item.id, const ToReference());

    expect(result.kind, Kind.reference);
    expect(result.status, Status.active);
  });

  test('classify to new project: card itself becomes project, title kept（判据11/13）', () async {
    final item = await seedItem(id: 'np-1');

    final result = await tx.classify(item.id, const ToNewProject());

    expect(result.kind, Kind.project);
    expect(result.status, Status.active);
    expect(result.title, 'T-np-1');
    expect(result.id, item.id, reason: '卡片本身转项目容器，不新建条目');
  });

  test('classify to action carries scheduledAt（判据15 带日程行动）', () async {
    final item = await seedItem(id: 'd-1');

    final result = await tx.classify(item.id, const ToAction(scheduledAt: 999));

    expect(result.kind, Kind.action);
    expect(result.status, Status.active);
    expect(result.scheduledAt, 999);
  });

  test('classify to project action carries scheduledAt（判据15 挂项目带日程）', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(id: 'd-2');

    final result = await tx.classify(
      item.id,
      const ToProjectAction('proj-1', scheduledAt: 888),
    );

    expect(result.parentID, 'proj-1');
    expect(result.scheduledAt, 888);
  });

  test('classifyAndComplete: standalone action completed in one pass（判据14 不关联）', () async {
    final item = await seedItem(id: 'e-1');

    final result = await tx.classifyAndComplete(item.id);

    expect(result.kind, Kind.action);
    expect(result.status, Status.completed);
    expect(result.parentID, isNull);
  });

  test('classifyAndComplete: completed child of project（判据14 关联已有项目）', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(id: 'e-2');

    final result = await tx.classifyAndComplete(item.id, projectID: 'proj-1');

    expect(result.kind, Kind.action);
    expect(result.status, Status.completed);
    expect(result.parentID, 'proj-1');
  });

  test('classifyAndComplete rejects non-inbox', () async {
    final item = await seedItem(id: 'e-3', kind: Kind.action, status: Status.active);

    await expectLater(
      tx.classifyAndComplete(item.id),
      throwsA(isA<StateError>()),
    );
  });

  test('classifyAndComplete rejects non-project target and rolls back', () async {
    final notAProject = await seedItem(id: 'plain-2', kind: Kind.action, status: Status.active);
    final item = await seedItem(id: 'e-4');

    await expectLater(
      tx.classifyAndComplete(item.id, projectID: notAProject.id),
      throwsA(isA<StateError>()),
    );
    expect((await db.taskItemById(item.id))!.status, Status.inbox,
        reason: '迁移应整体失败，收件箱条目不变');
  });

  test('toInbox from completed returns straight to inbox（判据14 撤回直达）', () async {
    final item = await seedItem(id: 'e-5');

    await tx.classifyAndComplete(item.id);
    final result = await tx.toInbox(item.id);

    expect(result.kind, Kind.inbox);
    expect(result.status, Status.inbox);
    expect(result.parentID, isNull);
    expect(result.scheduledAt, isNull);
  });

  test('toInbox from completed project demotes children（判据11/14 项目回炉）', () async {
    final seeded = await seedItem(id: 'np-2');
    final project = await tx.classify(seeded.id, const ToNewProject());
    final child = await seedItem(
      id: 'c-1',
      kind: Kind.action,
      status: Status.active,
      parentID: project.id,
    );
    await tx.complete(project.id);

    await tx.toInbox(project.id);

    expect((await db.taskItemById(project.id))!.kind, Kind.inbox);
    expect((await db.taskItemById(child.id))!.parentID, isNull,
        reason: '项目回炉子行动一并脱离');
  });

  test('toInbox still rejects archived（回归）', () async {
    final item = await seedItem(id: 'a-9', kind: Kind.action, status: Status.completed);
    await tx.archive(item.id);

    await expectLater(tx.toInbox(item.id), throwsA(isA<StateError>()));
  });
}
