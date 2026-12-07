// Windows 桌面端项目页取证（P13 流程测试补全工作包）。
// 覆盖判据：AC-PRJ-1 / UX-PRJ-1（项目列表）、UX-PRJ-2（新建项目）、
// AC-PRJ-2 / UX-PRJ-3 / UX-PRJ-4（选中详情与新增子行动）、AC-PRJ-3 / UX-PRJ-5（改挂项目）、
// AC-PRJ-4 / UX-PRJ-6 / UI-PRJ-11（降级到收件箱与选中回落）、AC-PRJ-5 / UX-PRJ-8（打标签与筛选）、
// AC-PRJ-7 的提交后离场与手动归档两段（撤销窗口源码未实现，按 FAIL 取证记在报告）、
// UX-PRJ-10 / UI-PRJ-8（页内搜索）。
// 配方：.trae/skills/verify-monotask-windows/features/projects.md。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module projects
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<String> idOf(String title, Kind kind) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '唯一性：$title');
    return rows.single.id;
  }

  Future<void> goProjects(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    expect(find.byKey(const Key('route-projects')), findsOneWidget);
  }

  /// 设置页「标签管理」造一个标签（用户路径），返回 tagId。
  Future<String> createTagViaSettings(WidgetTester tester, String name) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('newTag')),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settingsScroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapAndWait(tester, find.byKey(const Key('newTag')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('promptInput')), name);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  testWidgets('AC-PRJ-1 + UX-PRJ-1：进入项目列表：两个种子项目都在，列表第一个（最新）被自动选中', (
    tester,
  ) async {
    await launchApp(tester);
    await goProjects(tester);
    expect(find.byKey(const Key('projectList')), findsOneWidget);
    expect(find.byKey(const Key('projectDetail')), findsOneWidget);
    expect(inList('projectList', '换新笔记本电脑'), findsOneWidget);
    expect(inList('projectList', '五一家庭旅行'), findsOneWidget);
    // 列表按 updatedAt 倒序，「五一家庭旅行」后创建所以排第一并被自动选中。
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      '五一家庭旅行',
      reason: 'UX-PRJ-3 进入页面时列表第一个项目已自动选中',
    );
    expect(find.text('0 / 2 已完成'), findsOneWidget);
    await shot(tester, 'projects-01-list');
  });

  testWidgets('UX-PRJ-2：新建项目：名称弹窗创建后列表出现，库侧 kind=project status=active', (
    tester,
  ) async {
    await launchApp(tester);
    await goProjects(tester);
    await tapAndWait(tester, find.byKey(const Key('newProject')));
    await settle(tester);
    expect(find.byKey(const Key('promptInput')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('promptInput')), '验证项目');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    expect(inList('projectList', '验证项目'), findsOneWidget);

    final db = await openDb();
    final row = (await db.searchItems('验证项目')).single;
    await db.close();
    expect(row.kind, Kind.project);
    expect(row.status, Status.active);
    await shot(tester, 'projects-02-new-project');
  });

  testWidgets('AC-PRJ-2 + UX-PRJ-3 + UX-PRJ-4：点项目行开详情，新增子行动挂载到本项目，行动页可达', (
    tester,
  ) async {
    await launchApp(tester);
    await goProjects(tester);
    final newProjectId = await idOf('验证项目', Kind.project);

    await tapAndWait(tester, find.byKey(Key('project-row-$newProjectId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      '验证项目',
    );
    expect(find.text('还没有子行动'), findsOneWidget, reason: 'UI-PRJ-9 子行动列表空');

    await tester.enterText(find.byKey(const Key('newChildInput')), '量尺寸');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('addChild')));
    await settle(tester);
    expect(find.byKey(const Key('projectChildren')), findsOneWidget);
    expect(inList('projectChildren', '量尺寸'), findsOneWidget);
    expect(find.text('0 / 1 已完成'), findsOneWidget);

    final childId = await idOf('量尺寸', Kind.action);
    final db = await openDb();
    final child = await db.taskItemById(childId);
    await db.close();
    expect(child!.parentID, newProjectId, reason: 'AC-PRJ-2 挂载到本项目');
    expect(child.kind, Kind.action);
    expect(child.status, Status.active);

    // 界面佐证：行动页「以后」组里能看到这条子行动。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(Key('task-row-$childId')), findsOneWidget);
    await shot(tester, 'projects-03-child-added');
  });

  testWidgets('AC-PRJ-3 + UX-PRJ-5：行动页多选批量「移动到项目」，子行动改挂到另一项目', (
    tester,
  ) async {
    await launchApp(tester);
    final childId = await idOf('量尺寸', Kind.action);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    final newProjectId = await idOf('验证项目', Kind.project);

    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    // 进入即全选当前列表：把目标之外的行全部点掉。
    final db0 = await openDb();
    final allActive = await db0
        .customSelect("SELECT id FROM task_items WHERE kind = 'action' AND status = 'active'")
        .get();
    await db0.close();
    for (final r in allActive) {
      final id = r.data['id'] as String;
      if (id == childId) continue;
      await tester.ensureVisible(find.byKey(Key('task-row-$id')));
      await tester.pump(const Duration(milliseconds: 300));
      await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    }
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 1 项',
    );

    await tapAndWait(tester, find.byKey(const Key('batch-move')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('batchMove-option-$laptopId')));
    await settle(tester);
    expect(find.byKey(const Key('batch-panel')), findsNothing);

    final db1 = await openDb();
    final moved = await db1.taskItemById(childId);
    await db1.close();
    expect(moved!.parentID, laptopId, reason: 'AC-PRJ-3 改挂到目标项目');

    // 原项目不再列出，新项目列出。
    await goProjects(tester);
    await tapAndWait(tester, find.byKey(Key('project-row-$newProjectId')));
    await settle(tester);
    expect(inList('projectChildren', '量尺寸'), findsNothing);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    expect(inList('projectChildren', '量尺寸'), findsOneWidget);
    expect(find.text('0 / 4 已完成'), findsOneWidget);
    await shot(tester, 'projects-04-moved-child');
  });

  testWidgets('AC-PRJ-4 + UX-PRJ-6 + UI-PRJ-11：项目「降级到收件箱」后离场，子行动脱离挂载，选中项回落', (
    tester,
  ) async {
    await launchApp(tester);
    await goProjects(tester);
    final tripId = await idOf('五一家庭旅行', Kind.project);
    final flightId = await idOf('订机票', Kind.action);

    await tapAndWait(tester, find.byKey(Key('project-row-$tripId')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      '五一家庭旅行',
      reason: 'demoteProject 作用于当前选中项目，先断言再点',
    );
    await tapAndWait(tester, find.byKey(const Key('demoteProject')));
    await settle(tester);

    expect(inList('projectList', '五一家庭旅行'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      isNot('五一家庭旅行'),
      reason: 'UI-PRJ-11 选中项失效回落到列表第一个项目',
    );
    // 详情面板不随条目离场清空：仍显示该项目，状态徽章「待判断」。
    expect(
      find.descendant(of: find.byKey(const Key('detail-panel')), matching: find.text('五一家庭旅行')),
      findsOneWidget,
    );
    expect(find.text('待判断'), findsOneWidget);

    // 收件箱出现该项目；子行动仍在行动页（active），挂载脱离。
    final db = await openDb();
    final trip = await db.taskItemById(tripId);
    final flight = await db.taskItemById(flightId);
    await db.close();
    expect(trip!.kind, Kind.inbox, reason: 'AC-PRJ-4 项目回收集');
    expect(trip.status, Status.inbox);
    expect(flight!.parentID, isNull, reason: '子行动脱离挂载');
    expect(flight.status, Status.active);

    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    expect(inList('inboxList', '五一家庭旅行'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(Key('task-row-$flightId')), findsOneWidget);
    await shot(tester, 'projects-05-demoted');
  });

  testWidgets('AC-PRJ-5 + UX-PRJ-8 + UX-TAG-2 + UX-TAG-3：项目打标签后按标签筛选，「全部」恢复', (
    tester,
  ) async {
    await launchApp(tester);
    final tagId = await createTagViaSettings(tester, '工作');
    final laptopId = await idOf('换新笔记本电脑', Kind.project);

    await goProjects(tester);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$tagId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    expect(
      find.descendant(of: find.byKey(const Key('detailTags')), matching: find.text('#工作')),
      findsOneWidget,
    );

    final db = await openDb();
    final names = (await db.tagsForItem(laptopId)).map((t) => t.name).toList();
    await db.close();
    expect(names, ['工作']);

    // P12-3 起项目页与行动页同款下拉：先点开 tab-projTagFilter 再点面板行。
    await tapAndWait(tester, find.byKey(const Key('tab-projTagFilter')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('projTagFilter-$tagId')));
    await settle(tester);
    expect(inList('projectList', '换新笔记本电脑'), findsOneWidget);
    expect(inList('projectList', '验证项目'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('projectList')), matching: find.textContaining('#工作')), findsOneWidget);

    await tapAndWait(tester, find.byKey(const Key('tab-projTagFilter-all')));
    await settle(tester);
    expect(inList('projectList', '验证项目'), findsOneWidget);
    await shot(tester, 'projects-06-tag-filter');
  });

  testWidgets('AC-PRJ-7 + UX-PRJ-7：完成子行动（自动归档）：立即离场进归档，计数 done 不加', (
    tester,
  ) async {
    await launchApp(tester);
    await goProjects(tester);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    final promoId = await idOf('等促销下单', Kind.action);

    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(Key('complete-child-$promoId')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(tester, find.byKey(Key('complete-child-$promoId')));
    await settle(tester);

    // 自动归档是默认值：完成后立即出列表，计数 done 不加（archived 只算 total）。
    expect(inList('projectChildren', '等促销下单'), findsNothing);
    expect(find.text('0 / 4 已完成'), findsOneWidget);

    final db = await openDb();
    final row = await db.taskItemById(promoId);
    await db.close();
    expect(row!.status, Status.archived);

    // 归档出现该条。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    expect(find.textContaining('条已归档'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(inRoute('archive', find.text('等促销下单')), findsOneWidget);
    await shot(tester, 'projects-07-child-auto-archived');
  });

  testWidgets('AC-PRJ-7：完成子行动（手动归档）：停在 completed 灰显、完成圈禁点、计数加一', (
    tester,
  ) async {
    await launchApp(tester);
    // 设置切「手动归档」。
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-reviewArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('select-archiveMode')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-manual')));
    await settle(tester);
    final db0 = await openDb();
    expect(await db0.metaGet('archiveMode'), 'manual');
    await db0.close();

    await goProjects(tester);
    // P12 起「显示已完成」关闭时 completed 子行动不回列表：先打开开关才能看到灰显完成态。
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    final migrateId = await idOf('迁移数据与旧机清理', Kind.action);

    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(Key('complete-child-$migrateId')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(tester, find.byKey(Key('complete-child-$migrateId')));
    await settle(tester);

    expect(inList('projectChildren', '迁移数据与旧机清理'), findsOneWidget, reason: '手动归档停在列表');
    expect(find.text('1 / 4 已完成'), findsOneWidget);
    expect(
      tester
          .widget<GestureDetector>(find.byKey(Key('complete-child-$migrateId')))
          .onTap,
      isNull,
      reason: '已完成实底禁点（撤销窗口源码未实现，点圈不可撤销）',
    );

    final db = await openDb();
    final row = await db.taskItemById(migrateId);
    await db.close();
    expect(row!.status, Status.completed);
    await shot(tester, 'projects-08-child-manual-completed');
  });

  testWidgets('UX-PRJ-10 + UI-PRJ-8：页内搜索过滤项目，无结果空态，清空恢复', (tester) async {
    await launchApp(tester);
    await goProjects(tester);
    await tester.enterText(find.byKey(const Key('search-input-projectSearch')), '换新');
    await settle(tester);
    expect(inList('projectList', '换新笔记本电脑'), findsOneWidget);
    expect(inList('projectList', '验证项目'), findsNothing);

    await tester.enterText(find.byKey(const Key('search-input-projectSearch')), 'xyz');
    await settle(tester);
    final empty = find.byKey(const Key('state-search-empty'));
    expect(empty, findsOneWidget);
    expect(find.descendant(of: empty, matching: find.text('没有匹配的项目')), findsOneWidget);
    expect(find.descendant(of: empty, matching: find.text('换个关键词试试')), findsOneWidget);
    await shot(tester, 'projects-09-search-empty');

    await tester.enterText(find.byKey(const Key('search-input-projectSearch')), '');
    await settle(tester);
    expect(inList('projectList', '换新笔记本电脑'), findsOneWidget);
    expect(inList('projectList', '验证项目'), findsOneWidget);
  });

  testWidgets('AC-PRJ-1 + UI-PRJ-11：归档项目后离场，列表排除 archived，选中回落', (tester) async {
    await launchApp(tester);
    await goProjects(tester);
    final newProjectId = await idOf('验证项目', Kind.project);

    await tapAndWait(tester, find.byKey(Key('project-row-$newProjectId')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      '验证项目',
      reason: 'detailArchiveProject 作用于当前选中项目',
    );
    await tapAndWait(tester, find.byKey(const Key('detailArchiveProject')));
    await settle(tester);

    expect(inList('projectList', '验证项目'), findsNothing, reason: 'AC-PRJ-1 列表排除 archived');
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      isNot('验证项目'),
      reason: 'UI-PRJ-11 选中项失效回落',
    );

    final db = await openDb();
    final row = await db.taskItemById(newProjectId);
    await db.close();
    expect(row!.status, Status.archived);

    // 归档详情出现该项目，行内类型字「项目」。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(inRoute('archive', find.text('验证项目')), findsOneWidget);
    await shot(tester, 'projects-10-archived');
  });
}
