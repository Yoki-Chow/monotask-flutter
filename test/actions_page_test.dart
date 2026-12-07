import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/shared/page_header.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import 'ui_test_support.dart';

/// 行动页取证（design/pages/01-行动 13 个状态页 + actions.md 完成判据）：
/// 等待中 tab（判据 1）、日程视图（判据 2）、标签筛选（判据 6）、清单视图（判据 7）、
/// 分组与今日清空横幅、多选与批量面板、新建行动、响应式头部精简、筛选行收起。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> pumpApp(WidgetTester tester, {double width = 1440}) =>
      pumpAppUi(tester, db: db, themeMode: themeMode, width: width);

  Future<void> closeDb(WidgetTester tester) => closeTestDb(tester, db);

  /// 浮层（ShadPopover / ShadDialog）开启动画 150ms，里面的 StreamBuilder 再等一帧 drift 发射。
  Future<void> settleOverlay(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
  }

  Future<void> openTagMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('tab-tagFilter')));
    await settleOverlay(tester);
  }

  Future<void> ctrlA(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
  }

  testWidgets('判据 1：行动列表底部带等待条目（无分组标题），切等待中经侧栏内置项只显示 kind = waiting', (
    tester,
  ) async {
    await db.createItem(kind: Kind.action, title: '一件行动');
    final ts = db;
    await ts.createItem(kind: Kind.waiting, title: '等甲回话');
    await db.createItem(kind: Kind.action, title: '另一件行动');

    await pumpApp(tester);
    await go(tester, '行动');
    final list = find.byKey(const Key('actionList'));
    expect(list, findsOneWidget);
    expect(find.text('等甲回话'), findsOneWidget, reason: '等待条目列在行动列表底部');
    expect(
      find.descendant(of: list, matching: find.text('等待中')),
      findsNothing,
      reason: '不显示分组标题（UI-ACT-4）',
    );
    expect(
      find.descendant(of: find.byKey(const Key('route-actions')), matching: find.text('等待中')),
      findsNothing,
      reason: '页内没有「行动」「等待中」tab（UX-ACT-13）',
    );

    await tester.tap(find.byKey(const Key('saved-view-waiting')));
    await settle(tester);
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    expect(find.byKey(const Key('actionList')), findsNothing);
    expect(find.text('等甲回话'), findsOneWidget);
    expect(find.text('一件行动'), findsNothing, reason: '等待范围只显示 kind = waiting');
    expect(find.text('另一件行动'), findsNothing);
    expect(
      find.descendant(of: find.byKey(const Key('waitingList')), matching: find.text('等待中')),
      findsNothing,
      reason: '等待视图没有分组标题',
    );

    await tester.tap(find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('actionList')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据 2：日程月网格当天格有标记，当天列表含该条；无日程条目不进网格', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await db.createItem(
      kind: Kind.action,
      title: '今天九点的事',
      scheduledAt: at9am(today),
    );
    await db.createItem(kind: Kind.action, title: '没日程的事');

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.byKey(const Key('view-schedule')));
    await settle(tester);

    expect(find.byKey(const Key('calendar')), findsOneWidget);
    final markers = find.descendant(
      of: find.byKey(const Key('calendar')),
      matching: find.byKey(const Key('day-marker')),
    );
    expect(markers, findsOneWidget, reason: '只有一条带日程的行动，网格只有一个标记');
    expect(find.byKey(const Key('calendar-day-list')), findsOneWidget);
    expect(find.text('今天九点的事'), findsOneWidget, reason: '默认选中今天，当天列表含该条');
    expect(find.text('没日程的事'), findsNothing, reason: '日程是 scheduledAt 的投影');
    await closeDb(tester);
  });

  testWidgets('列表顺序：今天 / 明天 / 以后 / 等待中，逾期归今天，无分组标题；行尾 chip 标签 / 项目 / 循环 / 时间', (
    tester,
  ) async {
    final tagSvc = TagService(db);
    final work = await tagSvc.createTag(name: '工作');
    final project = await db.createItem(kind: Kind.project, title: '装修书房');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final overdue = await db.createItem(
      kind: Kind.action,
      title: '逾期的事',
      scheduledAt: at9am(today.subtract(const Duration(days: 2))),
    );
    final todayItem = await db.createItem(
      kind: Kind.action,
      title: '今天的事',
      note: '带说明',
      scheduledAt: at9am(today),
      parentID: project.id,
      recurrenceDays: 180,
    );
    await tagSvc.attachTags(todayItem.id, [work.id]);
    await db.createItem(
      kind: Kind.action,
      title: '明天的事',
      scheduledAt: at9am(today.add(const Duration(days: 1))),
    );
    await db.createItem(kind: Kind.action, title: '没日期的事');
    await db.createItem(kind: Kind.waiting, title: '等待的事');

    await pumpApp(tester);
    await go(tester, '行动');
    final list = find.byKey(const Key('actionList'));
    expect(list, findsOneWidget);
    for (final title in ['以后', '等待中']) {
      expect(
        find.descendant(of: list, matching: find.text(title)),
        findsNothing,
        reason: '不显示分组标题（UI-ACT-4）',
      );
    }
    for (final prefix in ['今天 · ', '明天 · ']) {
      expect(
        find.descendant(of: list, matching: find.textContaining(prefix)),
        findsNothing,
        reason: '不显示分组标题（UI-ACT-4）',
      );
    }
    // 顺序：今天（含逾期）→ 明天 → 以后（无日程排最后）→ 等待中
    double dyOf(String id) => tester.getTopLeft(find.byKey(Key('task-row-$id'))).dy;
    final tomorrowItem = (await db.searchItems('明天的事')).single;
    final laterItem = (await db.searchItems('没日期的事')).single;
    final waitingItem = (await db.searchItems('等待的事')).single;
    final tomorrowY = dyOf(tomorrowItem.id);
    final todayY = dyOf(todayItem.id);
    // 逾期归今天段（scheduledAt 升序，逾期行在「今天的事」上方）。
    expect(dyOf(overdue.id), lessThan(tomorrowY), reason: '逾期条目归今天段');
    expect(todayY, lessThan(tomorrowY), reason: '今天段在明天段之前');
    expect(tomorrowY, lessThan(dyOf(laterItem.id)), reason: '明天段在以后段之前');
    expect(dyOf(laterItem.id), lessThan(dyOf(waitingItem.id)), reason: '以后段在等待段之前');

    final todayRow = find.byKey(Key('task-row-${todayItem.id}'));
    expect(
      find.descendant(of: todayRow, matching: find.text('#工作')),
      findsOneWidget,
      reason: '标签 chip',
    );
    expect(
      find.descendant(of: todayRow, matching: find.text('装修书房')),
      findsOneWidget,
      reason: '所属项目 chip',
    );
    expect(
      find.descendant(of: todayRow, matching: find.text('180 天')),
      findsOneWidget,
      reason: '循环 chip',
    );
    expect(
      find.descendant(of: todayRow, matching: find.text('09:00')),
      findsOneWidget,
      reason: '今天的时间 chip 只写 HH:mm',
    );
    expect(
      find.descendant(of: todayRow, matching: find.text('带说明')),
      findsOneWidget,
      reason: '说明行',
    );
    await closeDb(tester);
  });

  testWidgets('今日清空：今天的行动完成后收为横幅 + 灰字完成行；全部完成后显示庆祝文案', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final a = await db.createItem(
      kind: Kind.action,
      title: '今天甲',
      scheduledAt: at9am(today),
    );
    final b = await db.createItem(
      kind: Kind.action,
      title: '今天乙',
      scheduledAt: at9am(today),
    );
    final c = await db.createItem(
      kind: Kind.action,
      title: '明天的事',
      scheduledAt: at9am(today.add(const Duration(days: 1))),
    );

    // 完成行行首也带 completeDot key（实底勾、无 onTap），一律按行定位。
    Finder dotOf(String id) => find.descendant(
      of: find.byKey(Key('task-row-$id')),
      matching: find.byKey(const Key('completeDot')),
    );

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(dotOf(a.id));
    await settle(tester);
    expect(
      find.byKey(const Key('banner-today')),
      findsNothing,
      reason: '今天还有未完成，不出横幅',
    );
    expect(find.text('今天甲'), findsOneWidget, reason: '完成先进乐观完成态，行留在今天组（撤销窗口 3 秒）');
    expect(
      find.descendant(
        of: find.byKey(Key('task-row-${a.id}')),
        matching: find.byIcon(LucideIcons.check),
      ),
      findsOneWidget,
      reason: '乐观完成态行首是实底勾',
    );

    await tester.tap(dotOf(b.id));
    await settle(tester);
    expect(find.byKey(const Key('banner-today')), findsOneWidget,
        reason: 'UI-ACT-13 横幅判定乐观，最后一个今天条目进完成态即成立');
    expect(find.text('今天全部完成 · 明天还有 1 条行动'), findsOneWidget);
    expect(find.text('今天甲'), findsOneWidget, reason: '乐观完成行以完成样式留在「今天」组');
    expect(find.text('今天乙'), findsOneWidget);

    // 提交点在撤销窗口结束：a、b 落库归档，今天组剩已结完成行。
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.byKey(const Key('banner-today')), findsOneWidget);
    expect(find.text('今天全部完成 · 明天还有 1 条行动'), findsOneWidget);
    expect(find.text('今天甲'), findsOneWidget, reason: '今日已结条目以灰字完成行留在「今天」组');
    expect(find.text('今天乙'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Key('task-row-${a.id}')),
        matching: find.byIcon(LucideIcons.check),
      ),
      findsOneWidget,
      reason: '完成行行首是实底勾，不再是可点的空圈',
    );
    expect(
      tester
          .widget<GestureDetector>(
            find.descendant(
              of: find.byKey(Key('task-row-${a.id}')),
              matching: find.byKey(const Key('completeDot')),
            ),
          )
          .onTap,
      isNull,
      reason: '提交后完成行不再响应点击（窗口内点它是撤销完成）',
    );
    expect((await db.taskItemById(a.id))!.status, Status.archived,
        reason: 'AC-ACT-6 窗口结束提交，自动归档');
    expect((await db.taskItemById(b.id))!.status, Status.archived);

    await tester.tap(dotOf(c.id));
    await settle(tester);
    expect(find.text('全部完成，干得漂亮'), findsOneWidget,
        reason: '乐观判定：最后一条进完成态即显示庆祝文案，不等提交点');
    expect(
      find.byKey(const Key('state-empty')),
      findsNothing,
      reason: '有今日完成行时不显示空态',
    );
    await closeDb(tester);
  });

  testWidgets('空态与筛选无结果：无行动显示空态，筛选无命中显示「#标签 下暂无行动」', (tester) async {
    final tagSvc = TagService(db);
    final out = await tagSvc.createTag(name: '外出');
    await db.createItem(kind: Kind.action, title: '在家的事');

    await pumpApp(tester);
    await go(tester, '行动');
    expect(find.byKey(const Key('state-empty')), findsNothing);
    await openTagMenu(tester);
    await tester.tap(find.byKey(Key('tagFilter-${out.id}')));
    await settle(tester);
    expect(find.byKey(const Key('state-filter-empty')), findsOneWidget);
    expect(find.text('「#外出」下暂无行动'), findsOneWidget);
    expect(find.text('在家的事'), findsNothing);

    await tester.tap(find.byKey(const Key('tab-tagFilter-all')));
    await settle(tester);
    expect(find.text('在家的事'), findsOneWidget);

    // 清空行动 → 空态（等待中条目不算）
    await TransitionService(db).trash((await db.searchItems('在家的事')).single.id);
    await settle(tester);
    expect(find.byKey(const Key('state-empty')), findsOneWidget);
    expect(find.text('还没有任何行动'), findsOneWidget);
    expect(find.byKey(const Key('emptyNewAction')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据 7：保存筛选为清单视图，切换别的筛选后一键切回', (tester) async {
    final tagSvc = TagService(db);
    final morning = await tagSvc.createTag(name: '晨间');
    final evening = await tagSvc.createTag(name: '夜间');
    final m = await db.createItem(kind: Kind.action, title: '晨跑');
    await tagSvc.attachTags(m.id, [morning.id]);
    final e = await db.createItem(kind: Kind.action, title: '夜读');
    await tagSvc.attachTags(e.id, [evening.id]);

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.byKey(Key('sidebar-tag-${morning.id}')));
    await settle(tester);
    expect(find.text('晨跑'), findsOneWidget);

    await tester.tap(find.byKey(const Key('outline-action-saveView')));
    await settleOverlay(tester);
    await tester.enterText(find.byKey(const Key('saveView-input')), '晨间清单');
    await tester.tap(find.byKey(const Key('saveView-confirm')));
    await settleOverlay(tester);
    // 弹窗关闭动画期间输入框文字仍在树上，限定到侧栏找入口。
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('晨间清单'),
      ),
      findsOneWidget,
      reason: '侧栏出现清单视图入口',
    );
    final view = (await db.metaGet('savedViews'))!;
    expect(view, contains('晨间清单'));
    expect(view, contains(morning.id));

    // 切到别的筛选
    await tester.tap(find.byKey(Key('sidebar-tag-${evening.id}')));
    await settle(tester);
    expect(find.text('夜读'), findsOneWidget);
    expect(find.text('晨跑'), findsNothing);

    // 一键切回
    final viewID = (jsonDecode(view) as List).single['id'] as String;
    await tester.tap(find.byKey(Key('saved-view-$viewID')));
    await settle(tester);
    expect(find.text('晨跑'), findsOneWidget, reason: '清单视图恢复原筛选条件');
    expect(find.text('夜读'), findsNothing);
    await closeDb(tester);
  });

  testWidgets('多选：按钮进入，行首方框勾选，批量标记完成；Ctrl+A 进入并全选，Esc 退出', (tester) async {
    final a = await db.createItem(kind: Kind.action, title: '批量甲');
    final b = await db.createItem(kind: Kind.action, title: '批量乙');
    final c = await db.createItem(kind: Kind.action, title: '批量丙');

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    expect(find.byKey(const Key('batch-panel')), findsOneWidget);
    expect(find.text('已选择 3 项'), findsOneWidget, reason: 'UX-ACT-9 进入即全选当前列表');
    expect(
      tester.getRect(find.byKey(const Key('selection-bar'))).top,
      greaterThanOrEqualTo(tester.getRect(find.byKey(const Key('page-header'))).bottom),
      reason: 'UI-ACT-2 选择条在页头下方',
    );
    expect(
      find.byKey(const Key('outline-action-multi')),
      findsNothing,
      reason: '筛选行被多选条替换',
    );

    // 整行点击切换勾选（点已选行取消勾选）；点行不再打开详情
    await tester.tap(find.byKey(Key('task-row-${c.id}')));
    await settle(tester);
    expect(find.text('已选择 2 项'), findsOneWidget);
    expect(find.byKey(const Key('detail-panel')), findsNothing);

    // 批量标记完成：每行进乐观完成态保持 3 秒，多选保持并出现整批撤销条
    //（AC-ACT-9 / UI-ACT-7），未到提交点不写库。
    // 可视差异断言不放这里：两行无日程，多选里行样式无独立乐观态可辨；
    // 乐观完成态的样式取证在「今日清空」与 drive 面（有日程行标题 textFaint）。
    await tester.tap(find.byKey(const Key('batch-complete')));
    await settle(tester);
    expect(
      find.byKey(const Key('selection-bar')),
      findsOneWidget,
      reason: 'AC-ACT-9 批量完成后多选状态保持',
    );
    expect(find.text('上一次：已完成 2 项 · 撤销'), findsOneWidget,
        reason: 'UI-ACT-7 整批撤销条出现在面板底部');
    expect(
      (await db.taskItemById(a.id))!.status,
      Status.active,
      reason: '撤销窗口内不写库',
    );
    expect((await db.taskItemById(b.id))!.status, Status.active);

    // 3 秒内整批撤销：两行回未完成，无写入，入口消失。
    await tester.tap(find.byKey(const Key('batch-undo')));
    await settle(tester);
    expect(find.text('上一次：已完成 2 项 · 撤销'), findsNothing);
    expect((await db.taskItemById(a.id))!.status, Status.active,
        reason: 'AC-ACT-9 整批撤销后两行全部回未完成，归档无新增');
    expect((await db.taskItemById(b.id))!.status, Status.active);

    // 不撤销再走一遍：窗口结束到提交点，落库归档；多选与撤销条保持，
    // 提交后的整批撤销走补偿迁移（archived → active）。
    await tester.tap(find.byKey(const Key('batch-complete')));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect((await db.taskItemById(a.id))!.status, Status.archived,
        reason: '窗口结束提交（自动归档）');
    expect((await db.taskItemById(b.id))!.status, Status.archived);
    expect(find.text('批量甲'), findsNothing, reason: '无日程条目提交后离场');
    expect(
      find.byKey(const Key('selection-bar')),
      findsOneWidget,
      reason: '多选状态保持',
    );
    expect(find.text('上一次：已完成 2 项 · 撤销'), findsOneWidget);
    await tester.tap(find.byKey(const Key('batch-undo')));
    await settle(tester);
    await settle(tester);
    expect((await db.taskItemById(a.id))!.status, Status.active,
        reason: '提交后的整批撤销按反向迁移回未完成');
    expect((await db.taskItemById(b.id))!.status, Status.active);
    await settle(tester);
    expect(find.text('批量甲'), findsOneWidget, reason: '补偿后回到列表');
    expect(find.text('上一次：已完成 2 项 · 撤销'), findsNothing);

    // Ctrl+A 进入多选并全选，Esc 退出；退出多选后上一次批量操作不可再撤销。
    await ctrlA(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    expect(find.text('已选择 3 项'), findsOneWidget, reason: '进入多选即全选当前列表');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
    expect(
      find.byKey(const Key('route-actions')),
      findsOneWidget,
      reason: 'Esc 被多选接管，不退路由',
    );
    await ctrlA(tester);
    expect(find.text('上一次：已完成 2 项 · 撤销'), findsNothing,
        reason: 'UX-ACT-11 退出多选后不可撤销，重进多选撤销条不再出现');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await closeDb(tester);
  });
  testWidgets('批量：移动到项目 / 批量改日程 / 批量加标签 / 删除所选', (tester) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final project = await db.createItem(kind: Kind.project, title: '整理屋');
    final a = await db.createItem(kind: Kind.action, title: '批甲');
    final b = await db.createItem(kind: Kind.action, title: '批乙');

    Future<void> selectBoth() async {
      await ctrlA(tester);
      await settle(tester);
    }

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    // UX-ACT-9：按钮进入即全选当前列表（批甲、批乙两条），直接做批量操作。
    expect(find.text('已选择 2 项'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batch-move')));
    await settleOverlay(tester);
    await tester.tap(find.byKey(Key('batchMove-option-${project.id}')));
    await settle(tester);
    expect((await db.taskItemById(a.id))!.parentID, project.id);
    expect((await db.taskItemById(b.id))!.parentID, project.id);
    expect(find.byKey(const Key('batch-panel')), findsNothing);

    await selectBoth();
    await tester.tap(find.byKey(const Key('batch-schedule')));
    await settleOverlay(tester);
    await tester.tap(find.byKey(const Key('batchSchedule-option-tomorrow')));
    await settle(tester);
    expect((await db.taskItemById(a.id))!.scheduledAt, isNotNull);
    expect(
      find.byKey(Key('task-row-${a.id}')),
      findsOneWidget,
      reason: '改到明天后仍按顺序渲染在列表里（今天 → 明天 → 以后，无分组标题）',
    );

    await selectBoth();
    await tester.tap(find.byKey(const Key('batch-tags')));
    await settleOverlay(tester);
    await tester.tap(find.byKey(Key('tagOption-${home.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    expect((await db.tagsForItem(b.id)).map((t) => t.id), contains(home.id));

    await selectBoth();
    await tester.tap(find.byKey(const Key('batch-delete')));
    await settleOverlay(tester);
    // UX-ACT-10：删除所选先出确认对话框，取消不写库、多选保持。
    expect(find.byKey(const Key('batchDeleteConfirm-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('batchDeleteConfirm-cancel')));
    await settle(tester);
    expect((await db.taskItemById(a.id))!.status, Status.active);
    expect((await db.taskItemById(b.id))!.status, Status.active);
    expect(find.byKey(const Key('batch-panel')), findsOneWidget);

    await tester.tap(find.byKey(const Key('batch-delete')));
    await settleOverlay(tester);
    await tester.tap(find.byKey(const Key('batchDeleteConfirm-confirm')));
    await settle(tester);
    expect((await db.taskItemById(a.id))!.status, Status.trashed);
    expect((await db.taskItemById(b.id))!.status, Status.trashed);
    await closeDb(tester);
  });

  testWidgets('新建行动：顶栏按钮弹输入框，落库后进「以后」组', (tester) async {
    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.byKey(const Key('newAction')));
    await settleOverlay(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), '给花浇水');
    await tester.tap(find.byKey(const Key('newAction-confirm')));
    await settleOverlay(tester);
    final item = (await db.searchItems('给花浇水')).single;
    expect(item.kind, Kind.action);
    expect(item.status, Status.active);
    expect(
      find.descendant(
        of: find.byKey(const Key('actionList')),
        matching: find.text('给花浇水'),
      ),
      findsOneWidget,
      reason: '新建的无日程行动落在列表里（「以后」组）',
    );
    await closeDb(tester);
  });

  testWidgets('点行打开详情面板（行动-已选中）', (tester) async {
    await db.createItem(kind: Kind.action, title: '看详情');
    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.text('看详情'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('看详情'),
      ),
      findsOneWidget,
    );
    await closeDb(tester);
  });

  testWidgets('筛选行收起键：隐藏筛选行，收起键移到页头尾部（「新建行动」左侧）可再展开', (tester) async {
    await pumpApp(tester);
    await go(tester, '行动');
    expect(find.byKey(const Key('outline-action-multi')), findsOneWidget);
    await tester.tap(find.byKey(const Key('icon-button-collapse')));
    await settle(tester);
    expect(find.byKey(const Key('outline-action-multi')), findsNothing);
    final expand = find.byKey(const Key('icon-button-expand'));
    expect(expand, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('page-header')),
        matching: expand,
      ),
      findsOneWidget,
      reason: 'UI-ACT-3 展开键移到页头尾部',
    );
    expect(
      tester.getRect(expand).right,
      lessThanOrEqualTo(tester.getRect(find.byKey(const Key('newAction'))).left),
      reason: '展开键在「新建行动」左侧',
    );
    await tester.tap(expand);
    await settle(tester);
    expect(find.byKey(const Key('outline-action-multi')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('响应式（14-响应式）：≤1200 隐藏搜索框与筛选行、按钮缩为「新建」；≤900 再隐藏分段', (
    tester,
  ) async {
    await pumpApp(tester, width: 1024);
    await go(tester, '行动');
    expect(find.byType(SearchBox), findsNothing, reason: '1024 宽不显示搜索框');
    expect(
      find.byKey(const Key('view-schedule')),
      findsOneWidget,
      reason: '1024 保留分段',
    );
    expect(find.text('新建'), findsOneWidget);
    expect(
      find.byKey(const Key('outline-action-multi')),
      findsNothing,
      reason: '1024 隐藏筛选行',
    );
    expect(
      find.byKey(const Key('tab-actions')),
      findsNothing,
      reason: '页内没有「行动」「等待中」tab（UI-ACT-4，任意宽度）',
    );

    await pumpApp(tester, width: 800);
    await go(tester, '行动');
    expect(
      find.byKey(const Key('view-schedule')),
      findsNothing,
      reason: '800 隐藏分段',
    );
    expect(find.text('新建'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('B2：40 字长标签名在下拉里单行省略，无溢出异常', (tester) async {
    final tagSvc = TagService(db);
    final long = await tagSvc.createTag(
      name: '这是一个很长很长的标签名称用来测试侧栏省略号是否正常工作',
    );
    await db.createItem(kind: Kind.action, title: '挂长标签的行动');
    await tagSvc.attachTags((await db.searchItems('挂长标签的行动')).single.id, [
      long.id,
    ]);

    await pumpApp(tester);
    await go(tester, '行动');
    await openTagMenu(tester);
    expect(
      tester.takeException(),
      isNull,
      reason: 'B2 长标签名不溢出下拉卡片',
    );
    expect(find.byKey(Key('tagFilter-${long.id}')), findsOneWidget);
    await closeDb(tester);
  });
}
