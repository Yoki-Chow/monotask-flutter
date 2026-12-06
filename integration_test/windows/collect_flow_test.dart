// Windows 桌面端收集页取证（verify-monotask-windows 的主驱动面）。
// 驱动真实 main() 起的完整 App：真实窗口、真实文件库（--db= 隔离库）、真实空库种子。
// 判据来源：docs/features/collect.md（AC-COL-n）、docs/ux/collect.md（UX-COL-n）、
// docs/ui/windows/collect.md（UI-COL-n：几何、文案、状态矩阵、深浅色）。
// 一个文件 = 一组有序测试：每个 testWidgets 开头 launchApp 重新挂载界面（框架在测试之间
// 重置 widget 树），隔离库保留，库里的状态跨测试延续，所以测试顺序即用户旅程顺序。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module collect
import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/platform/quick_entry_hotkey.dart';
import 'package:monotask/ui/collect/inbox_row.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  // 面板每次启动一律收起（UX-COL-4），需要输入前先保证展开。
  Future<void> ensurePanelOpen(WidgetTester tester) async {
    if (find.byKey(const Key('capturePanelCollapsed')).evaluate().isNotEmpty) {
      await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    }
    expect(find.byKey(const Key('titleField')), findsOneWidget);
  }

  final inboxRows = find.descendant(
    of: find.byKey(const Key('inboxList')),
    matching: find.byType(InboxRow),
  );

  testWidgets('启动 + UX-COL-1：全新库落在收集页，面板收起，种子三条在收件箱，「开始判断 3」可用', (
    tester,
  ) async {
    await launchApp(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(
      find.byKey(const Key('capturePanelCollapsed')),
      findsOneWidget,
      reason: 'UX-COL-4 启动一律收起',
    );
    for (final title in ['给妈妈挑生日礼物', '整理旧照片硬盘', '研究家庭保险方案']) {
      expect(inList('inboxList', title), findsOneWidget, reason: '种子条目：$title');
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('openJudge')),
        matching: find.text('开始判断 3'),
      ),
      findsOneWidget,
    );
    await shot(tester, 'collect-01-seeded');
  });

  // 仓库主人 2026-12-06 裁定（docs/ux/collect.md UX-COL-4）：常规启动一律不自动展开录入，
  // 新库和上次展开过都一样；2026-12-07 落地（启动一律收起、收起状态不再持久化）。
  testWidgets('UX-COL-4：常规启动不自动展开录入（新库与上次展开过都一律收起）', (tester) async {
    await launchApp(tester);
    expect(
      find.byKey(const Key('capturePanelCollapsed')),
      findsOneWidget,
      reason: 'UX-COL-4 常规启动应是收起条，不自动展开录入',
    );
    expect(find.byKey(const Key('capturePanel')), findsNothing);
  });

  testWidgets('AC-COL-1 + AC-COL-5 + UX-COL-5：提交标题+描述后收件箱新增、字段完整、面板收起', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '买牛奶');
    await tester.enterText(find.byKey(const Key('noteField')), '下班顺路');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, find.byKey(const Key('capturePanelCollapsed')), reason: 'AC-COL-5 提交即收起');

    expect(inList('inboxList', '买牛奶'), findsOneWidget, reason: 'AC-COL-1 收件箱新增');
    expect(inList('inboxList', '下班顺路'), findsOneWidget, reason: 'AC-COL-1 描述完整');
    expect(
      find.byKey(const Key('capturePanelCollapsed')),
      findsOneWidget,
      reason: 'AC-COL-5 连续收集关：提交即收起',
    );

    final db = await openDb();
    final rows = await db.searchItems('买牛奶');
    await db.close();
    expect(rows, hasLength(1));
    expect(rows.single.kind.name, 'inbox');
    expect(rows.single.status.name, 'inbox');
    expect(rows.single.note, '下班顺路', reason: 'AC-COL-1 描述落库');
    await shot(tester, 'collect-02-submitted');
  });

  testWidgets('AC-COL-3 + UX-COL-4 + UX-COL-7 + UI-COL-9：草稿跨收起保留，收起条文案区分有无草稿', (tester) async {
    await launchApp(tester);
    // 上一个测试提交后面板已收起：这里展开即走「收起 → 重开 App → 展开」路径。
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('capture-collapsed-hint'))).data,
      '收集面板已收起',
      reason: 'UI-COL-9 草稿只在内存：重挂载（等价新进程）后收起条不再提示草稿',
    );
    await ensurePanelOpen(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '草稿标题');
    await tester.enterText(find.byKey(const Key('noteField')), '草稿描述');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));

    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('capture-collapsed-hint'))).data,
      '收集面板已收起 · 草稿已保留',
      reason: 'AC-COL-3 收起条文案区分有无草稿',
    );
    await shot(tester, 'collect-03-draft-collapsed');

    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    expect(textOf(tester, 'titleField'), '草稿标题', reason: 'AC-COL-3 标题草稿仍在');
    expect(textOf(tester, 'noteField'), '草稿描述', reason: 'AC-COL-3 描述草稿仍在');
  });

  testWidgets('UX-COL-2 + UI-COL-4：快速入口按钮展开面板并聚焦标题', (tester) async {
    await launchApp(tester);
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    await tapAndWait(tester, find.byKey(const Key('quickEntry')));
    await settle(tester);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
      reason: 'UX-COL-2 快速入口聚焦标题',
    );
  });

  testWidgets('UX-COL-2：焦点在壳层子树内时，Ctrl+Alt+Space 展开面板', (tester) async {
    await launchApp(tester);
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    await refocusShell(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
    );
  });

  testWidgets('UX-COL-2：提交后面板收起，不点别处直接按 Ctrl+Alt+Space 应展开（自然状态）', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '快捷键自然探针');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, find.byKey(const Key('capturePanelCollapsed')), reason: '提交完成并收起');
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(
      find.byKey(const Key('capturePanel')),
      findsOneWidget,
      reason:
          'UI-SHELL-8：持有焦点的控件消失后快捷键照样生效（2026-12-07 落地：'
          '壳层根 FocusScope 让焦点不落到壳层之外）。2026-12-06 实机复现过失效，'
          '取证与实验见 features/collect.md Gotchas',
    );
  });

  testWidgets('AC-COL-7 + UX-COL-2：全局快捷键在未聚焦与最小化时把窗口带到前台，直达收集录入并聚焦标题（post WM_HOTKEY 取证，物理按键留 Release 人工）', (
    tester,
  ) async {
    await launchApp(tester);
    // 启动即注册默认 Ctrl+Alt+Space（main.dart），启动后面板一律收起（UX-COL-4）。
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    // 半程 A：未聚焦（测试窗口实测不抢前台）——回调把窗口带到前台、进收集、
    // 展开面板并聚焦标题。
    expect(find.byKey(const Key('capturePanel')), findsNothing);
    expect(QuickEntryHotkey.instance.registered, 'ctrl+alt+space',
        reason: 'AC-COL-7 启动注册默认组合');
    expect(QuickEntryHotkey.instance.debugPostWmHotkey(), isTrue);
    final focusedA = await waitForForegroundOurs();
    await settle(tester);
    expect(focusedA, isTrue, reason: 'AC-COL-7 窗口到前台');
    expect(find.byKey(const Key('route-collect')), findsOneWidget,
        reason: 'AC-COL-7 直达收集');
    expect(find.byKey(const Key('capturePanel')), findsOneWidget,
        reason: 'AC-COL-7 录入展开');
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
      reason: 'AC-COL-7 标题获得焦点',
    );
    await shot(tester, 'collect-05-quickentry-unfocused');

    // 收起面板，准备最小化半程。
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    // 半程 B：最小化——同一条回调先恢复再前台。
    minimizeAppWindow();
    final minimized = await waitForCondition(windowMinimized);
    expect(minimized, isTrue, reason: '前置：窗口已最小化');
    expect(QuickEntryHotkey.instance.debugPostWmHotkey(), isTrue);
    final restored = await waitForCondition(() => !windowMinimized());
    final focusedB = await waitForForegroundOurs();
    await settle(tester);
    expect(restored, isTrue, reason: 'AC-COL-7 最小化被恢复');
    expect(focusedB, isTrue, reason: 'AC-COL-7 恢复后窗口在前台');
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
    );
    await shot(tester, 'collect-06-quickentry-minimized');
  });

  testWidgets('AC-COL-2：只填描述不填标题时，提交不可用', (tester) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '  ');
    await tester.enterText(find.byKey(const Key('noteField')), '只有描述');
    await tester.pump();
    expect(
      tester.widget<ShadButton>(find.byKey(const Key('submitCapture'))).onPressed,
      isNull,
      reason: 'AC-COL-2 标题必填',
    );
  });

  testWidgets('AC-COL-4 + UX-COL-6：设置里打开连续收集后，提交不收起、字段清空、可继续录入', (
    tester,
  ) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    // 两栏布局：连续收集开关在「收集」分类页里。
    await tapAndWait(tester, find.byKey(const Key('settings-category-collect')));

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
      tester.widget<ShadSwitch>(find.byKey(const Key('settings-continuousCapture'))).value,
      isFalse,
      reason: '连续收集默认关',
    );
    await tapAndWait(tester, find.byKey(const Key('settings-continuousCapture')));

    final db = await openDb();
    expect(await db.metaGet('continuousCapture'), '1');
    await db.close();

    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await ensurePanelOpen(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '连续第二条');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, inList('inboxList', '连续第二条'), reason: 'AC-COL-4 连续收集开：提交后继续录入');

    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: 'AC-COL-4 连续收集开：提交后面板不收起',
    );
    expect(textOf(tester, 'titleField'), '', reason: 'AC-COL-4 字段清空');
    expect(inList('inboxList', '连续第二条'), findsOneWidget);
    await shot(tester, 'collect-04-continuous-on');
  });

  // ---- UI 判据（docs/ui/windows/collect.md）：几何、文案、状态矩阵、深浅色 ----
  // 几何用 getSize / getRect，色值读 routeColors（ShadTheme 的 colorScheme），文案限定在路由根内。

  testWidgets('UI-COL-1：页头几何：标题 28 号字，搜索框 260x32，「快速入口」「开始判断 N」顶栏控件高 32 且贴内容右缘', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    final theme = ShadTheme.of(tester.element(find.byKey(const Key('route-collect'))));
    expect(theme.textTheme.h1.fontSize, AppTokens.title, reason: '标题字阶 28');

    expect(
      tester.getSize(find.byKey(const Key('search-box-inboxSearch'))),
      const Size(AppTokens.searchFieldWidth, AppTokens.topBarControlHeight),
      reason: 'UI-COL-1 页内搜索框 260x32（宽布局）',
    );
    final quick = tester.getSize(find.byKey(const Key('quickEntry')));
    final judgeSize = tester.getSize(find.byKey(const Key('openJudge')));
    debugPrint(
      'UI-COL-1 顶栏控件：quickEntry=$quick openJudge=$judgeSize'
      '（ShadButton height=${AppTokens.topBarControlHeight}；描边按钮另加上下各 1px 边框）',
    );
    expect(
      quick.height,
      AppTokens.topBarControlHeight,
      reason:
          'UI-COL-1 / design-system topBarControlHeight：顶栏控件统一高 32；实机量到 ${quick.height}',
    );
    expect(judgeSize.height, AppTokens.topBarControlHeight, reason: '主按钮无描边，高 32');
    final judge = tester.getRect(find.byKey(const Key('openJudge')));
    final viewWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(
      judge.right,
      closeTo(viewWidth - AppTokens.pagePaddingHorizontal, 0.5),
      reason: 'UI-COL-1 顶栏控件右缘对齐内容右缘',
    );
    expect(
      tester.getRect(find.byKey(const Key('search-box-inboxSearch'))).right,
      lessThanOrEqualTo(judge.left),
    );
    await shot(tester, 'collect-ui-01-header');
  });

  testWidgets('UI-COL-10：页头与面板文案：占位、快捷键后缀、「开始判断 N」、按钮与收起条', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    expect(tester.widget<Text>(find.byKey(const Key('page-title'))).data, '收集');
    expect(inRoute('collect', find.text('搜索收件箱…')), findsOneWidget);
    expect(
      inRoute('collect', find.text('快速入口 Ctrl+Alt+Space')),
      findsOneWidget,
      reason: 'UI-COL-10 宽布局带快捷键后缀',
    );
    // 计数以库为准（前面几条测试各提交过条目），不在测试里写死 N。
    final db = await openDb();
    final n = await db.customSelect(
      "select count(*) as c from task_items where status = 'inbox'",
    ).getSingle();
    await db.close();
    expect(
      find.descendant(
        of: find.byKey(const Key('openJudge')),
        matching: find.text('开始判断 ${n.read<int>('c')}'),
      ),
      findsOneWidget,
      reason: 'UI-COL-10「开始判断 N」带收件箱计数',
    );
    for (final copy in ['标题 *', '描述（可选）', '收进收件箱', '收起']) {
      expect(find.text(copy), findsOneWidget, reason: 'UI-COL-10 文案「$copy」');
    }
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));
    expect(find.text('收集面板已收起'), findsOneWidget, reason: 'UI-COL-10 无草稿收起条文案');
    expect(find.text('展开面板'), findsOneWidget);
  });

  testWidgets('UI-COL-2：面板 surfaceLow 底 + accentBorder 描边圆角 12，标题框 40 / 描述框 48 高，收件箱非空时渲染「收起」；收起条 44 高', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    final colors = routeColors(tester, 'collect');
    final deco =
        tester.widget<Container>(find.byKey(const Key('capturePanel'))).decoration
            as BoxDecoration;
    expect(deco.color, colors.custom['surfaceLow'], reason: 'UI-COL-2 surfaceLow 底');
    expect(
      (deco.border as Border).top.color,
      colors.custom['accentBorder'],
      reason: 'UI-COL-2 accentBorder 描边',
    );
    expect(deco.borderRadius, const BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)));

    double fieldHeight(String key) => tester
        .getSize(
          find.ancestor(of: find.byKey(Key(key)), matching: find.byType(Container)).first,
        )
        .height;
    expect(fieldHeight('titleField'), 40, reason: 'UI-COL-2 标题输入 40 高');
    expect(fieldHeight('noteField'), 48, reason: 'UI-COL-2 描述输入 48 高（2 行）');
    expect(
      find.text('标题 *'),
      findsOneWidget,
      reason: 'UI-COL-2 标题占位',
    );
    expect(
      find.text('描述（可选）'),
      findsOneWidget,
      reason: 'UI-COL-2 描述占位（2 行）',
    );
    expect(find.text('收起'), findsOneWidget, reason: 'UI-COL-2 收件箱非空时才渲染收起');

    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));
    expect(
      tester.getSize(find.byKey(const Key('capturePanelCollapsed'))).height,
      44,
      reason: 'UI-COL-2 收成 44 高提示条',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('capture-collapsed-hint'))).data,
      '收集面板已收起',
      reason: 'UI-COL-2 收起条文案区分有无草稿',
    );
    expect(find.text('展开面板'), findsOneWidget);
    await shot(tester, 'collect-ui-02-collapsed');
    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
  });

  testWidgets('UI-COL-3：分组标题 26 高，行高 50、节距 52，今天的条目显示 HH:mm，悬停行底 surfaceLow；回写三条采集时间（前置直写）', (
    tester,
  ) async {
    await launchApp(tester);
    expect(tester.getRect(find.byKey(const Key('inbox-header'))).height, 26);
    expect(
      find.descendant(of: find.byKey(const Key('inbox-header')), matching: find.text('收件箱')),
      findsOneWidget,
    );

    // 前置直写（非用户路径）：drift 流不会被另一个连接的写入通知，这里只写，下一条测试重启后断言。
    final db = await openDb();
    final id = (await db.searchItems('给妈妈挑生日礼物')).single.id;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int at(int dayOffset, int h, int m) => DateTime(
      today.year,
      today.month,
      today.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;
    Future<void> backdate(String title, int ms) =>
        (db.update(db.taskItems)..where((t) => t.title.equals(title))).write(
          TaskItemsCompanion(updatedAt: Value(ms)),
        );
    await backdate('整理旧照片硬盘', at(-1, 9, 0)); // 昨天
    await backdate('研究家庭保险方案', at(-3, 9, 0)); // 本周内：周几
    await backdate('买牛奶', at(-20, 9, 0)); // 更早：M月d日
    await db.close();

    final row = find.byKey(Key('inbox-item-$id'));
    expect(tester.getSize(row).height, 50, reason: 'UI-COL-3 行高 50');
    expect(
      tester.getRect(inboxRows.at(1)).top - tester.getRect(inboxRows.at(0)).top,
      52,
      reason: '行节距 52 = 行 50 + 分隔线 1 + 空隙 1',
    );
    expect(
      tester.widget<Text>(find.descendant(of: row, matching: find.byKey(const Key('inbox-time')))).data,
      matches(RegExp(r'^\d\d:\d\d$')),
      reason: 'UI-COL-3 今天 → HH:mm',
    );

    final colors = routeColors(tester, 'collect');
    Color? rowBg() =>
        (tester.widget<Container>(row).decoration as BoxDecoration?)?.color;
    expect(rowBg(), isNull, reason: '未悬停无底色');
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(row));
    await tester.pump(const Duration(milliseconds: 200));
    expect(rowBg(), colors.custom['surfaceLow'], reason: 'UI-COL-3 悬停底 surfaceLow');
    await gesture.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 200));
    expect(rowBg(), isNull, reason: '移开后底色复原');
  });

  testWidgets('UI-COL-3：采集时间文案 昨天 / 周几 / M月d日（上一条回写后重启）', (tester) async {
    await launchApp(tester);
    String timeOf(String title) => tester.widget<Text>(
      find.descendant(
        of: find.ancestor(of: inList('inboxList', title), matching: find.byType(InboxRow)),
        matching: find.byKey(const Key('inbox-time')),
      ),
    ).data!;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final threeDaysAgo = DateTime(today.year, today.month, today.day - 3);
    final twentyDaysAgo = DateTime(today.year, today.month, today.day - 20);
    expect(timeOf('整理旧照片硬盘'), '昨天');
    expect(timeOf('研究家庭保险方案'), weekdays[threeDaysAgo.weekday - 1]);
    expect(timeOf('买牛奶'), '${twentyDaysAgo.month}月${twentyDaysAgo.day}日');
    await shot(tester, 'collect-ui-03-time-labels');
  });

  testWidgets('UI-COL-7 + UX-COL-10：页内搜索无结果时显示「没有找到匹配的收集条目」空态，清空后恢复', (tester) async {
    await launchApp(tester);
    await tester.enterText(find.byKey(const Key('search-input-inboxSearch')), '不存在的关键词');
    await tester.pump(const Duration(milliseconds: 300));
    final state = find.byKey(const Key('state-search-empty'));
    expect(state, findsOneWidget);
    expect(
      find.descendant(of: state, matching: find.text('没有找到匹配的收集条目')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: state, matching: find.text('换个关键词；搜索范围是收件箱条目的标题与描述')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('inboxList')), findsNothing);
    await shot(tester, 'collect-ui-04-search-empty');
    await tester.enterText(find.byKey(const Key('search-input-inboxSearch')), '');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('inboxList')), findsOneWidget);
  });

  testWidgets('UI-SHELL-12 + UI-COL-1 + UI-COL-2 + UI-COL-3：设置页切浅色再切深色，收集页色板随之切换，几何不变', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    // 隔离库默认跟随系统，本机系统主题可能是深色：先显式切浅色，再切深色，两次都断言色值。
    // PR3 起外观是 ShadSelect 下拉：先点触发器再点选项。
    Future<void> pickTheme(String value) async {
      await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
      await settle(tester);
      await tapAndWait(tester, find.byKey(const Key('select-themeMode')));
      await settle(tester);
      await tapAndWait(tester, find.byKey(Key('choice-themeMode-$value')));
      await settle(tester);
      final db = await openDb();
      expect(await db.metaGet('themeMode'), value);
      await db.close();
      await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
      await settle(tester);
    }

    await pickTheme('light');
    await ensurePanelOpen(tester); // 切主题后页面重挂载，面板回到一律收起态
    final light = routeColors(tester, 'collect');
    expect(light.primary, AppColorsLight.primary);
    expect(light.background, AppColorsLight.background);
    final panelLight = tester.getRect(find.byKey(const Key('capturePanel')));
    final rowLight = tester.getSize(inboxRows.first);
    await shot(tester, 'collect-ui-05-light');

    await pickTheme('dark');
    await ensurePanelOpen(tester);
    final dark = routeColors(tester, 'collect');
    expect(dark.primary, AppColorsDark.primary);
    expect(dark.background, AppColorsDark.background);
    expect(
      tester.getRect(find.byKey(const Key('capturePanel'))),
      panelLight,
      reason: 'UI-SHELL-12 深浅两套色板共用几何',
    );
    expect(tester.getSize(inboxRows.first), rowLight);
    await shot(tester, 'collect-ui-06-dark');

    // 还原跟随系统，不影响后续截图。
    await pickTheme('system');
  });

  // AC-COL-8 / UI-SHELL-15 / UI-SHELL-16（2026-12-07 裁定）：收件条目详情也有
  // 「移到回收站」，点它先出全局确认对话框；取消不写库（二开库断言），确认进回收站。
  testWidgets('AC-COL-8 + UI-SHELL-15 + UI-SHELL-16：收件详情「移到回收站」先出确认对话框，取消不写库，确认进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    final db0 = await openDb();
    final id = (await db0.searchItems('给妈妈挑生日礼物')).single.id;
    await db0.close();

    await tapAndWait(tester, inList('inboxList', '给妈妈挑生日礼物'));
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(find.text('收件条目：去「收集」页过判断卡，五选归类。'), findsOneWidget);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：收件条目详情也有「移到回收站」',
    );

    // 取消：不写库（AC-COL-8 点取消则条目不动）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    expect(
      find.byKey(const Key('detailDeleteConfirm-confirm')),
      findsOneWidget,
      reason: 'UI-SHELL-15：用户发起的删除先出确认对话框',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('detailDeleteConfirm-confirm')),
        matching: find.text('移到回收站'),
      ),
      findsOneWidget,
      reason: 'UI-SHELL-15：确认键文案随操作',
    );
    expect(
      find.text('「给妈妈挑生日礼物」会进入回收站，可从沉淀的回收站恢复'),
      findsOneWidget,
      reason: 'UI-SHELL-16：说明文案（对话框在根 Navigator overlay）',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-cancel')));
    await waitUntilGone(
      tester,
      find.byKey(const Key('detailDeleteConfirm-confirm')),
      reason: '取消关闭对话框',
    );
    expect(find.byKey(const Key('detail-panel')), findsOneWidget, reason: '取消后面板不动');
    expect(inList('inboxList', '给妈妈挑生日礼物'), findsOneWidget);
    final db1 = await openDb();
    final row = await db1.taskItemById(id);
    await db1.close();
    expect(row!.status.name, 'inbox', reason: 'AC-COL-8：取消则条目不动');
    expect(row.trashedAt, isNull, reason: '点取消后库没有写入');

    // Esc 也关对话框，同样不写库（UI-SHELL-15）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    expect(find.byKey(const Key('detailDeleteConfirm-confirm')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detailDeleteConfirm-confirm')),
      reason: 'Esc 关闭确认对话框',
    );
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    final db2 = await openDb();
    final rowEsc = await db2.taskItemById(id);
    await db2.close();
    expect(rowEsc!.status.name, 'inbox', reason: 'Esc 关闭不写库');

    // 确认：进回收站、从收件箱消失、面板收起。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await waitUntilGone(tester, find.byKey(const Key('detail-panel')));
    expect(inList('inboxList', '给妈妈挑生日礼物'), findsNothing);
    final db3 = await openDb();
    final row2 = await db3.taskItemById(id);
    await db3.close();
    expect(row2!.status.name, 'trashed');
    expect(row2.trashedAt, isNotNull);
    expect(row2.statusBeforeTrash, 'inbox');
    await shot(tester, 'collect-08-detail-trash-confirmed');
  });

  testWidgets('UI-COL-6 + UI-COL-1 + UI-COL-2 + UX-COL-8 + UX-COL-9：收件详情有「移到回收站」；判断「垃圾箱」确认过卡后收件箱空态，「开始判断」禁用，面板不再渲染「收起」', (
    tester,
  ) async {
    await launchApp(tester);
    // UX-COL-8：点收件箱条目进详情。详情有提示文案与「移到回收站」（AC-COL-8 已单测取消与确认）。
    await tapAndWait(tester, inList('inboxList', '整理旧照片硬盘'));
    expect(find.byKey(const Key('detail-panel')), findsOneWidget, reason: 'UX-COL-8 点行进详情');
    expect(find.text('收件条目：去「收集」页过判断卡，五选归类。'), findsOneWidget);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：各条目详情都有「移到回收站」',
    );
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await waitUntilGone(tester, find.byKey(const Key('detail-panel')));

    // UX-COL-9：收件箱非空时「开始判断 N」进判断；每张卡选「垃圾箱」，确认对话框确认，直到过完。
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget, reason: 'UX-COL-9 进入判断');
    // 判断队列是一次性快照查询（JudgePage._load），IO 慢时首帧还没有卡：有界等首张出现。
    await waitFor(
      tester,
      find.byKey(const Key('judgeCard')),
      reason: '进入判断后首张判断卡出现',
    );
    var guard = 0;
    while (find.byKey(const Key('judgeCard')).evaluate().isNotEmpty && guard < 12) {
      guard++;
      await tapAndWait(tester, find.byKey(const Key('judgeToTrash')));
      await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
      await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-confirm')));
      await settle(tester);
    }
    expect(guard, lessThan(12), reason: '过卡循环没有收敛');
    await waitFor(tester, find.text('判断完成'), reason: '判断完成摘要');
    await tapAndWait(tester, find.byKey(const Key('judgeBackToCollect')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);

    final db = await openDb();
    final n = await db.customSelect(
      "select count(*) as c from task_items where status = 'inbox'",
    ).getSingle();
    await db.close();
    expect(n.read<int>('c'), 0, reason: '库侧：收件箱为空');

    final empty = find.byKey(const Key('state-empty'));
    expect(empty, findsOneWidget);
    expect(find.descendant(of: empty, matching: find.text('收件箱已清空')), findsOneWidget);
    expect(
      find.descendant(of: empty, matching: find.text('随手记录的想法会先落在这里，判断后再进入各分区')),
      findsOneWidget,
    );
    final card = find.byKey(const Key('state-card'));
    final cardDeco = tester.widget<Container>(card).decoration as BoxDecoration;
    expect(cardDeco.color, routeColors(tester, 'collect').background, reason: '状态卡 background 底');
    expect(cardDeco.borderRadius, const BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)));
    expect(
      tester.widget<ShadButton>(find.byKey(const Key('openJudge'))).onPressed,
      isNull,
      reason: 'UI-COL-1 收件箱空时「开始判断」禁用',
    );
    expect(
      find.descendant(of: find.byKey(const Key('openJudge')), matching: find.text('开始判断 0')),
      findsOneWidget,
      reason: 'UI-COL-10 收件箱空的文案是「开始判断 0」（02-收集-收件箱空 页；「开始判断」只在加载中出现）',
    );
    expect(
      find.byKey(const Key('capturePanelCollapsed')),
      findsOneWidget,
      reason: 'UX-COL-4 判断回收集页重挂载（等价新启动）后仍一律收起',
    );
    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      find.byKey(const Key('collapseCapture')),
      findsNothing,
      reason: 'UI-COL-2 收件箱空时面板不显示收起',
    );
    await shot(tester, 'collect-ui-07-empty');
  });
}
