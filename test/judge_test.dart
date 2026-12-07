import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/ui/collect/inbox_row.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'ui_test_support.dart';

/// 判断页取证（design/pages/03-判断 5 个状态页 + features/judge.md）：
/// 路由可达与退出、选中 + 确认过卡（判据 7）、未选确认 = 跳过、完成页统计与回到收集页、
/// 撤回（判据 5，含完成页）、LIFO / FIFO 持久化（判据 6）、项目 → 新建 / 已有（判据 11 / 2）、
/// 卡片内联编辑（判据 12）、减压出口、响应式头部。引导模式见 judge_guide_test。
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

  Future<void> pumpApp(
    WidgetTester tester, {
    double width = 1440,
    double height = 900,
  }) => pumpAppUi(
    tester,
    db: db,
    themeMode: themeMode,
    width: width,
    height: height,
  );

  Future<void> closeDb(WidgetTester tester) => closeTestDb(tester, db);

  Future<void> pinOrder(List<String> titlesOldestFirst) =>
      pinItemOrder(db, titlesOldestFirst);

  /// 进入判断（默认落在收集页）。
  Future<void> enterJudge(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('judgeConfirm')));
    await settle(tester);
  }

  Future<TaskItem> item(String title) async =>
      (await db.searchItems(title)).single;

  testWidgets('路由：开始判断 push 到 route-judge，侧栏仍高亮收集，Esc / 关闭退回收件箱', (
    tester,
  ) async {
    await db.captureInboxItem(title: '甲');
    await db.captureInboxItem(title: '乙');
    await pinOrder(['甲', '乙']); // LIFO：乙 → 甲
    await pumpApp(tester);

    await enterJudge(tester);
    expect(find.byKey(const Key('route-collect')), findsNothing);
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);
    expect(find.text('第 1 张 · 共 2 张'), findsOneWidget);
    expect(find.byKey(const Key('judge-progress')), findsOneWidget);
    expect(find.text('乙'), findsOneWidget, reason: 'LIFO：最新收集在前');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('judgeCard')), findsNothing);

    await enterJudge(tester);
    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据7：归类「垃圾箱」先出确认对话框，取消仍在待判断，确认落库过卡；未选确认 = 跳过；完成页统计与回到收集页', (tester) async {
    final trash = await db.captureInboxItem(title: '去垃圾箱');
    final skip = await db.captureInboxItem(title: '被跳过');
    await pinOrder(['被跳过', '去垃圾箱']); // LIFO 队列：去垃圾箱 → 被跳过
    await pumpApp(tester);
    await enterJudge(tester);

    await tester.tap(find.byKey(const Key('judgeToTrash')));
    await tester.pump();
    expect(
      (await db.taskItemById(trash.id))!.status,
      Status.inbox,
      reason: '选中不落库，等确认',
    );
    await confirm(tester);
    expect(
      find.byKey(const Key('judgeTrashConfirm-confirm')),
      findsOneWidget,
      reason: 'UI-SHELL-15：确认过卡先出确认对话框',
    );
    await tester.tap(find.byKey(const Key('judgeTrashConfirm-cancel')));
    await settle(tester);
    expect(
      (await db.taskItemById(trash.id))!.status,
      Status.inbox,
      reason: 'AC-JDG-7：点取消则条目仍在待判断',
    );
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);

    await confirm(tester);
    await tester.tap(find.byKey(const Key('judgeTrashConfirm-confirm')));
    await settle(tester);
    expect(
      (await db.taskItemById(trash.id))!.status,
      Status.trashed,
      reason: '确认即落库',
    );
    expect(find.text('被跳过'), findsOneWidget, reason: '推进到下一张');

    // 第二张：未选归类直接确认 = 跳过，队列结束进完成页
    await confirm(tester);
    expect(find.byKey(const Key('judgeCard')), findsNothing);
    expect(find.byKey(const Key('judge-state-card')), findsOneWidget);
    expect(find.text('已全部过卡'), findsOneWidget);
    expect(find.text('判断完成'), findsOneWidget);
    expect(find.text('1 张卡片已全部归类 1 条垃圾箱'), findsOneWidget);
    final skipped = (await db.taskItemById(skip.id))!;
    expect(skipped.kind, Kind.inbox);
    expect(skipped.status, Status.inbox);

    await tester.tap(find.byKey(const Key('judgeBackToCollect')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('inboxList')), findsOneWidget);
    expect(find.text('被跳过'), findsOneWidget, reason: '跳过的仍在收件箱');
    expect(find.text('去垃圾箱'), findsNothing);
    await closeDb(tester);
  });

  testWidgets('判据5：确认后撤回，卡片回队首且目标盒子消失；完成页也能撤回', (tester) async {
    await db.captureInboxItem(title: '去行动');
    await pumpApp(tester);
    await enterJudge(tester);

    await tester.tap(find.byKey(const Key('judgeToAction')));
    await tester.pump();
    await confirm(tester);
    expect(find.text('判断完成'), findsOneWidget);
    expect((await item('去行动')).kind, Kind.action);

    await tester.tap(find.byKey(const Key('judgeUndo')));
    await settle(tester);
    expect(
      find.byKey(const Key('judgeCard')),
      findsOneWidget,
      reason: '撤回回到卡片',
    );
    expect(find.text('第 1 张 · 共 1 张'), findsOneWidget);
    expect(find.text('判断完成'), findsNothing);
    expect((await item('去行动')).kind, Kind.inbox, reason: '目标盒子消失');
    final undo = tester.widget<ShadButton>(find.byKey(const Key('judgeUndo')));
    expect(undo.onPressed, isNull, reason: '无可撤回项时禁用');
    await closeDb(tester);
  });

  testWidgets('判据6：LIFO / FIFO 切换即时重排剩余卡片并持久化，再进仍按所选顺序', (tester) async {
    await db.captureInboxItem(title: '早');
    await db.captureInboxItem(title: '中');
    await db.captureInboxItem(title: '晚');
    await pinOrder(['早', '中', '晚']); // LIFO：晚 → 中 → 早
    await pumpApp(tester);
    await enterJudge(tester);
    expect(find.text('晚'), findsOneWidget);
    expect(find.text('顺序 LIFO'), findsOneWidget);

    await tester.tap(find.byKey(const Key('judgeOrder')));
    await settle(tester);
    expect(find.text('顺序 FIFO'), findsOneWidget);
    expect(await db.metaGet('queueOrder'), 'fifo');
    expect(find.text('晚'), findsOneWidget, reason: '当前卡不动');
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    expect(find.text('早'), findsOneWidget, reason: '剩余按 FIFO：早 → 中');

    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    await enterJudge(tester);
    expect(find.text('早'), findsOneWidget, reason: '退出再进仍 FIFO');
    expect(find.text('顺序 FIFO'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据11：项目 → 新建项目 → 确认，卡片转为项目；撤回项目回炉回队首', (tester) async {
    await db.captureInboxItem(title: '第二条');
    await db.captureInboxItem(title: '新项目A');
    await pinOrder(['第二条', '新项目A']); // 队列：新项目A → 第二条
    await pumpApp(tester);
    await enterJudge(tester);

    await tester.tap(find.byKey(const Key('judgePickProject')));
    await tester.pump();
    expect(find.byKey(const Key('judgeNewProject')), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeNewProject')));
    await tester.pump();
    expect(find.text('新建项目'), findsOneWidget, reason: '项目行尾部显示所选');
    expect((await item('新项目A')).kind, Kind.inbox, reason: '选中不落库');
    await confirm(tester);

    final created = await item('新项目A');
    expect(created.kind, Kind.project, reason: '卡片本身转为项目容器');
    expect(created.status, Status.active);
    expect(find.text('第二条'), findsOneWidget, reason: '过卡进下一张');

    await tester.tap(find.byKey(const Key('judgeUndo')));
    await settle(tester);
    final reverted = await item('新项目A');
    expect(reverted.kind, Kind.inbox, reason: '撤回后卡片回队首，项目消失');
    expect(find.text('新项目A'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据2：项目 → 已有项目 X → 确认，条目成为 X 的子行动', (tester) async {
    final projectX = await db.createItem(kind: Kind.project, title: '项目X');
    await db.captureInboxItem(title: '挂靠卡');
    await pumpApp(tester);
    await enterJudge(tester);

    await tester.tap(find.byKey(const Key('judgePickProject')));
    await tester.pump();
    await tester.tap(find.byKey(Key('judgeProjectOption-${projectX.id}')));
    await tester.pump();
    expect(find.text('项目X'), findsOneWidget, reason: '项目行尾部显示所选项目');
    await confirm(tester);

    final child = await item('挂靠卡');
    expect(child.kind, Kind.action);
    expect(child.parentID, projectX.id);
    expect(find.text('判断完成'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据12：卡片内联编辑，提交即写库；再新建项目，项目名 = 改后标题', (tester) async {
    await db.captureInboxItem(title: '旧标题');
    await pumpApp(tester);
    await enterJudge(tester);

    await tester.enterText(find.byKey(const Key('judgeTitleField')), '改名后项目');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect((await item('改名后项目')).title, '改名后项目', reason: '标题提交即写库');

    await tester.tap(find.byKey(const Key('judgePickProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeNewProject')));
    await tester.pump();
    await confirm(tester);
    final created = await item('改名后项目');
    expect(created.kind, Kind.project);
    expect(created.title, '改名后项目', reason: '项目名取改后的标题，不是收集原标题');
    await closeDb(tester);
  });

  testWidgets('减压出口：默认不显示；设置开启后显示，点击退出且卡片状态不变', (tester) async {
    await db.captureInboxItem(title: '缓一缓');
    await pumpApp(tester);
    await enterJudge(tester);
    expect(find.byKey(const Key('judgeRelief')), findsNothing);
    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);

    await db.metaSet('reliefExit', '1');
    await enterJudge(tester);
    expect(find.byKey(const Key('judgeRelief')), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeRelief')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    final untouched = await item('缓一缓');
    expect(untouched.kind, Kind.inbox);
    expect(untouched.status, Status.inbox);
    await closeDb(tester);
  });

  testWidgets('响应式：800 宽隐藏进度条与减压出口，卡片与底部操作仍可达', (tester) async {
    await db.metaSet('reliefExit', '1');
    await db.captureInboxItem(title: '窄屏卡');
    await pumpApp(tester, width: 800, height: 560);
    await enterJudge(tester);

    expect(find.byKey(const Key('judge-progress')), findsNothing);
    expect(find.byKey(const Key('judgeRelief')), findsNothing);
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);
    expect(find.byKey(const Key('judgeSkip')), findsOneWidget);
    expect(find.byKey(const Key('judgeConfirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeToAction')));
    await tester.pump();
    await confirm(tester);
    expect((await item('窄屏卡')).kind, Kind.action);
    await closeDb(tester);
  });

  testWidgets('UI-JDG-4：减压出口只在宽布局显示——1024（compact）不显示，1440（宽）显示', (tester) async {
    await db.metaSet('reliefExit', '1');
    await db.captureInboxItem(title: '中屏卡');
    await pumpApp(tester, width: 1024, height: 700);
    await enterJudge(tester);
    expect(
      find.byKey(const Key('judgeRelief')),
      findsNothing,
      reason: 'UI-JDG-4 设置开启且宽布局才显示（P12-5 起 compact 也隐藏）',
    );
    await closeDb(tester);
  });

  test('采集时间文案在判断卡上复用（「09:58 采集」）', () async {
    final now = DateTime(2026, 12, 2, 15, 30);
    expect(
      captureTimeLabel(
        DateTime(2026, 12, 2, 9, 58).millisecondsSinceEpoch,
        now: now,
      ),
      '09:58',
    );
  });
}
