// Windows 桌面端沉淀页取证（P6 删除确认工作包 + P8 回收站恢复与自动清理工作包）。
// P6：AC-BOX-4（回收站列表入口仅沉淀一处；每个条目的详情面板都有「移到回收站」）、
// UX-BOX-12（详情面板「移到回收站」出确认对话框，取消不变、确认进回收站）、
// UI-SHELL-6（归档行可打开详情面板）+ UI-SHELL-16（归档详情也有删除键）。
// P8：AC-BOX-7/8/9 + UX-BOX-7（恢复回原处、随项目级联、单独删除的不跟随）、
// AC-BOX-6（自动清理起算门控）。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module boxes
import 'package:drift/drift.dart' as drift;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<String> idOf(String title) async {
    final db = await openDb();
    final rows = await db.searchItems(title);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  /// 回收站里按标题找 id（searchItems 不含 trashed，只能直查）。
  Future<String> trashedIdOf(String title) async {
    final db = await openDb();
    final rows = await (db.select(db.taskItems)
          ..where(
            (t) => t.title.equals(title) & t.status.equalsValue(Status.trashed),
          ))
        .get();
    await db.close();
    expect(rows, hasLength(1), reason: '回收站唯一性：$title');
    return rows.single.id;
  }

  Future<TaskItem?> itemById(String id) async {
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    return row;
  }

  /// 前置直写（非用户路径）：造一条已进回收站的探针条目，trashedAt 改到 daysAgo 天前。
  Future<String> makeTrashProbe(String title, int daysAgo) async {
    final db = await openDb();
    final ts = TransitionService(db);
    final item = await db.createItem(kind: Kind.reference, title: title);
    await ts.trash(item.id);
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(
        trashedAt: drift.Value(
          DateTime.now()
              .subtract(Duration(days: daysAgo))
              .millisecondsSinceEpoch,
        ),
      ),
    );
    await db.close();
    return item.id;
  }

  /// 前置直写（非用户路径）：设自动清理门控的 meta（周期 + 起算时刻，daysAgo 天前）。
  Future<void> setCleanupGate(String cycleDays, int? startedDaysAgo) async {
    final db = await openDb();
    await db.metaSet('trashCycleDays', cycleDays);
    await db.metaSet(
      AppDatabase.trashCleanupStartedAtKey,
      startedDaysAgo == null
          ? ''
          : '${DateTime.now().subtract(Duration(days: startedDaysAgo)).millisecondsSinceEpoch}',
    );
    await db.close();
  }

  /// 回收站计数（box-count-trash）当前文本。
  String trashCount(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('box-count-trash')))
      .data!;

  /// 写库后的紧邻一拍里，流重建偶发吞掉第一次侧栏点击（P8 实测：restore 后
  /// 切项目页第一次 tap 无效）。重试点击直到目标路由根出现，3 次不中出现即失败。
  Future<void> tapNavUntil(WidgetTester tester, String navKey, String routeKey) async {
    for (var attempt = 1; ; attempt++) {
      await tapAndWait(tester, find.byKey(Key(navKey)));
      await settle(tester);
      if (find.byKey(Key(routeKey)).evaluate().isNotEmpty) return;
      if (attempt >= 3) {
        fail('点击 $navKey 后 $routeKey 没有出现（已重试 3 次）');
      }
    }
  }

  testWidgets('AC-BOX-4：回收站列表入口只在沉淀页，其余主导航页没有 boxTrash / openTrashPage', (
    tester,
  ) async {
    await launchApp(tester);
    for (var i = 0; i < 5; i++) {
      if (i == 3) continue; // 沉淀页本身
      await tapAndWait(tester, find.byKey(Key('nav-item-$i')));
      await settle(tester);
      expect(
        find.byKey(const Key('boxTrash')),
        findsNothing,
        reason: 'nav-item-$i 上没有回收站入口',
      );
      expect(
        find.byKey(const Key('openTrashPage')),
        findsNothing,
        reason: 'nav-item-$i 上没有回收站整页入口',
      );
    }
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(
      find.byKey(const Key('boxTrash')),
      findsOneWidget,
      reason: '回收站入口只在沉淀页',
    );
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trashList')), findsOneWidget);
    expect(inList('trashList', '过期的餐厅优惠海报'), findsOneWidget);
    await shot(tester, 'boxes-01-trash-entry');
  });

  testWidgets('AC-BOX-4 + UX-BOX-12 + UI-SHELL-16：someday 详情「移到回收站」出确认对话框，取消不写库，确认进回收站并从原列表消失', (
    tester,
  ) async {
    await launchApp(tester);
    final id = await idOf('学吉他');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxSomeday')));
    await settle(tester);
    expect(inList('somedayList', '学吉他'), findsOneWidget);
    await tapAndWait(tester, inList('somedayList', '学吉他'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：someday 详情也有「移到回收站」',
    );

    // 取消：不写库（UX-BOX-12 取消则不变）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    expect(find.byKey(const Key('detailDeleteConfirm-confirm')), findsOneWidget);
    expect(
      find.text('「学吉他」会进入回收站，可从沉淀的回收站恢复'),
      findsOneWidget,
      reason: 'UI-SHELL-16：说明文案',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-cancel')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget, reason: '取消后面板不动');
    expect(inList('somedayList', '学吉他'), findsOneWidget);
    final db1 = await openDb();
    final afterCancel = await db1.taskItemById(id);
    await db1.close();
    expect(afterCancel!.status.name, 'active', reason: '取消则条目不动');
    expect(afterCancel.trashedAt, isNull, reason: '点取消后库没有写入');

    // 确认：进回收站并从原列表消失（UX-BOX-12）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('somedayList', '学吉他'), findsNothing);
    final db2 = await openDb();
    final afterConfirm = await db2.taskItemById(id);
    await db2.close();
    expect(afterConfirm!.status.name, 'trashed');
    expect(afterConfirm.trashedAt, isNotNull);
    expect(afterConfirm.statusBeforeTrash, 'active');

    // 回收站列表出现该条，计数 +1（种子回收站已有 1 条）。
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '学吉他'), findsOneWidget);
    expect(trashCount(tester), '2');
    await shot(tester, 'boxes-02-someday-trashed');
  });

  testWidgets('UX-BOX-12：参考资料详情「移到回收站」确认后进回收站', (tester) async {
    await launchApp(tester);
    final id = await idOf('证件扫描件存档');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxReference')));
    await settle(tester);
    expect(inList('referenceList', '证件扫描件存档'), findsOneWidget);
    await tapAndWait(tester, inList('referenceList', '证件扫描件存档'));
    await settle(tester);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：reference 详情也有「移到回收站」',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('referenceList', '证件扫描件存档'), findsNothing);
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row!.status.name, 'trashed');
    expect(trashCount(tester), '3');
  });

  testWidgets('UI-SHELL-6 + UI-SHELL-16：归档条目行打开详情面板，详情有「移到回收站」，确认进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    final id = await idOf('续订域名');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    expect(find.text('2 条已归档'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(find.byKey(const Key('route-archive')), findsOneWidget);

    // UI-SHELL-6：点归档条目行打开详情面板。
    await tapAndWait(tester, find.byKey(Key('archive-open-$id')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('detail-panel')), matching: find.text('续订域名')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：归档详情也有「移到回收站」',
    );
    await shot(tester, 'boxes-03-archive-detail');

    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(
      inRoute('archive', find.text('续订域名')),
      findsNothing,
      reason: '确认后从归档列表消失',
    );
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row!.status.name, 'trashed');
    expect(row.statusBeforeTrash, 'archived');

    // 回沉淀页核对回收站计数（归档页没有分区卡计数）。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    expect(find.byKey(const Key('route-boxes')), findsOneWidget);
    expect(trashCount(tester), '4');
    await shot(tester, 'boxes-04-archive-trashed');
  });

  testWidgets('AC-BOX-7 + UX-BOX-7：恢复回原处：someday 回未来可能会、reference 回参考资料、被删收集条目回收件箱', (
    tester,
  ) async {
    await launchApp(tester);
    // 前两条是 P6 测试里经详情面板删进回收站的种子条目（学吉他 = someday、证件扫描件存档 = reference）。
    final guitarId = await trashedIdOf('学吉他');
    final refId = await trashedIdOf('证件扫描件存档');

    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '学吉他'), findsOneWidget);

    // 恢复 someday：回「未来可能会」，不是收件箱（UX-BOX-7 回原处）。
    await tapAndWait(tester, find.byKey(Key('restore-$guitarId')));
    await waitUntilGone(tester, inList('trashList', '学吉他'));
    final guitar = await itemById(guitarId);
    expect(guitar!.kind, Kind.someday);
    expect(guitar.status, Status.active);
    expect(guitar.trashedAt, isNull);
    expect(guitar.statusBeforeTrash, isNull, reason: '恢复清 statusBeforeTrash');
    await tapAndWait(tester, find.byKey(const Key('boxSomeday')));
    await settle(tester);
    expect(inList('somedayList', '学吉他'), findsOneWidget);
    await shot(tester, 'boxes-05-restore-someday-home');

    // 恢复 reference：回参考资料。
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('restore-$refId')));
    await waitUntilGone(tester, inList('trashList', '证件扫描件存档'));
    final ref = await itemById(refId);
    expect(ref!.kind, Kind.reference);
    expect(ref.status, Status.active);
    await tapAndWait(tester, find.byKey(const Key('boxReference')));
    await settle(tester);
    expect(inList('referenceList', '证件扫描件存档'), findsOneWidget);

    // AC-BOX-7 后半：恢复被删除的收集条目 → 回收件箱。
    await tapNavUntil(tester, 'nav-item-2', 'route-collect');
    await settle(tester);
    // 收集面板常规启动一律收起（UX-COL-4）：先展开再录入。
    if (find.byKey(const Key('capturePanelCollapsed')).evaluate().isNotEmpty) {
      await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    }
    await tester.enterText(find.byKey(const Key('titleField')), 'P8回收样例');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await settle(tester);
    final sampleId = await idOf('P8回收样例');
    expect(inList('inboxList', 'P8回收样例'), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('inbox-item-$sampleId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('inboxList', 'P8回收样例'), findsNothing);

    await tapNavUntil(tester, 'nav-item-3', 'route-boxes');
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', 'P8回收样例'), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('restore-$sampleId')));
    await waitUntilGone(tester, inList('trashList', 'P8回收样例'));
    final sample = await itemById(sampleId);
    expect(sample!.kind, Kind.inbox);
    expect(sample.status, Status.inbox, reason: 'AC-BOX-7：收集条目恢复回收件箱');
    await tapNavUntil(tester, 'nav-item-2', 'route-collect');
    await settle(tester);
    expect(inList('inboxList', 'P8回收样例'), findsOneWidget);
    await shot(tester, 'boxes-06-restore-inbox-home');
  });

  testWidgets('AC-BOX-7 + AC-BOX-8：删除带子行动的项目再恢复：项目回项目列表，同批进回收站的子行动一起恢复仍挂载', (
    tester,
  ) async {
    await launchApp(tester);
    final tripId = await idOf('五一家庭旅行');
    final db0 = await openDb();
    final children = await (db0.select(db0.taskItems)
          ..where((t) => t.parentID.equals(tripId)))
        .get();
    await db0.close();
    expect(children.map((c) => c.title), containsAll(['订机票', '排三天行程单']));

    // 删除项目：详情面板「移到回收站」（项目行点开详情）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('project-row-$tripId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('projectList', '五一家庭旅行'), findsNothing);

    // 同批：项目与在场子行动写同一个 trashedAt。
    final trashedRows = <TaskItem>[];
    final db1 = await openDb();
    trashedRows.addAll(
      await (db1.select(db1.taskItems)
            ..where((t) => t.id.equals(tripId) | t.parentID.equals(tripId)))
          .get(),
    );
    await db1.close();
    expect(trashedRows, hasLength(3));
    expect(
      trashedRows.map((r) => r.trashedAt).toSet(),
      hasLength(1),
      reason: '项目与在场子行动同一事务写同一个 trashedAt',
    );
    expect(
      trashedRows.map((r) => r.statusBeforeTrash).toSet(),
      {Status.active.name},
    );

    // 恢复项目：项目与同批子行动一起回原处。
    await tapNavUntil(tester, 'nav-item-3', 'route-boxes');
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '五一家庭旅行'), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('restore-$tripId')));
    await waitUntilGone(tester, inList('trashList', '五一家庭旅行'));

    final db2 = await openDb();
    final project = await db2.taskItemById(tripId);
    final restoredChildren = await (db2.select(db2.taskItems)
          ..where((t) => t.parentID.equals(tripId)))
        .get();
    await db2.close();
    expect(project!.status, Status.active);
    expect(restoredChildren, hasLength(2));
    for (final c in restoredChildren) {
      expect(c.status, Status.active, reason: '${c.title} 同批恢复');
      expect(c.trashedAt, isNull);
      expect(c.parentID, tripId, reason: '${c.title} 仍挂在项目下（AC-BOX-8）');
    }

    await tapNavUntil(tester, 'nav-item-1', 'route-projects');
    await settle(tester);
    await waitFor(tester, inList('projectList', '五一家庭旅行'));
    await tapAndWait(tester, find.byKey(Key('project-row-$tripId')));
    await settle(tester);
    expect(inList('projectChildren', '订机票'), findsOneWidget);
    expect(inList('projectChildren', '排三天行程单'), findsOneWidget);
    await shot(tester, 'boxes-07-restore-project-children');
  });

  testWidgets('AC-BOX-9：先单独删一条子行动，再删项目后恢复：其余子行动恢复，单独删除的留在回收站', (
    tester,
  ) async {
    await launchApp(tester);
    final laptopId = await idOf('换新笔记本电脑');

    // 先单独删一条子行动（详情面板）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await tapAndWait(tester, inList('projectChildren', '列出候选机型与评测'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    final aloneBefore = await itemById(await trashedIdOf('列出候选机型与评测'));
    expect(aloneBefore!.status, Status.trashed);

    // 再删项目（面板已收起，重选项目行开详情）。
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('projectList', '换新笔记本电脑'), findsNothing);

    // 恢复项目：同批两条子行动恢复，先单独删除的那条不动。
    await tapNavUntil(tester, 'nav-item-3', 'route-boxes');
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '换新笔记本电脑'), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('restore-$laptopId')));
    await waitUntilGone(tester, inList('trashList', '换新笔记本电脑'));

    final aloneId = aloneBefore.id;
    final db = await openDb();
    final project = await db.taskItemById(laptopId);
    final remaining = await (db.select(db.taskItems)
          ..where((t) => t.parentID.equals(laptopId)))
        .get();
    final alone = await db.taskItemById(aloneId);
    await db.close();
    expect(project!.status, Status.active);
    final activeChildren = remaining.where((c) => c.status == Status.active).toList();
    expect(activeChildren.map((c) => c.title), containsAll(['等促销下单', '迁移数据与旧机清理']));
    for (final c in activeChildren) {
      expect(c.trashedAt, isNull);
      expect(c.parentID, laptopId);
    }
    expect(alone!.status, Status.trashed, reason: 'AC-BOX-9：先单独删除的子行动仍在回收站');
    expect(alone.trashedAt, aloneBefore.trashedAt, reason: '单独删除的 trashedAt 不变');

    // 项目回项目列表：可见终态有界等待，再选中项目看子行动。
    await tapNavUntil(tester, 'nav-item-1', 'route-projects');
    await waitFor(tester, inList('projectList', '换新笔记本电脑'));
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    expect(inList('projectChildren', '等促销下单'), findsOneWidget);
    expect(inList('projectChildren', '列出候选机型与评测'), findsNothing);
    await tapNavUntil(tester, 'nav-item-3', 'route-boxes');
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    await waitFor(tester, inList('trashList', '列出候选机型与评测'));
    await shot(tester, 'boxes-08-restore-keeps-alone-child');
  });

  testWidgets('AC-BOX-6 对照：自动清理开启但起算未满 7 天时启动，超期条目仍在', (
    tester,
  ) async {
    await launchApp(tester); // 先起一次让库与种子就绪，再直写前置状态
    final expiredId = await makeTrashProbe('P8清理探针-8天', 8);
    final freshId = await makeTrashProbe('P8清理探针-6天', 6);
    // 前置直写（非用户路径）：「满 N 天」用起算时刻直写控制（隔离库，不用注入时钟）。
    await setCleanupGate('7', 1);

    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', 'P8清理探针-8天'), findsOneWidget);
    expect(inList('trashList', 'P8清理探针-6天'), findsOneWidget);
    final expired = await itemById(expiredId);
    final fresh = await itemById(freshId);
    expect(expired, isNotNull, reason: '起算未满 7 天：超过 7 天的条目也保留');
    expect(fresh, isNotNull);
    await shot(tester, 'boxes-09-gate-not-due');
  });

  testWidgets('AC-BOX-6：自动清理开启且起算已满 7 天后启动：超 7 天的条目消失，未满的保留', (
    tester,
  ) async {
    await launchApp(tester);
    // 起算时刻改到 8 天前：本次启动已满 7 天（门开）。
    await setCleanupGate('7', 8);
    final expiredId = await trashedIdOf('P8清理探针-8天');

    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', 'P8清理探针-8天'), findsNothing);
    expect(inList('trashList', 'P8清理探针-6天'), findsOneWidget);

    final expired = await itemById(expiredId);
    expect(expired, isNull, reason: 'AC-BOX-6：进回收站超过 7 天的条目被物理清除');
    final db = await openDb();
    final tomb = await db
        .customSelect(
          "SELECT recordID FROM tombstones WHERE recordType = 'task_item' AND recordID = ?",
          variables: [drift.Variable.withString(expiredId)],
        )
        .get();
    await db.close();
    expect(tomb, hasLength(1), reason: '物理清除留 tombstone');
    await shot(tester, 'boxes-10-gate-due');
  });
}
