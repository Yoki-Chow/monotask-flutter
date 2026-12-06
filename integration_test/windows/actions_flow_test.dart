// Windows 桌面端行动页取证（P7 行动页规格对齐工作包 + P6 删除确认工作包）。
// 覆盖判据：UI-ACT-6（完成态样式）、UI-ACT-16（已等 N 天）、UI-ACT-17（详情面板项目行）、
// UI-ACT-18（详情面板循环行）、UX-ACT-7（循环设置）、UX-ACT-9（进入多选即全选）、
// UX-ACT-10（「删除所选」先出确认对话框），
// UX-PRJ-5 与 AC-PRJ-3 经详情面板项目选择器改挂验证。
// 其余行动页判据（日程视图、批量移动 / 日程 / 标签、搜索等）的配方见地图 features/actions.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module actions
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<void> goActions(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
  }

  Future<String> idOf(String title, Kind kind) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  /// 列表行多时先滚进视口再点（地图 Gotchas）。
  Future<void> ensureRowVisible(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(Key('task-row-$id')));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('UX-ACT-1 + UI-ACT-1 + UI-ACT-4：进入行动页，列表按今天 / 明天 / 以后 / 等待中分组', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    expect(find.byKey(const Key('actionList')), findsOneWidget);
    expect(find.byKey(const Key('group-today')), findsOneWidget);
    expect(find.byKey(const Key('group-tomorrow')), findsNothing, reason: '种子里没有明天条目');
    expect(find.byKey(const Key('group-later')), findsOneWidget);
    expect(find.byKey(const Key('group-waiting')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('actionList')),
        matching: find.text('回复张老师关于家长会的事'),
      ),
      findsOneWidget,
    );
    expect(inList('actionList', '等装修队回报价单'), findsOneWidget, reason: '等待条目在行动列表底部');
    await shot(tester, 'actions-01-list');
  });

  testWidgets('UI-ACT-16：等待条目行尾「已等 N 天」，当天转入显示「已等 0 天」，不显示「刚转入」', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    expect(
      inList('actionList', '已等 0 天'),
      findsOneWidget,
      reason: 'UI-ACT-16 按文档字面：当天转入的等待条目显示「已等 0 天」',
    );
    expect(inList('actionList', '刚转入'), findsNothing);
    await shot(tester, 'actions-02-waiting-label');
  });

  testWidgets('UI-ACT-17 + UX-ACT-8 + UX-PRJ-5 + AC-PRJ-3：详情面板项目行更改挂载，只改挂载不触发完成，原项目不再列出', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    final itemId = await idOf('列出候选机型与评测', Kind.action);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    final tripId = await idOf('五一家庭旅行', Kind.project);
    final panel = find.byKey(const Key('detail-panel'));

    await ensureRowVisible(tester, itemId);
    await tapAndWait(tester, find.byKey(Key('task-row-$itemId')));
    await settle(tester);
    expect(panel, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.text('项目：')),
      findsOneWidget,
      reason: 'UI-ACT-17 项目行标签「项目」（面板字段行渲染约定带全角冒号）',
    );
    expect(
      find.descendant(of: panel, matching: find.text('换新笔记本电脑')),
      findsOneWidget,
      reason: '项目行值为所属项目名',
    );
    expect(find.descendant(of: panel, matching: find.text('未关联')), findsNothing);

    await tapAndWait(tester, find.byKey(const Key('detailProjectEdit')));
    await settle(tester);
    final detach = find.byKey(const Key('detailProject-option-detach'));
    final optTrip = find.byKey(Key('detailProject-option-$tripId'));
    final optLaptop = find.byKey(Key('detailProject-option-$laptopId'));
    expect(
      find.descendant(of: detach, matching: find.text('脱离项目（独立行动）')),
      findsOneWidget,
      reason: 'UI-ACT-17 选择器首项「脱离项目（独立行动）」',
    );
    expect(optTrip, findsOneWidget);
    expect(optLaptop, findsOneWidget);
    // 项目按名称排序（UTF-16 码点序：「五」在「换」前），脱离项固定第一。
    expect(
      tester.getTopLeft(detach).dy,
      lessThan(tester.getTopLeft(optTrip).dy),
      reason: '脱离项是首项',
    );
    expect(
      tester.getTopLeft(optTrip).dy,
      lessThan(tester.getTopLeft(optLaptop).dy),
      reason: '项目按名称排序',
    );
    await shot(tester, 'actions-03-project-picker');

    await tapAndWait(tester, optTrip);
    await waitUntilGone(tester, optTrip, reason: '选中即关闭选择器');
    await waitFor(
      tester,
      find.descendant(of: panel, matching: find.text('五一家庭旅行')),
      reason: 'UI-ACT-17 选中即保存，项目行更新',
    );
    expect(find.descendant(of: panel, matching: find.text('换新笔记本电脑')), findsNothing);

    final db = await openDb();
    final row = await db.taskItemById(itemId);
    await db.close();
    expect(row!.parentID, tripId, reason: 'AC-PRJ-3 改挂到另一项目');
    expect(row.status.name, 'active', reason: 'UI-ACT-17 只改挂载，不触发完成');
    expect(row.kind.name, 'action');

    // AC-PRJ-3：原项目详情不再列出，新项目列出。
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    expect(find.byKey(const Key('route-projects')), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    expect(
      inList('projectChildren', '列出候选机型与评测'),
      findsNothing,
      reason: 'AC-PRJ-3 原项目详情不再列出',
    );
    await tapAndWait(tester, find.byKey(Key('project-row-$tripId')));
    await settle(tester);
    expect(
      inList('projectChildren', '列出候选机型与评测'),
      findsOneWidget,
      reason: 'AC-PRJ-3 新项目详情列出',
    );

    // 「未关联」档：独立行动的详情项目行，取消选择器不改挂载。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    final catFoodId = await idOf('买猫粮', Kind.action);
    await ensureRowVisible(tester, catFoodId);
    await tapAndWait(tester, find.byKey(Key('task-row-$catFoodId')));
    await settle(tester);
    expect(
      find.descendant(of: panel, matching: find.text('未关联')),
      findsOneWidget,
      reason: '无所属项目显示「未关联」',
    );
    await tapAndWait(tester, find.byKey(const Key('detailProjectEdit')));
    await settle(tester);
    expect(find.byKey(const Key('detailProject-option-detach')), findsOneWidget);
    expect(find.byKey(Key('detailProject-option-$laptopId')), findsOneWidget);
    expect(find.byKey(Key('detailProject-option-$tripId')), findsOneWidget);
    await tapAndWait(tester, find.text('取消'));
    await settle(tester);
    expect(
      find.descendant(of: panel, matching: find.text('未关联')),
      findsOneWidget,
      reason: '取消不保存',
    );
    final db2 = await openDb();
    expect((await db2.taskItemById(catFoodId))!.parentID, isNull);
    await db2.close();
    await shot(tester, 'actions-03-project-unattached');
  });

  testWidgets('UI-ACT-18 + UX-ACT-7：详情面板循环行更改天数，保存只改循环不动日程；无日程提示并禁用保存', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    final reviewId = await idOf('每周复盘', Kind.action);
    final noScheduleId = await idOf('列出候选机型与评测', Kind.action);
    final db0 = await openDb();
    final before = await db0.taskItemById(reviewId);
    await db0.close();
    expect(before!.recurrenceDays, 7);
    final scheduledBefore = before.scheduledAt;
    final panel = find.byKey(const Key('detail-panel'));

    await ensureRowVisible(tester, reviewId);
    await tapAndWait(tester, find.byKey(Key('task-row-$reviewId')));
    await settle(tester);
    expect(
      find.descendant(of: panel, matching: find.text('循环：')),
      findsOneWidget,
      reason: 'UI-ACT-18 循环行标签「循环」（面板字段行渲染约定带全角冒号）',
    );
    expect(find.descendant(of: panel, matching: find.text('每 7 天')), findsOneWidget);

    await tapAndWait(tester, find.byKey(const Key('detailRecurrenceEdit')));
    await settle(tester);
    expect(find.byKey(const Key('recurrence-input')), findsOneWidget);
    expect(textOf(tester, 'recurrence-input'), '7', reason: '预填当前循环天数');
    expect(find.text('循环需要先设日程'), findsNothing, reason: '有日程不提示');
    await tester.enterText(find.byKey(const Key('recurrence-input')), '0');
    await tester.pump();
    expect(
      tester
          .widget<ShadButton>(find.byKey(const Key('recurrence-confirm')))
          .onPressed,
      isNull,
      reason: '天数须为正整数，0 禁用「保存」',
    );
    await tester.enterText(find.byKey(const Key('recurrence-input')), '3');
    await tester.pump();
    expect(
      tester
          .widget<ShadButton>(find.byKey(const Key('recurrence-confirm')))
          .onPressed,
      isNotNull,
    );
    await tapAndWait(tester, find.byKey(const Key('recurrence-confirm')));
    await waitUntilGone(tester, find.byKey(const Key('recurrence-input')));
    await waitFor(
      tester,
      find.descendant(of: panel, matching: find.text('每 3 天')),
      reason: 'UI-ACT-18 保存后循环行更新',
    );
    expect(inList('actionList', '3 天'), findsOneWidget, reason: '行尾循环 chip 同步');
    final db1 = await openDb();
    final after = await db1.taskItemById(reviewId);
    await db1.close();
    expect(after!.recurrenceDays, 3, reason: 'AC-ACT-4 循环天数落库');
    expect(after.scheduledAt, scheduledBefore, reason: '保存只改循环天数，不动日程');
    expect(after.status.name, 'active');
    await shot(tester, 'actions-04-recurrence');

    // 无日程条目：弹窗顶部提示「循环需要先设日程」，「保存」禁用，取消不改。
    await ensureRowVisible(tester, noScheduleId);
    await tapAndWait(tester, find.byKey(Key('task-row-$noScheduleId')));
    await settle(tester);
    expect(find.descendant(of: panel, matching: find.text('不循环')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailRecurrenceEdit')));
    await settle(tester);
    expect(
      find.text('循环需要先设日程'),
      findsOneWidget,
      reason: 'UX-ACT-7 scheduledAt 必填，无日程给提示',
    );
    expect(textOf(tester, 'recurrence-input'), '');
    expect(
      tester
          .widget<ShadButton>(find.byKey(const Key('recurrence-confirm')))
          .onPressed,
      isNull,
      reason: '无日程时「保存」禁用',
    );
    await tester.enterText(find.byKey(const Key('recurrence-input')), '5');
    await tester.pump();
    expect(
      tester
          .widget<ShadButton>(find.byKey(const Key('recurrence-confirm')))
          .onPressed,
      isNull,
      reason: '无日程时输入有效天数「保存」仍禁用',
    );
    await tapAndWait(tester, find.text('取消'));
    await settle(tester);
    expect(
      find.descendant(of: panel, matching: find.text('不循环')),
      findsOneWidget,
      reason: '取消不改',
    );
  });

  testWidgets('UI-ACT-6：完成圈 success 绿底白勾，标题 textFaint 不加删除线；弱化行无删除线', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    final colors = routeColors(tester, 'actions');
    final id = await idOf('回复张老师关于家长会的事', Kind.action);
    final row = find.byKey(Key('task-row-$id'));
    final dot = find.descendant(of: row, matching: find.byKey(const Key('completeDot')));

    await tapAndWait(tester, dot);
    await settle(tester);
    expect(
      inList('actionList', '回复张老师关于家长会的事'),
      findsOneWidget,
      reason: '今天有日程的条目完成后以完成行留在今天组',
    );
    expect(find.descendant(of: row, matching: find.byIcon(LucideIcons.check)), findsOneWidget);
    expect(
      tester.widget<GestureDetector>(dot).onTap,
      isNull,
      reason: '完成行不再响应完成点击',
    );
    final circle = tester.widget<Container>(
      find.descendant(of: row, matching: find.byKey(const Key('completeDotCircle'))),
    );
    expect(
      (circle.decoration! as BoxDecoration).color,
      colors.custom['success'],
      reason: 'UI-ACT-6 完成圈底 success 绿（原为 primary）',
    );
    expect(
      tester
          .widget<Icon>(
            find.descendant(of: row, matching: find.byIcon(LucideIcons.check)),
          )
          .color,
      colors.primaryForeground,
      reason: 'UI-ACT-6 白勾',
    );
    final title = tester.widget<Text>(
      find.descendant(of: row, matching: find.text('回复张老师关于家长会的事')),
    );
    expect(title.style!.color, colors.custom['textFaint'], reason: '完成态标题 textFaint');
    expect(
      title.style!.decoration,
      isNot(TextDecoration.lineThrough),
      reason: 'UI-ACT-6 不加删除线',
    );

    final laterId = await idOf('排三天行程单', Kind.action);
    await ensureRowVisible(tester, laterId);
    final laterTitle = tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('task-row-$laterId')),
        matching: find.text('排三天行程单'),
      ),
    );
    expect(laterTitle.style!.color, colors.custom['textFaint'], reason: '弱化行 textFaint');
    expect(
      laterTitle.style!.decoration,
      isNot(TextDecoration.lineThrough),
      reason: '弱化行无删除线',
    );
    await shot(tester, 'actions-05-completed-style');
  });

  testWidgets('UX-ACT-9 + UI-ACT-2 + UI-ACT-7：点「多选」进入即全选当前列表，点行切换选中，Esc 退出', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    // 此刻活跃行动 7 条：种子 8 条减去上一步完成归档的「回复张老师关于家长会的事」。
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    expect(find.byKey(const Key('batch-panel')), findsOneWidget);
    expect(find.byKey(const Key('detail-panel')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 7 项',
      reason: 'UX-ACT-9 进入即全选当前列表',
    );
    expect(find.byKey(const Key('tab-actions')), findsNothing, reason: '多选时状态 tab 隐藏');

    final id = await idOf('列出候选机型与评测', Kind.action);
    await ensureRowVisible(tester, id);
    await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 6 项',
      reason: '点行切换选中',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing, reason: 'Esc 退出多选');
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    await shot(tester, 'actions-06-multiselect');
  });

  testWidgets('UX-ACT-10 + UI-SHELL-15：多选「删除所选」先出确认对话框，取消不写库，确认逐条进回收站并退出多选', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    // 此刻活跃行动 7 条（种子 8 条减去 UI-ACT-6 测试完成归档的「回复张老师关于家长会的事」），
    // 与 UX-ACT-9 测试同一起点。等待条目不在多选列表内，删除不涉及。
    final waitingId = await idOf('等装修队回报价单', Kind.waiting);
    final gone1 = await idOf('列出候选机型与评测', Kind.action);
    final gone2 = await idOf('迁移数据与旧机清理', Kind.action);

    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 7 项',
      reason: '进入即全选当前列表',
    );

    // 取消：不写库，多选保持（UX-ACT-10 确认后才执行）。
    await tapAndWait(tester, find.byKey(const Key('batch-delete')));
    expect(find.byKey(const Key('batchDeleteConfirm-confirm')), findsOneWidget);
    expect(
      find.text('所选 7 条会进入回收站，可从沉淀的回收站恢复'),
      findsOneWidget,
      reason: '对话框说明带所选条数',
    );
    await tapAndWait(tester, find.byKey(const Key('batchDeleteConfirm-cancel')));
    await settle(tester);
    expect(find.byKey(const Key('batch-panel')), findsOneWidget, reason: '取消后多选保持');
    final db1 = await openDb();
    final g1 = await db1.taskItemById(gone1);
    final g2 = await db1.taskItemById(gone2);
    await db1.close();
    expect(g1!.status.name, 'active', reason: '取消后不写库');
    expect(g2!.status.name, 'active');

    // 确认：逐条进回收站，结束后退出多选（UX-ACT-10）。
    // 7 条逐条写库要时间，退出多选用有界等待，不用固定 300ms。
    await tapAndWait(tester, find.byKey(const Key('batch-delete')));
    await tapAndWait(tester, find.byKey(const Key('batchDeleteConfirm-confirm')));
    await waitUntilGone(
      tester,
      find.byKey(const Key('selection-bar')),
      reason: '结束后退出多选',
    );
    expect(inList('actionList', '列出候选机型与评测'), findsNothing);
    expect(inList('actionList', '迁移数据与旧机清理'), findsNothing);
    final db2 = await openDb();
    final d1 = await db2.taskItemById(gone1);
    final d2 = await db2.taskItemById(gone2);
    final w = await db2.taskItemById(waitingId);
    await db2.close();
    expect(d1!.status.name, 'trashed');
    expect(d2!.status.name, 'trashed');
    expect(w!.status.name, 'active', reason: '等待条目不在所选列表，不受影响');
    await shot(tester, 'actions-07-batch-delete');
  });
}
