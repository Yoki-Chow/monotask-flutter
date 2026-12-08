// Windows 桌面端行动页取证（P7 行动页规格对齐 + P6 删除确认 + P9 撤销窗口工作包）。
// 覆盖判据：UI-ACT-6（完成态样式与「撤销完成」语义）、UI-ACT-16（已等 N 天）、
// UI-ACT-17（详情面板项目行）、UI-ACT-18（详情面板循环行）、UX-ACT-7（循环设置）、
// UX-ACT-9（进入多选即全选）、UX-ACT-10（「删除所选」先出确认对话框），
// UX-PRJ-5 与 AC-PRJ-3 经详情面板项目选择器改挂验证；
// AC-ACT-6 的撤销段与提交段、UX-ACT-3/4（撤销窗口）、AC-ACT-9 的整批撤销段、
// UX-ACT-11（退出多选 / 切模块 / 重启后不可撤销）、UI-ACT-7（整批撤销条）、
// AC-ACT-4（spawnedFromID 前驱指针）与循环行整批撤销的序列规则补偿。
// 其余行动页判据（日程视图、批量移动 / 日程 / 标签、搜索等）的配方见地图 features/actions.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module actions
import 'package:drift/drift.dart' show Variable;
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

  testWidgets('UX-ACT-1 + UI-ACT-1 + UI-ACT-4 + UX-ACT-13：进入行动页，列表按今天 / 明天 / 以后 / 等待中排列，无分组标题无 tab', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    expect(find.byKey(const Key('actionList')), findsOneWidget);
    // 不显示分组标题（UI-ACT-4）：四组的标题文案在 actionList 内都不出现。
    for (final title in ['以后', '等待中']) {
      expect(
        find.descendant(of: find.byKey(const Key('actionList')), matching: find.text(title)),
        findsNothing,
        reason: '不显示分组标题',
      );
    }
    for (final prefix in ['今天 · ', '明天 · ']) {
      expect(
        find.descendant(
          of: find.byKey(const Key('actionList')),
          matching: find.textContaining(prefix),
        ),
        findsNothing,
        reason: '不显示分组标题',
      );
    }
    // 页内没有「行动」「等待中」tab（UX-ACT-13）；侧栏的「等待中」在 nav-rail 下。
    expect(
      find.descendant(of: find.byKey(const Key('route-actions')), matching: find.text('等待中')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('actionList')),
        matching: find.text('回复张老师关于家长会的事'),
      ),
      findsOneWidget,
    );
    expect(inList('actionList', '等装修队回报价单'), findsOneWidget, reason: '等待条目在行动列表底部');
    // 顺序（UI-ACT-4）：今天 → 以后（有日程在前、无日程在后）→ 等待中。
    // 同段内同日程的行按 id 兜底，不断言相对顺序（地图 README 基线前提）。
    double dy(String id) => tester.getTopLeft(find.byKey(Key('task-row-$id'))).dy;
    final todayId = await idOf('回复张老师关于家长会的事', Kind.action);
    final scheduledLaterIds = [
      await idOf('买猫粮', Kind.action),
      await idOf('订机票', Kind.action),
      await idOf('每周复盘', Kind.action),
    ];
    final unscheduledIds = [
      await idOf('列出候选机型与评测', Kind.action),
      await idOf('等促销下单', Kind.action),
      await idOf('迁移数据与旧机清理', Kind.action),
      await idOf('排三天行程单', Kind.action),
    ];
    final waitingId = await idOf('等装修队回报价单', Kind.waiting);
    for (final id in scheduledLaterIds) {
      expect(dy(todayId), lessThan(dy(id)), reason: '今天段在最上');
    }
    for (final scheduled in scheduledLaterIds) {
      for (final unscheduled in unscheduledIds) {
        expect(dy(scheduled), lessThan(dy(unscheduled)), reason: '有日程的以后段在无日程行动之前');
      }
    }
    for (final id in unscheduledIds) {
      expect(dy(id), lessThan(dy(waitingId)), reason: '等待段在最末');
    }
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
      reason: '完成先进乐观完成态，今天有日程的条目以完成行留在今天组（撤销窗口 3 秒）',
    );
    expect(find.descendant(of: row, matching: find.byIcon(LucideIcons.check)), findsOneWidget);
    expect(
      tester.widget<GestureDetector>(dot).onTap,
      isNotNull,
      reason: '撤销窗口内完成圈是「撤销完成」入口（UX-ACT-4）',
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == '撤销完成',
        ),
      ),
      findsOneWidget,
      reason: 'UI-ACT-6 撤销窗口内完成圈可访问名称「撤销完成」',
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

  testWidgets('UI-ACT-13 + UI-ACT-15：今日清空出 successSoft 横幅与灰字完成行，横幅判定乐观，有完成行不出空态', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 上一步（UI-ACT-6 测试）已把今天唯一条目「回复张老师关于家长会的事」
    // 完成提交（自动归档）：今天段为空且当天有已结条目，横幅立即成立。
    expect(find.byKey(const Key('banner-today')), findsOneWidget);
    expect(
      find.text('今天全部完成 · 以后还有 7 条行动'),
      findsOneWidget,
      reason: 'UI-ACT-15 第二档文案：以后还有 7 条（3 条带日程 + 4 条无日程）',
    );
    final doneId = await idOf('回复张老师关于家长会的事', Kind.action);
    final doneRow = find.byKey(Key('task-row-$doneId'));
    expect(
      find.descendant(of: doneRow, matching: find.byIcon(LucideIcons.check)),
      findsOneWidget,
      reason: '今天段顶部列灰字完成行',
    );
    expect(
      tester.getTopLeft(doneRow).dy,
      lessThan(
        tester.getTopLeft(find.byKey(Key('task-row-${await idOf('买猫粮', Kind.action)}'))).dy,
      ),
      reason: '完成行留在列表顶部（今天段）',
    );
    expect(find.byKey(const Key('state-empty')), findsNothing, reason: '有完成行不出空态');
    await shot(tester, 'actions-17-today-clear-banner');

    // 横幅判定乐观：造一条今天条目，完成态出现即保持横幅，计数不变（不等提交点）。
    String navCount() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('nav-item-0')),
            matching: find.textContaining(RegExp(r'^\d+$')),
          ),
        )
        .data!;
    expect(navCount(), '7', reason: '当前活跃行动 7 条（种子 8 条减已归档的今天条目）');
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), '今日清空条目');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    final freshId = await idOf('今日清空条目', Kind.action);
    expect(navCount(), '8', reason: '新建后计数 8');
    await tapAndWait(tester, find.byKey(Key('task-row-$freshId')));
    await settle(tester);
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('设为今天'),
      ),
    );
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await settle(tester);
    final freshRow = find.byKey(Key('task-row-$freshId'));
    await ensureRowVisible(tester, freshId);
    await tapAndWait(
      tester,
      find.descendant(of: freshRow, matching: find.byKey(const Key('completeDot'))),
    );
    await settle(tester);
    expect(find.byKey(const Key('banner-today')), findsOneWidget, reason: '横幅判定乐观：完成态出现即成立');
    expect(navCount(), '8', reason: 'AC-ACT-6 计数跟随数据库，提交点前不变');
    expect(
      tester.getTopLeft(freshRow).dy,
      lessThan(
        tester.getTopLeft(find.byKey(Key('task-row-${await idOf('买猫粮', Kind.action)}'))).dy,
      ),
      reason: '乐观完成行留在今天段（列表顶部）',
    );

    // 窗口内撤销丢弃，再经详情面板把这条清理进回收站（还原 7 条的起点）。
    await tapAndWait(
      tester,
      find.descendant(of: freshRow, matching: find.byKey(const Key('completeDot'))),
    );
    await settle(tester);
    expect(navCount(), '8', reason: '撤销即丢弃，无写入');
    await tapAndWait(tester, freshRow);
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    await waitUntilGone(tester, freshRow, reason: '清理后列表不再有它');
    expect(navCount(), '7', reason: '清理后回到 7 条（后面的多选测试按这个数断言）');
  });

  testWidgets('UI-ACT-3 + UX-ACT-5：点行打开详情面板再收起；筛选行收起后展开键移到页头尾部、新建行动左侧，可再展开', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 点行打开详情，收起（UX-ACT-5）。
    final catFoodId = await idOf('买猫粮', Kind.action);
    await ensureRowVisible(tester, catFoodId);
    await tapAndWait(tester, find.byKey(Key('task-row-$catFoodId')));
    await settle(tester);
    final panel = find.byKey(const Key('detail-panel'));
    expect(panel, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.text('买猫粮')),
      findsOneWidget,
    );
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await waitUntilGone(tester, panel, reason: '详情面板收起');

    // 筛选行收起（UI-ACT-3）：展开键移到页头尾部、「新建行动」左侧。
    await tapAndWait(tester, find.byKey(const Key('icon-button-collapse')));
    await settle(tester);
    expect(find.byKey(const Key('outline-action-multi')), findsNothing);
    final expand = find.byKey(const Key('icon-button-expand'));
    expect(expand, findsOneWidget, reason: '页头与列表之间只有这一个展开键');
    expect(
      find.descendant(of: find.byKey(const Key('page-header')), matching: expand),
      findsOneWidget,
      reason: 'UI-ACT-3 展开键在页头尾部',
    );
    expect(
      tester.getRect(expand).right,
      lessThanOrEqualTo(tester.getRect(find.byKey(const Key('newAction'))).left),
      reason: '展开键在「新建行动」左侧',
    );
    await shot(tester, 'actions-18-collapse-expand-in-header');
    await tapAndWait(tester, expand);
    await settle(tester);
    expect(find.byKey(const Key('outline-action-multi')), findsOneWidget, reason: '再点恢复筛选行');
  });

  testWidgets('UX-ACT-9 + UI-ACT-2 + UI-ACT-7：点「多选」进入即全选当前列表，点行切换选中，全选 / 取消全选 / 退出多选文字键生效，Ctrl+A 与 Esc 照旧', (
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
    expect(
      tester.getRect(find.byKey(const Key('selection-bar'))).top,
      greaterThanOrEqualTo(tester.getRect(find.byKey(const Key('page-header'))).bottom),
      reason: 'UI-ACT-2 选择条在页头下方',
    );
    // 三个文字键（UI-ACT-2）：「全选」「取消全选」「退出多选」。
    for (final entry in {
      'selection-all': '全选',
      'selection-none': '取消全选',
      'selection-exit': '退出多选',
    }.entries) {
      final key = find.byKey(Key(entry.key));
      expect(key, findsOneWidget, reason: 'UI-ACT-2 选择条文字键「${entry.value}」');
      expect(
        find.descendant(of: key, matching: find.text(entry.value)),
        findsOneWidget,
      );
    }

    final id = await idOf('列出候选机型与评测', Kind.action);
    await ensureRowVisible(tester, id);
    await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    await settle(tester);
    String count() =>
        tester.widget<Text>(find.byKey(const Key('selection-count'))).data!;
    expect(count(), '已选择 6 项', reason: '点行切换选中');

    // 「全选」：回到全选未完成条目（UX-ACT-9）。
    await tapAndWait(tester, find.byKey(const Key('selection-all')));
    await settle(tester);
    expect(count(), '已选择 7 项', reason: '全选不改变未完成条目数');
    // 「取消全选」：选中集清空，批量五操作全部禁用（UI-ACT-7）。
    await tapAndWait(tester, find.byKey(const Key('selection-none')));
    await settle(tester);
    expect(count(), '已选择 0 项', reason: '取消全选');
    for (final key in ['complete', 'move', 'schedule', 'tags', 'delete']) {
      expect(
        tester.widget<ShadButton>(find.byKey(Key('batch-$key'))).onPressed,
        isNull,
        reason: '未选中时「$key」禁用',
      );
    }
    await tapAndWait(tester, find.byKey(const Key('selection-all')));
    await settle(tester);
    expect(count(), '已选择 7 项', reason: '再点全选恢复');
    // 「退出多选」：选择条消失，页面仍在行动路由（UI-ACT-2）。
    await tapAndWait(tester, find.byKey(const Key('selection-exit')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing, reason: '退出多选');
    expect(find.byKey(const Key('route-actions')), findsOneWidget);

    // Ctrl+A（未在多选时）同样进入并全选未完成条目（UI-ACT-2 快捷键照旧）。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    expect(count(), '已选择 7 项', reason: 'Ctrl+A 进入并全选未完成条目');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing, reason: 'Esc 退出多选');
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    await shot(tester, 'actions-06-multiselect');
  });

  testWidgets('UI-SHELL-8 + UX-ACT-9：点「显示已完成」开关后焦点逃出壳层子树，Esc 仍退出多选', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 顺序先点开关再进多选：多选态筛选行整体隐藏（actions_page.dart 的
    // showChrome = wide && !_multiSelect），issue 正文写的「进多选后点开关」
    // 在界面上不可执行；可执行的用户路径是点开关（焦点逃出）→ 进多选 → Esc。
    // ShadSwitch.onTap 调 FocusScope.of(context).unfocus()，默认 scope disposition
    // 对壳层 FocusScope 取 enclosingScope 并把 primary focus 放到那里（home 路由的
    // ModalScope）。ModalScope 在壳层 CallbackShortcuts 之上，键事件从那里只向上冒，
    // Esc 退不出多选（#69）。点完记录焦点落点（探针取证）。
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    debugDumpFocusTree();
    // ignore: avoid_print
    print(
      'FOCUS-PROBE after switch: primary=${FocusManager.instance.primaryFocus}',
    );
    final db = await openDb();
    expect(await db.metaGet('showCompleted'), '1', reason: '开关开启已持久化');
    await db.close();

    // 进多选（进入即全选，UX-ACT-9）；点「多选」按钮不把焦点带回壳层子树。
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    // ignore: avoid_print
    print(
      'FOCUS-PROBE in multiselect: primary=${FocusManager.instance.primaryFocus}',
    );

    // UI-SHELL-8：Esc 顺序 = 收详情 → 页面处理 → 路由回退；无详情时页面处理
    // 这一环是退出多选，窗口有焦点就生效。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing, reason: 'Esc 退出多选');
    expect(find.byKey(const Key('route-actions')), findsOneWidget);

    // 还原「显示已完成」关闭档，后续测试回到默认。
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    final db2 = await openDb();
    expect(await db2.metaGet('showCompleted'), '0', reason: '还原为关闭');
    await db2.close();
  });

  testWidgets('UI-SHELL-8：同类排查：点筛选下拉、保存清单视图、侧栏项后 Esc 仍按顺序生效', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 先开详情面板，让「收详情」这一环有可观察对象。
    final id = await idOf('列出候选机型与评测', Kind.action);
    await ensureRowVisible(tester, id);
    Future<void> openDetail() async {
      await ensureRowVisible(tester, id);
      await tapAndWait(tester, find.byKey(Key('task-row-$id')));
      await settle(tester);
      expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    }

    // 筛选下拉（TagFilterDropdown）：面板是当前层，Esc 先退面板（design-system
    // 「Esc 退当前层」；面板 autofocus 在 portal 挂树时拿焦点），再 Esc 收详情
    //（UI-SHELL-8 第一环）。面板收起有 ~150ms 反向动画，用有界等待。
    await openDetail();
    await tapAndWait(tester, find.byKey(const Key('tab-tagFilter')));
    await settle(tester);
    expect(find.byKey(const Key('tagFilterMenu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitUntilGone(
      tester,
      find.byKey(const Key('tagFilterMenu')),
      reason: 'Esc 先退当前层（筛选下拉面板）',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsNothing, reason: '面板关闭后壳层 Esc 仍生效');

    // 保存为清单视图：对话框（根 overlay，不在壳层焦点链）取消后，Esc 收详情。
    await openDetail();
    await tapAndWait(tester, find.byKey(const Key('outline-action-saveView')));
    await settle(tester);
    expect(find.byKey(const Key('saveView-input')), findsOneWidget);
    await tapAndWait(
      tester,
      find.descendant(of: find.byType(ShadDialog), matching: find.text('取消')),
    );
    // 对话框 pop 有退场动画，用有界等待消失。
    await waitUntilGone(tester, find.byType(ShadDialog), reason: '对话框取消关闭');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsNothing, reason: '对话框关闭后壳层 Esc 仍生效');

    // 侧栏项（nav-archive，push 路由）：Esc 走路由回退回行动页。
    await tapAndWait(tester, find.byKey(const Key('nav-archive')));
    await settle(tester);
    expect(find.byKey(const Key('route-archive')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget, reason: 'Esc 回退到行动页');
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

  // ---- P9 撤销窗口与整批撤销（AC-ACT-6 撤销段、AC-ACT-9 整批撤销段、
  // UX-ACT-3/4/10/11、UI-ACT-6「撤销完成」、UI-ACT-7 整批撤销条）----

  /// 造一条无日程行动（用户路径：页头「新建行动」）。
  Future<void> newItem(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    // 写库偶发超过 300ms（地图 Gotchas），可见终态用有界等待。
    await waitFor(tester, inList('actionList', title), reason: '新行动落「以后」组');
  }

  /// 当前库里的活跃行动 id 集（多选里反选目标行用）。
  Future<Set<String>> activeActionIds() async {
    final db = await openDb();
    final rows = await db.customSelect(
      "SELECT id FROM task_items WHERE kind = 'action' AND status = 'active'",
    ).get();
    await db.close();
    return rows.map((r) => r.data['id'] as String).toSet();
  }

  /// 有界轮询库侧状态（fire-and-forget 的提交点落库需要一点真实时间）。
  Future<String> pollStatus(String id, String want) async {
    var status = '';
    for (var i = 0; i < 25; i++) {
      final db = await openDb();
      final row = await db.taskItemById(id);
      await db.close();
      status = row!.status.name;
      if (status == want) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return status;
  }

  /// 进多选并把目标之外的行全部点掉（进入即全选，点行切换选中）。
  Future<void> selectOnly(WidgetTester tester, Set<String> targets) async {
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    final all = await activeActionIds();
    for (final id in all.where((i) => !targets.contains(i))) {
      await ensureRowVisible(tester, id);
      await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    }
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 ${targets.length} 项',
      reason: '目标行留在多选里',
    );
  }

  testWidgets('AC-ACT-6 + UX-ACT-3 + UX-ACT-4：完成进乐观完成态计数不变，窗口内撤销丢弃不写库，窗口结束提交离场进归档', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 行动计数读侧栏一级项（页内 tab 已取消，UI-ACT-4）。
    String navCount() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('nav-item-0')),
            matching: find.textContaining(RegExp(r'^\d+$')),
          ),
        )
        .data!;

    // 前面的测试已把种子行动全部归档 / 进回收站，这里造一条无日程行动作对象。
    await newItem(tester, '撤销窗口条目');
    final id = await idOf('撤销窗口条目', Kind.action);
    final row = find.byKey(Key('task-row-$id'));
    final dot = find.descendant(
      of: row,
      matching: find.byKey(const Key('completeDot')),
    );

    await tapAndWait(tester, dot);
    await settle(tester);
    expect(navCount(), '1', reason: 'AC-ACT-6 乐观完成态下行动计数不变（前面的测试已清空种子行动，新建后为 1；计数跟随数据库，不等提交点）');
    expect(
      find.descendant(of: row, matching: find.byIcon(LucideIcons.check)),
      findsOneWidget,
      reason: '乐观完成态行首实底勾',
    );
    final db1 = await openDb();
    final during = await db1.taskItemById(id);
    await db1.close();
    expect(during!.status.name, 'active', reason: '撤销窗口内不写库');
    expect(during.archivedAt, isNull);

    // 窗口内再点完成圈 = 撤销（丢弃）：条目回未完成，仍无写入。
    await tapAndWait(tester, dot);
    await settle(tester);
    expect(
      find.descendant(of: row, matching: find.byIcon(LucideIcons.check)),
      findsNothing,
      reason: '撤销后行回未完成',
    );
    final db2 = await openDb();
    final afterUndo = await db2.taskItemById(id);
    await db2.close();
    expect(afterUndo!.status.name, 'active', reason: '撤销即丢弃：不写库，条目回未完成');
    expect(navCount(), '1', reason: '撤销后计数仍不变');
    await shot(tester, 'actions-08-undo-window-discarded');

    // 不撤销：真实时钟过 3 秒窗口，提交点落库，条目离场进归档。
    await tapAndWait(tester, dot);
    await settle(tester);
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await waitUntilGone(tester, row, reason: '窗口结束提交后条目离场（无日程）');
    expect(await pollStatus(id, 'archived'), 'archived', reason: '自动归档下提交直达 archived');
    final db3 = await openDb();
    final committed = await db3.taskItemById(id);
    await db3.close();
    expect(committed!.archivedAt, isNotNull, reason: '归档时间一并落列');

    await tapAndWait(tester, find.byKey(const Key('nav-archive')));
    await settle(tester);
    expect(
      find.byKey(Key('archive-restore-$id')),
      findsOneWidget,
      reason: 'AC-ACT-6 归档出现该条',
    );
    await shot(tester, 'actions-08-undo-committed-archive');
  });

  testWidgets('AC-ACT-9 + UX-ACT-10 + UX-ACT-11 + UI-ACT-7：多选批量标记完成出整批撤销条，窗口内整批撤销回未完成，提交后撤销走补偿，退出多选后不可撤销', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    await newItem(tester, '整批撤销甲');
    await newItem(tester, '整批撤销乙');
    final idA = await idOf('整批撤销甲', Kind.action);
    final idB = await idOf('整批撤销乙', Kind.action);
    await selectOnly(tester, {idA, idB});

    // 批量标记完成：多选保持，整批撤销条出现，未到提交点不写库。
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await settle(tester);
    expect(
      find.byKey(const Key('selection-bar')),
      findsOneWidget,
      reason: 'AC-ACT-9 批量完成后多选状态保持',
    );
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsOneWidget,
      reason: 'UI-ACT-7 整批撤销条固定面板底部',
    );
    await shot(tester, 'actions-09-batch-undo-bar');
    final db1 = await openDb();
    final a1 = await db1.taskItemById(idA);
    final b1 = await db1.taskItemById(idB);
    await db1.close();
    expect(a1!.status.name, 'active', reason: '两行乐观完成态保持 3 秒，窗口内不写库');
    expect(b1!.status.name, 'active');

    // 3 秒内整批撤销：两行全部回未完成，无写入，入口消失。
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await settle(tester);
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsNothing,
      reason: '撤销后入口消失',
    );
    final db2 = await openDb();
    final a2 = await db2.taskItemById(idA);
    final b2 = await db2.taskItemById(idB);
    await db2.close();
    expect(a2!.status.name, 'active', reason: 'AC-ACT-9 整批撤销后两行全部回未完成');
    expect(b2!.status.name, 'active');

    // 不撤销再走一遍：真实时钟过 3 秒提交（archived、离场），多选与撤销条保持；
    // 提交后的整批撤销逐条反向迁移（archived → active）。
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await settle(tester);
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);
    final db3 = await openDb();
    final a3 = await db3.taskItemById(idA);
    final b3 = await db3.taskItemById(idB);
    await db3.close();
    expect(a3!.status.name, 'archived', reason: '窗口结束提交（自动归档）');
    expect(b3!.status.name, 'archived');
    expect(find.byKey(const Key('selection-bar')), findsOneWidget, reason: '多选状态保持');
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsOneWidget,
      reason: '提交后撤销条仍在（补偿路径）',
    );
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await waitFor(tester, inList('actionList', '整批撤销甲'), reason: '补偿后回到列表');
    final db4 = await openDb();
    final a4 = await db4.taskItemById(idA);
    final b4 = await db4.taskItemById(idB);
    await db4.close();
    expect(a4!.status.name, 'active', reason: '已提交的非循环行逐条反向迁移');
    expect(b4!.status.name, 'active');
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsNothing,
    );

    // 退出多选后不可撤销：重进多选不再出现撤销条（UX-ACT-11）。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(
      inRoute('actions', find.textContaining('上一次')),
      findsNothing,
      reason: 'UX-ACT-11 退出多选后不可撤销',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await shot(tester, 'actions-10-batch-undo-after-exit');
  });

  testWidgets('AC-ACT-6 + UX-ACT-11：离开行动列表即到提交点，切模块后挂起完成已落库、多选随之退出', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);
    await newItem(tester, '离场提交条目');
    final id = await idOf('离场提交条目', Kind.action);
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$id')),
        matching: find.byKey(const Key('completeDot')),
      ),
    );
    await settle(tester);
    // 不到 3 秒就切走：提交点 = 撤销窗口结束、离开行动列表、关闭应用三者先到。
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsNothing);
    expect(
      await pollStatus(id, 'archived'),
      'archived',
      reason: 'AC-ACT-6 提交点随离开行动列表到达，挂起完成落库',
    );

    // 应用内切换模块退出多选，撤销入口随之消失（UX-ACT-11）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
    expect(inRoute('actions', find.textContaining('上一次')), findsNothing);
    await shot(tester, 'actions-11-committed-on-leave');
  });

  testWidgets('AC-ACT-4 + AC-ACT-9：循环实例批量完成物化后继并写前驱指针，提交后整批撤销按序列规则补偿', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 自造循环实例（种子的「每周复盘」已被前面的删除测试清走）：
    // 新建 → 详情「设为今天」→ 循环行「更改」设 7 天。
    await newItem(tester, '循环撤销实例');
    final reviewId = await idOf('循环撤销实例', Kind.action);
    await ensureRowVisible(tester, reviewId);
    await tapAndWait(tester, find.byKey(Key('task-row-$reviewId')));
    await settle(tester);
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('设为今天'),
      ),
    );
    await settle(tester);
    // 先等「设为今天」写库并刷新条目流（行尾出现时间 chip），否则循环弹窗
    // 拿到的 item 还没有日程，「保存」被禁用（实机复现过一次的竞态）。
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$reviewId')),
        matching: find.text('09:00'),
      ),
      reason: '设为今天已写库并刷新流，循环弹窗据此启用「保存」',
    );
    await tapAndWait(tester, find.byKey(const Key('detailRecurrenceEdit')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('recurrence-input')), '7');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('recurrence-confirm')));
    await waitUntilGone(tester, find.byKey(const Key('recurrence-input')));
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await settle(tester);
    final db0 = await openDb();
    final review0 = await db0.taskItemById(reviewId);
    await db0.close();
    expect(review0!.recurrenceDays, 7, reason: '循环天数落库');
    expect(review0.scheduledAt, isNotNull, reason: '循环锚定日程');

    await newItem(tester, '整批循环同伴');
    final mateId = await idOf('整批循环同伴', Kind.action);
    await selectOnly(tester, {reviewId, mateId});

    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);

    // 旧实例 archived；后继物化且 spawnedFromID 指向旧实例（AC-ACT-4 前驱指针，
    // P10 序列规则的衔接点）。
    final db1 = await openDb();
    final old1 = await db1.taskItemById(reviewId);
    final succRows = await db1.customSelect(
      "SELECT id, scheduledAt FROM task_items "
      "WHERE spawnedFromID = ? AND status = 'active'",
      variables: [Variable.withString(reviewId)],
    ).get();
    await db1.close();
    expect(old1!.status.name, 'archived', reason: '循环旧实例完成即归档');
    expect(succRows, hasLength(1), reason: '恰好物化一个后继实例');
    final succId = succRows.single.data['id'] as String;
    final succAt = succRows.single.data['scheduledAt'] as int;
    final expectedAt =
        DateTime.now().millisecondsSinceEpoch + 7 * 24 * 60 * 60 * 1000;
    expect(
      (succAt - expectedAt).abs(),
      lessThan(6500),
      reason: 'scheduledAt = 完成时刻 + N 天（含撤销窗口 3.4 秒余量）',
    );

    // 提交后整批撤销：循环行按序列规则补偿（本实例回 active、后继软删进回收站），
    // 非循环同伴反向迁移。
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await settle(tester);
    final db2 = await openDb();
    final old2 = await db2.taskItemById(reviewId);
    final succ2 = await db2.taskItemById(succId);
    final mate2 = await db2.taskItemById(mateId);
    await db2.close();
    expect(old2!.status.name, 'active', reason: '序列末端补偿：旧实例回 active');
    expect(old2.archivedAt, isNull, reason: '清归档时间');
    expect(succ2!.status.name, 'trashed', reason: '后继实例软删进回收站（系统回滚）');
    expect(succ2.statusBeforeTrash, 'active', reason: '回收站内按现有规则可恢复');
    expect(mate2!.status.name, 'active', reason: '非循环行逐条反向迁移');
    await shot(tester, 'actions-12-recurring-batch-undo');
  });

  var restartUndoId = '';

  testWidgets('UX-ACT-11：撤销状态放内存——重启前撤销条在，重启边界提交挂起完成', (tester) async {
    await launchApp(tester);
    await goActions(tester);
    await newItem(tester, '重启撤销条');
    restartUndoId = await idOf('重启撤销条', Kind.action);
    await selectOnly(tester, {restartUndoId});
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await settle(tester);
    expect(
      inRoute('actions', find.text('上一次：已完成 1 项 · 撤销')),
      findsOneWidget,
    );
    await shot(tester, 'actions-13-undo-bar-before-restart');
    // 测试在此结束：widget 树重置等效应用重启（重启边界 = 提交点）。
  });

  testWidgets('UX-ACT-11：重启后撤销条不在（内存态不持久），挂起完成已提交', (tester) async {
    await launchApp(tester);
    await goActions(tester);
    expect(
      await pollStatus(restartUndoId, 'archived'),
      'archived',
      reason: '重启边界（离开行动列表）把挂起完成提交',
    );
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(
      inRoute('actions', find.textContaining('上一次')),
      findsNothing,
      reason: '重启后整批撤销条不在：撤销状态只在内存（工作包实验）',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await shot(tester, 'actions-14-undo-bar-after-restart');
  });

  /// 造一条循环 7 天的行动（用户路径：新建 → 详情「设为今天」→ 循环行改 7）。
  /// 返回旧实例 id；后继实例靠 spawnedFromID 二开库定位。
  Future<String> newRecurring7(WidgetTester tester, String title) async {
    await newItem(tester, title);
    final id = await idOf(title, Kind.action);
    await ensureRowVisible(tester, id);
    await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    await settle(tester);
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('设为今天'),
      ),
    );
    await settle(tester);
    // 同上：等流刷新（行尾时间 chip）再开循环弹窗，避免「保存」被禁用的竞态。
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$id')),
        matching: find.text('09:00'),
      ),
      reason: '设为今天已写库并刷新流，循环弹窗据此启用「保存」',
    );
    await tapAndWait(tester, find.byKey(const Key('detailRecurrenceEdit')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('recurrence-input')), '7');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('recurrence-confirm')));
    await waitUntilGone(tester, find.byKey(const Key('recurrence-input')));
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await settle(tester);
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row!.recurrenceDays, 7, reason: '循环天数落库');
    expect(row.scheduledAt, isNotNull, reason: '循环锚定日程');
    return id;
  }

  /// spawnedFromID 指向 [id] 且 active 的后继实例 id（恰一条）。
  Future<String> activeSuccessorOf(String id) async {
    final db = await openDb();
    final rows = await db.customSelect(
      "SELECT id FROM task_items "
      "WHERE spawnedFromID = ? AND status = 'active'",
      variables: [Variable.withString(id)],
    ).get();
    await db.close();
    expect(rows, hasLength(1), reason: 'AC-ACT-4 恰好物化一个后继实例');
    return rows.single.data['id'] as String;
  }

  testWidgets('AC-ACT-8：循环序列补偿——整批撤销把序列末端实例回未完成、后继软删进回收站；更早实例不在本批不被撤销', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 链条 i1 → i2 → i3：分两批各完成一次（每批各自过撤销窗口到提交点）。
    final i1 = await newRecurring7(tester, '序列补偿链条');
    await selectOnly(tester, {i1});
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);
    final i2 = await activeSuccessorOf(i1);

    // 第二批：完成后 i2 也到提交点，物化 i3。整批撤销入口指向上一次（完成 i2）。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await selectOnly(tester, {i2});
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);
    final i3 = await activeSuccessorOf(i2);
    expect(
      inRoute('actions', find.text('上一次：已完成 1 项 · 撤销')),
      findsOneWidget,
      reason: 'UI-ACT-7 整批撤销条指向上一次批量操作',
    );

    // 撤销 2（序列末端）：i2 回未完成，i3 软删进回收站（系统路径，不弹确认）。
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await settle(tester);
    expect(
      inRoute('actions', find.textContaining('上一次')),
      findsNothing,
      reason: 'UX-ACT-11 撤销后入口消失',
    );

    final db = await openDb();
    final r1 = await db.taskItemById(i1);
    final r2 = await db.taskItemById(i2);
    final r3 = await db.taskItemById(i3);
    await db.close();
    expect(r1!.status.name, 'archived',
        reason: 'AC-ACT-8 更早实例不在本批，撤销入口已消失，保持归档');
    expect(r2!.status.name, 'active', reason: 'AC-ACT-8 撤销 2 后 2 回未完成');
    expect(r2.archivedAt, isNull, reason: '补偿清归档时间');
    expect(r2.spawnedFromID, i1, reason: 'P10 验收：二开库断言前驱指针');
    expect(r3!.status.name, 'trashed', reason: 'AC-ACT-8 3 进回收站（系统回滚）');
    expect(r3.statusBeforeTrash, 'active', reason: '回收站内可恢复');
    expect(r3.spawnedFromID, i2, reason: 'P10 验收：二开库断言前驱指针');
    await shot(tester, 'actions-15-sequence-undo');
  });

  // ---- P12 剩余规格缺口（1）：显示已完成开启档（AC-ACT-7 / UI-ACT-10）----

  testWidgets('AC-ACT-7 + UI-ACT-10：显示已完成开启完成一条行动立即写库并归入「已完成」组，计数随之减少；再撤销条目回未完成、从组消失，归档里同步消失', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 行动计数读侧栏一级项（页内 tab 已取消，UI-ACT-4）。
    String navCount() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('nav-item-0')),
            matching: find.textContaining(RegExp(r'^\d+$')),
          ),
        )
        .data!;

    // 开关开启（即时生效并持久化，UI-FLT-5）。
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    final db0 = await openDb();
    final flag = await db0.metaGet('showCompleted');
    await db0.close();
    expect(flag, '1', reason: '开关即时落 meta（showCompleted）');
    expect(
      inList('actionList', '开启档完成条目'),
      findsNothing,
      reason: '完成前条目在活跃列表（本测试前的批量测试留有已结清条目，组可能已在）',
    );

    await newItem(tester, '开启档完成条目');
    final id = await idOf('开启档完成条目', Kind.action);
    final row = find.byKey(Key('task-row-$id'));
    final dot = find.descendant(
      of: row,
      matching: find.byKey(const Key('completeDot')),
    );

    final before = int.parse(navCount());
    await ensureRowVisible(tester, id);
    await tapAndWait(tester, dot);
    // 跳过撤销窗口：完成立即到提交点写库（自动归档 → archived）。
    final status = await pollStatus(id, 'archived');
    expect(status, 'archived', reason: 'AC-ACT-7 开启档完成即写库，不经 3 秒窗口');
    await settle(tester);
    expect(int.parse(navCount()), before - 1, reason: '行动计数随之减少');

    // 条目归入列表底部「已完成」组，行样式同 UI-ACT-6（完成圈可访问名「撤销完成」）。
    expect(find.byKey(const Key('group-completed')), findsOneWidget);
    expect(inList('actionList', '开启档完成条目'), findsOneWidget);
    expect(
      find
          .descendant(
            of: find.byKey(const Key('actionList')),
            matching: find.bySemanticsLabel('撤销完成'),
          )
          .evaluate()
          .length,
      greaterThanOrEqualTo(1),
      reason: '开启档完成态常驻、撤销不限时，语义「撤销完成」',
    );
    await shot(tester, 'actions-16-show-completed-group');

    // 再撤销（补偿）：条目回未完成、从「已完成」组消失，归档里同步消失。
    await ensureRowVisible(tester, id);
    await tapAndWait(
      tester,
      find.descendant(
        of: row,
        matching: find.byKey(const Key('completeDot')),
      ),
    );
    final undone = await pollStatus(id, 'active');
    expect(undone, 'active', reason: 'AC-ACT-7 再撤销回未完成（补偿迁移）');
    await settle(tester);
    // 行回到普通行渲染：完成圈语义回「完成」（组内完成态行是「撤销完成」），
    // 库侧 status 已断言 active，列表「已完成」组内不再有它。
    // 撤销后行从底部「已完成」组跳回「以后」组，列表视口停在底部：
    // 行不在懒加载构建区里，按步向上滚直到行回到树里。
    final listScrollable = find
        .descendant(
          of: find.byKey(const Key('actionList')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(row, -250, scrollable: listScrollable);
    await ensureRowVisible(tester, id);
    await waitFor(
      tester,
      find.descendant(of: row, matching: find.bySemanticsLabel('完成')),
      reason: '撤销后行回未完成渲染（完成圈语义「完成」）',
    );
    await waitUntilGone(
      tester,
      find.descendant(of: row, matching: find.bySemanticsLabel('撤销完成')),
      reason: '「已完成」组内不再有该条',
    );

    await tapAndWait(tester, find.byKey(const Key('nav-archive')));
    await settle(tester);
    expect(
      inList('archiveCard', '开启档完成条目'),
      findsNothing,
      reason: '归档里该条同步消失（archived → active）',
    );
    // 还原：回行动页确认开关没受影响，再关掉（开关值跨测试存续）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(
      tester
          .widget<ShadSwitch>(
            find.byKey(const Key('switch-showCompleted')),
          )
          .value,
      isTrue,
      reason: '开关状态不受完成与撤销影响',
    );
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    final db1 = await openDb();
    final flagAfter = await db1.metaGet('showCompleted');
    await db1.close();
    expect(flagAfter, '0', reason: '测试收尾关闭开关');
  });

  testWidgets('AC-ACT-10 + UX-ACT-9 + UI-ACT-5：显示已完成开启时进入多选不选中「已完成」组的行，该行不变方框不可勾选，批量标记完成不改其状态', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 开「显示已完成」（上一条测试已关掉），造一条并完成它：开启档跳过撤销窗口
    // 立即写库，条目归入底部「已完成」组（AC-ACT-7 已单独取证）。
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), '多选已完成组条目');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    final doneId = await idOf('多选已完成组条目', Kind.action);
    final doneRow = find.byKey(Key('task-row-$doneId'));
    await ensureRowVisible(tester, doneId);
    await tapAndWait(
      tester,
      find.descendant(of: doneRow, matching: find.byKey(const Key('completeDot'))),
    );
    expect(
      await pollStatus(doneId, 'archived'),
      'archived',
      reason: '开启档完成即写库归档',
    );
    // 库侧已确认写库，组流发射可能滞后于固定 300ms，用有界等待。
    await waitFor(
      tester,
      find.byKey(const Key('group-completed')),
      reason: '条目归入底部「已完成」组',
    );

    // 「已完成」组在列表底部，滚到底让目标行进视口再进多选。
    final listScrollable = find
        .descendant(
          of: find.byKey(const Key('actionList')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(doneRow, -250, scrollable: listScrollable);
    await ensureRowVisible(tester, doneId);

    // 进入多选：进入即全选未完成条目，「已完成」组的行不在选中集内。
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    String count() =>
        tester.widget<Text>(find.byKey(const Key('selection-count'))).data!;
    final activeCount = (await activeActionIds()).length;
    expect(
      count(),
      '已选择 $activeCount 项',
      reason: 'UX-ACT-9 进入即全选未完成条目，「已选择 N 项」只数未完成',
    );

    // 该行行首仍是完成圈，不变方框（UI-ACT-5）：completeDot / completeDotCircle
    // 都在（多选方框不挂这两个 Key），圈是圆形 success 绿底。
    final colors = routeColors(tester, 'actions');
    final dot = find.descendant(of: doneRow, matching: find.byKey(const Key('completeDot')));
    expect(dot, findsOneWidget, reason: '已完成行行首不是多选方框');
    final circle = tester.widget<Container>(
      find.descendant(of: doneRow, matching: find.byKey(const Key('completeDotCircle'))),
    );
    final decor = circle.decoration! as BoxDecoration;
    expect(decor.shape, BoxShape.circle, reason: 'UI-ACT-5 已完成的行在多选时不变方框');
    expect(decor.color, colors.custom['success'], reason: '行首仍是完成态完成圈（success 绿）');

    // 点该行、再点行首：选中计数都不变（不可勾选）。
    await tapAndWait(tester, doneRow);
    await settle(tester);
    expect(count(), '已选择 $activeCount 项', reason: '点「已完成」组的行不切换选中');
    await tapAndWait(tester, dot);
    await settle(tester);
    expect(count(), '已选择 $activeCount 项', reason: '点行首不切换选中');

    // 全选也不选中「已完成」组的行（AC-ACT-10）。
    await tapAndWait(tester, find.byKey(const Key('selection-all')));
    await settle(tester);
    expect(count(), '已选择 $activeCount 项', reason: 'AC-ACT-10 全选不选中「已完成」组的行');

    // 批量标记完成不作用于它：status 与 updatedAt 批量前后相同。
    final db0 = await openDb();
    final before = await db0.taskItemById(doneId);
    await db0.close();
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget, reason: 'AC-ACT-9 批量完成保持多选');
    final db2 = await openDb();
    final after = await db2.taskItemById(doneId);
    await db2.close();
    expect(after!.status.name, before!.status.name, reason: 'AC-ACT-10 标记完成后该行状态不变');
    expect(after.updatedAt, before.updatedAt, reason: '该行未被批量操作写入');
    await ensureRowVisible(tester, doneId);
    expect(
      inList('actionList', '多选已完成组条目'),
      findsOneWidget,
      reason: '行仍在「已完成」组',
    );

    expect(find.byKey(const Key('detail-panel')), findsNothing, reason: '多选里点行 / 点行首不开详情');
    // 本测试先开过「新建行动」弹窗：弹窗输入框销毁后焦点回落到路由 ModalScope
    //（实测 primaryFocus 探针，2026-12-08），按键到不了壳层 CallbackShortcuts，
    // Esc 不会退出多选。先把焦点放回壳层 Focus 节点（UI-SHELL-8 的显式取证路径）。
    await refocusShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
    await shot(tester, 'actions-19-multi-select-excludes-completed');
  });
}
