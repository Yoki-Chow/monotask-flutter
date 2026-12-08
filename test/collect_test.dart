import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/ui/collect/inbox_row.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'ui_test_support.dart';

/// 收集页取证（design/pages/02-收集 5 个状态页 + features/collect.md 完成判据 1–5）：
/// 启动一律收起、收起不持久化（UX-COL-4 / UI-COL-2，2026-12-06 已确认，2026-12-07 落地）、
/// 标题必填、草稿跨收起 / 跨判断保留、连续收集、快速入口（按钮 + Ctrl+Alt+Space）、
/// 空态与判断入口禁用、页内搜索、采集时间文案。
/// 判据 6（系统分享接收）按 collect.md 标注「Windows 端待定」跳过。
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

  Future<void> pumpApp(WidgetTester tester) =>
      pumpAppUi(tester, db: db, themeMode: themeMode);

  Future<void> closeDb(WidgetTester tester) => closeTestDb(tester, db);

  Finder inInbox(String text) => find.descendant(
    of: find.byKey(const Key('inboxList')),
    matching: find.text(text),
  );

  String textOf(WidgetTester tester, String key) =>
      tester.widget<ShadInput>(find.byKey(Key(key))).controller!.text;

  /// 启动一律收起：输入前先展开。
  Future<void> expandPanel(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('expandCapture')));
    await settle(tester);
  }

  /// 输入后的「提交可用」要等一帧（onChanged → setState），先 pump 再点。
  Future<void> submit(WidgetTester tester) async {
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitCapture')));
    await settle(tester);
  }

  testWidgets('判据1+5：启动面板一律收起；展开后提交标题+描述，列表出现该条目，提交即收起且不持久化', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(find.byKey(const Key('titleField')), findsNothing);

    await expandPanel(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '买牛奶');
    await tester.enterText(find.byKey(const Key('noteField')), '下班顺路');
    await submit(tester);

    expect(
      find.byKey(const Key('submitCapture')),
      findsNothing,
      reason: '判据5：默认关，提交后面板收起',
    );
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(inInbox('买牛奶'), findsOneWidget);
    expect(inInbox('下班顺路'), findsOneWidget);
    expect(
      await db.metaGet('capturePanelCollapsed'),
      isNull,
      reason: '收起状态不持久化（UX-COL-4：展开只在本次会话内有效）',
    );
    await closeDb(tester);
  });

  testWidgets('判据2：只填描述不填标题时，提交不可用', (tester) async {
    await pumpApp(tester);
    await expandPanel(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '  ');
    await tester.enterText(find.byKey(const Key('noteField')), '只有描述');
    await tester.pump();

    final button = tester.widget<ShadButton>(
      find.byKey(const Key('submitCapture')),
    );
    expect(button.onPressed, isNull, reason: '标题必填未生效');
    await closeDb(tester);
  });

  testWidgets('判据3：收起再展开草稿仍在；换新 App 实例一律收起、不跨进程保留展开', (tester) async {
    await db.captureInboxItem(title: '占位条目'); // 收起键只在收件箱非空时出现（02-收集-收件箱空）
    await pumpApp(tester);
    await expandPanel(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '草稿标题');
    await tester.enterText(find.byKey(const Key('noteField')), '草稿描述');
    await tester.pump();
    await tester.tap(find.byKey(const Key('collapseCapture')));
    await settle(tester);

    expect(find.byKey(const Key('titleField')), findsNothing);
    expect(find.text('收集面板已收起 · 草稿已保留'), findsOneWidget);

    await tester.tap(find.byKey(const Key('expandCapture')));
    await settle(tester);
    expect(textOf(tester, 'titleField'), '草稿标题');
    expect(textOf(tester, 'noteField'), '草稿描述');

    // 换新 App 实例（同库）：一律收起、不持久化；展开状态不跨实例保留。
    // 草稿挂在壳层内存：pumpWidget 复用壳层 State，草稿还在（收起条仍提示草稿）；
    // 真跨进程不保留由 integration_test/windows/collect_flow_test.dart 取证。
    await tester.tap(find.byKey(const Key('collapseCapture')));
    await settle(tester);
    await pumpApp(tester);
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(find.byKey(const Key('titleField')), findsNothing);
    expect(find.text('收集面板已收起 · 草稿已保留'), findsOneWidget);
    expect(await db.metaGet('capturePanelCollapsed'), isNull);
    await closeDb(tester);
  });

  testWidgets('判据4：连续收集开时提交，面板不收起、字段清空、可继续录入', (tester) async {
    await db.metaSet('continuousCapture', '1');
    await pumpApp(tester);
    await expandPanel(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '第一条');
    await submit(tester);

    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: '连续收集开，面板不收起',
    );
    expect(find.byKey(const Key('toast-save')), findsNothing);
    expect(inInbox('第一条'), findsOneWidget);
    expect(textOf(tester, 'titleField'), '', reason: '标题已清空');

    await tester.enterText(find.byKey(const Key('titleField')), '第二条');
    await submit(tester);
    expect(inInbox('第一条'), findsOneWidget);
    expect(inInbox('第二条'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('连续收集开关在设置页：切换持久化，影响收集页提交行为', (tester) async {
    await pumpApp(tester);
    await go(tester, '设置');
    // 两栏布局：连续收集在「收集」分类页里。
    await tester.tap(find.byKey(const Key('settings-category-collect')));
    await settle(tester);
    final scrollable = find.descendant(
      of: find.byKey(const Key('settingsScroll')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-continuousCapture')),
      250,
      scrollable: scrollable,
    );
    expect(
      tester
          .widget<ShadSwitch>(
            find.byKey(const Key('settings-continuousCapture')),
          )
          .value,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('settings-continuousCapture')));
    await settle(tester);
    expect(await db.metaGet('continuousCapture'), '1');

    await go(tester, '收集');
    await expandPanel(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '连续模式');
    await submit(tester);
    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: '开关开后提交不收起',
    );
    await closeDb(tester);
  });

  testWidgets('快速入口：顶栏按钮与 Ctrl+Alt+Space 都展开面板并聚焦标题', (tester) async {
    await db.captureInboxItem(title: '占位条目'); // 收起键只在收件箱非空时出现
    await pumpApp(tester);
    // 启动一律收起（UX-COL-4），起点就是收起态。
    expect(find.byKey(const Key('titleField')), findsNothing);

    await tester.tap(find.byKey(const Key('quickEntry')));
    await settle(tester);
    expect(find.byKey(const Key('titleField')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
      reason: '快速入口直达标题输入框',
    );
    expect(await db.metaGet('capturePanelCollapsed'), isNull);

    await tester.tap(find.byKey(const Key('collapseCapture')));
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(
      find.byKey(const Key('titleField')),
      findsOneWidget,
      reason: 'Ctrl+Alt+Space 展开面板',
    );
    await closeDb(tester);
  });

  testWidgets('收件箱为空：开始判断禁用、空态、面板无收起键；进判断再回来草稿仍在', (tester) async {
    await pumpApp(tester);
    await expandPanel(tester);
    final judge = tester.widget<ShadButton>(find.byKey(const Key('openJudge')));
    expect(judge.onPressed, isNull, reason: '收件箱为空时判断入口禁用');
    expect(find.byKey(const Key('state-empty')), findsOneWidget);
    expect(find.text('收件箱已清空'), findsOneWidget);
    expect(
      find.byKey(const Key('collapseCapture')),
      findsNothing,
      reason: '02-收集-收件箱空 面板无「收起」',
    );

    await tester.enterText(find.byKey(const Key('titleField')), '未提交的草稿');
    await tester.pump();
    await db.captureInboxItem(title: '可判断的条目');
    await settle(tester);
    expect(find.text('开始判断 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget);
    expect(find.byKey(const Key('route-collect')), findsNothing);
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);

    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('judgeCard')), findsNothing);
    // 重挂载（等价新启动）一律收起；草稿挂在壳层，收起条提示草稿仍在。
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(find.text('收集面板已收起 · 草稿已保留'), findsOneWidget);
    await tester.tap(find.byKey(const Key('expandCapture')));
    await settle(tester);
    expect(textOf(tester, 'titleField'), '未提交的草稿', reason: '草稿挂在壳层，跨判断保留');
    await closeDb(tester);
  });

  testWidgets('页内搜索：按标题与描述过滤收件箱，无结果给空态，清空恢复', (tester) async {
    await db.captureInboxItem(title: '买牛奶', note: '下班顺路');
    await db.captureInboxItem(title: '遛狗');
    await pumpApp(tester);

    await tester.enterText(
      find.byKey(const Key('search-input-inboxSearch')),
      '顺路',
    );
    await settle(tester);
    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    expect(find.text('买牛奶'), findsOneWidget, reason: '描述命中');
    expect(find.text('遛狗'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('search-input-inboxSearch')),
      'xyz',
    );
    await settle(tester);
    expect(find.byKey(const Key('state-search-empty')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('search-input-inboxSearch')),
      '',
    );
    await settle(tester);
    expect(find.byKey(const Key('inboxList')), findsOneWidget);
    expect(find.text('遛狗'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('build 纪律：收件箱 200 条时列表惰性构建，只建可见行（issue #88）', (tester) async {
    for (var i = 0; i < 200; i++) {
      await db.captureInboxItem(title: '条目$i');
    }
    await pumpApp(tester);
    await expandPanel(tester);

    // children: 版本的 SliverList 同样只挂载可见 Element（未滚动时实测 11 行），
    // 行数区分不了构建方式；但它在 build() 时全量构造了全部行 widget
    //（SliverChildListDelegate.children）。惰性构建的可观察保证是 builder
    // delegate：行 widget 只在滚动需要时经 itemBuilder 构造。
    final list = tester.widget<ListView>(find.byKey(const Key('inboxList')));
    expect(
      list.childrenDelegate,
      isA<SliverChildBuilderDelegate>(),
      reason: 'ListView.builder 按需构造行，build() 不再全量构造 200 行',
    );
    final builtRows = tester.widgetList(find.byType(InboxRow)).length;
    expect(builtRows, lessThan(100), reason: '未滚动时只有可见行挂载');
    await closeDb(tester);
  });

  test('采集时间文案：今天 HH:mm、昨天、本周内周几、更早 M月d日', () {
    final now = DateTime(2026, 12, 2, 15, 30); // 周三
    int at(DateTime d) => d.millisecondsSinceEpoch;
    expect(
      captureTimeLabel(at(DateTime(2026, 12, 2, 10, 24)), now: now),
      '10:24',
    );
    expect(captureTimeLabel(at(DateTime(2026, 12, 1, 21, 5)), now: now), '昨天');
    expect(captureTimeLabel(at(DateTime(2026, 11, 29, 9, 0)), now: now), '周日');
    expect(
      captureTimeLabel(at(DateTime(2026, 11, 20, 9, 0)), now: now),
      '11月20日',
    );
  });
}
