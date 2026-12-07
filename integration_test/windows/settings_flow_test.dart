// Windows 桌面端设置页取证（verify-monotask-windows 的主驱动面）。
// 判据来源：docs/features/settings.md（AC-SET-n）、docs/ux/settings.md（UX-SET-n）、
// docs/ui/windows/settings.md（UI-SET-n：两栏几何、分类项、卡与行、组标签、色值、文案）。
// 工作包 .trae/prompts/windows-code/03-settings-page.md：PR1 两栏布局 → PR2 返回与搜索
// → PR3 短枚举换下拉。P8 追加：AC-SET-2（垃圾箱自动清理起算门控）与起算时刻
// 记法（UX-SET-4）。P5 落地快捷键分类（UI-SET-11/12、UX-SET-10、AC-SET-7/8）。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module settings
import 'dart:math' as math;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/platform/quick_entry_hotkey.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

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

  /// 前置直写（非用户路径）：设自动清理门控 meta（周期 + 起算时刻，daysAgo 天前）。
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

  Future<void> openTrashAndCheck(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
  }

  Finder contentTitle(String text) => find.descendant(
    of: find.byKey(const Key('settingsContent')),
    matching: find.text(text),
  );

  /// 卡内的 1px 分隔线（_card 里 constraints maxHeight == 1 的 Container）。
  Finder cardDividers(String cardKey) => find.descendant(
    of: find.byKey(Key('settings-card-$cardKey')),
    matching: find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxHeight == 1,
    ),
  );

  BoxDecoration decoOf(WidgetTester tester, Key key) {
    final c = tester.widget<Container>(find.byKey(key));
    return (c.decoration ?? (c.color == null ? null : BoxDecoration(color: c.color)))!
        as BoxDecoration;
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
  }

  Future<void> openCategory(WidgetTester tester, String id) async {
    await tapAndWait(tester, find.byKey(Key('settings-category-$id')));
    await settle(tester);
  }

  /// 短枚举下拉的选项流（PR3 起 choice-<key>-<value> 是 ShadOption，
  /// 要先点开 `select-<key>` 触发器再点选项）。
  Future<void> pickOption(WidgetTester tester, String key, String value) async {
    await tapAndWait(tester, find.byKey(Key('select-$key')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('choice-$key-$value')));
    await settle(tester);
  }

  testWidgets('UI-SET-1：两栏布局：分类栏 268 surfaceLow、1px divider、内容区 background；内容列 788 居中（留白按规则算出与量出对比）；六个分类、默认落外观', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    final colors = routeColors(tester, 'settings');
    final route = tester.getRect(find.byKey(const Key('route-settings')));

    // 左分类栏（UI-SET-1：宽 268、底 surfaceLow）
    final barRect = tester.getRect(find.byKey(const Key('settingsCategoryBar')));
    expect(barRect.left, route.left);
    expect(barRect.width, AppTokens.settingsCategoryBarWidth);
    expect(barRect.height, route.height);
    expect(
      decoOf(tester, const Key('settingsCategoryBar')).color,
      colors.custom['surfaceLow'],
    );

    // 右侧 1px divider
    final dividerRect = tester.getRect(find.byKey(const Key('settingsDivider')));
    expect(dividerRect.width, 1);
    expect(dividerRect.left, barRect.right);

    // 内容区底 background
    expect(
      decoOf(tester, const Key('settingsContentArea')).color,
      colors.background,
    );
    final scrollRect = tester.getRect(find.byKey(const Key('settingsScroll')));
    expect(scrollRect.left, dividerRect.right);
    expect(scrollRect.right, route.right);

    // 留白实验：内容列最大 788 居中，规则 = max(32, (内容区宽 - 788) / 2)。
    // 用 getRect 量出来对比，两个数都进报告。
    final contentWidth = scrollRect.width;
    final computed = math.max(
      AppTokens.space8,
      (contentWidth - AppTokens.settingsContentMaxWidth) / 2,
    );
    final columnRect = tester.getRect(find.byKey(const Key('settingsContent')));
    final leftMargin = columnRect.left - scrollRect.left;
    final rightMargin = scrollRect.right - columnRect.right;
    expect(leftMargin, computed, reason: 'UI-SET-1 规则算出 $computed，量到 left=$leftMargin');
    expect(rightMargin, computed, reason: 'UI-SET-1 规则算出 $computed，量到 right=$rightMargin');
    expect(
      columnRect.width,
      math.min(AppTokens.settingsContentMaxWidth, contentWidth - 2 * AppTokens.space8),
    );
    debugPrint(
      'UI-SET-1 留白实验：内容区宽 $contentWidth → 规则算出左右留白 $computed；'
      'getRect 量到 left=$leftMargin right=$rightMargin；内容列宽 ${columnRect.width}',
    );

    // 七分类中的六个（快捷键分类仅 Windows/Mac 渲染，控件随 P5 落地）
    for (final id in [
      'appearance',
      'collect',
      'reviewArchive',
      'dataExport',
      'general',
      'tags',
    ]) {
      expect(find.byKey(Key('settings-category-$id')), findsOneWidget);
    }

    // 每次进入设置落在外观（features/settings.md 导航与搜索）
    final appearance = find.byKey(const Key('settings-category-appearance'));
    expect(
      tester
          .widget<Semantics>(
            find.ancestor(of: appearance, matching: find.byType(Semantics)).first,
          )
          .properties
          .selected,
      isTrue,
      reason: '默认选中外观',
    );
    expect(find.byKey(const Key('settings-card-appearance')), findsOneWidget);
    await shot(tester, 'settings-01-two-columns');
  });

  testWidgets('UI-SET-13：分类项几何与三态：高 34、距栏缘内缩 12、图标 20 加间距 12、选中 accentSoft/accentForeground/600、悬停 surfaceHigh', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    final colors = routeColors(tester, 'settings');
    final barRect = tester.getRect(find.byKey(const Key('settingsCategoryBar')));

    Finder item(String id) => find.byKey(Key('settings-category-$id'));

    /// 量几何用 DecoratedBox：getRect 拿到的是含 12 margin 的外框，
    /// 视觉块（底色 / 圆角）是 DecoratedBox。
    Finder itemDeco(String id) => find.descendant(
      of: find.byKey(Key('settings-category-$id')),
      matching: find.byType(DecoratedBox),
    );

    // 选中项（默认外观）
    final selectedRect = tester.getRect(itemDeco('appearance'));
    expect(selectedRect.height, AppTokens.settingsCategoryItemHeight);
    expect(selectedRect.left - barRect.left, AppTokens.sidebarInset);
    expect(
      decoOf(tester, const Key('settings-category-appearance')).color,
      colors.custom['accentSoft'],
    );
    final selectedText = tester.widget<Text>(
      find.descendant(of: item('appearance'), matching: find.byType(Text)),
    );
    expect(selectedText.style!.fontWeight, FontWeight.w600);
    expect(selectedText.style!.color, colors.accentForeground);
    final selectedIcon = tester.widget<Icon>(
      find.descendant(of: item('appearance'), matching: find.byType(Icon)),
    );
    expect(selectedIcon.size, 20);
    expect(selectedIcon.color, colors.accentForeground);

    // 未选中项（收集）
    final idleRect = tester.getRect(itemDeco('collect'));
    expect(idleRect.height, AppTokens.settingsCategoryItemHeight);
    expect(
      decoOf(tester, const Key('settings-category-collect')).color,
      isNull,
    );
    final idleText = tester.widget<Text>(
      find.descendant(of: item('collect'), matching: find.byType(Text)),
    );
    expect(idleText.style!.fontWeight, FontWeight.w400);
    expect(idleText.style!.color, colors.foreground);
    final idleIcon = tester.widget<Icon>(
      find.descendant(of: item('collect'), matching: find.byType(Icon)),
    );
    expect(idleIcon.size, 20);
    expect(idleIcon.color, colors.mutedForeground);

    // 图标 20 + 间距 12 + 名称（图标盒右缘到文字左缘 12）
    final selectedIconRect = tester.getRect(
      find.descendant(of: item('appearance'), matching: find.byType(Icon)),
    );
    final selectedLabelRect = tester.getRect(
      find.descendant(of: item('appearance'), matching: find.byType(Text)),
    );
    debugPrint(
      'UI-SET-13 量值：item=${selectedRect.width}x${selectedRect.height} '
      'icon=${selectedIconRect.width}x${selectedIconRect.height}@${selectedIconRect.left} '
      'label=${selectedLabelRect.width}x${selectedLabelRect.height}@${selectedLabelRect.left}',
    );
    expect(selectedIconRect.left - selectedRect.left, AppTokens.space3);
    expect(selectedLabelRect.left - selectedIconRect.right, AppTokens.space3);
    debugPrint('UI-SET-13 图标到文字间距量值 label.left-icon.right=${selectedLabelRect.left - selectedIconRect.right}');

    // 悬停未选中项 → surfaceHigh；移开复原
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(item('collect')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      decoOf(tester, const Key('settings-category-collect')).color,
      colors.custom['surfaceHigh'],
      reason: 'UI-SET-13 悬停底 surfaceHigh',
    );
    await gesture.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      decoOf(tester, const Key('settings-category-collect')).color,
      isNull,
    );
  });

  testWidgets('UI-SET-16 + UI-SET-17：外观分类页：页标题 20/600 与卡内文字左对齐、标题下 24 第一张卡；卡 surfaceLow 无边框圆角 12；行高 70 左右内缩 16、控件右对齐垂直居中', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    final colors = routeColors(tester, 'settings');
    final scrollRect = tester.getRect(find.byKey(const Key('settingsScroll')));

    // 页标题（settingsContent 内树序首个「外观」是页标题，第二个是行标题）
    final titleFinder = contentTitle('外观');
    expect(titleFinder, findsAtLeastNWidgets(1));
    final titleRect = tester.getRect(titleFinder.first);
    final titleStyle = tester.widget<Text>(titleFinder.first).style!;
    expect(titleStyle.fontSize, AppTokens.subtitle, reason: 'UI-SET-16 标题 20 号');
    expect(titleStyle.fontWeight, FontWeight.w600, reason: 'UI-SET-16 字重 600');
    expect(
      titleRect.top - scrollRect.top,
      AppTokens.settingsContentTopPadding,
      reason: 'UI-SET-1 内容列上留白 64',
    );

    // 第一张卡
    final cardRect = tester.getRect(find.byKey(const Key('settings-card-appearance')));
    expect(cardRect.top - titleRect.bottom, AppTokens.space6, reason: 'UI-SET-16 标题下 24');
    expect(
      titleRect.left - cardRect.left,
      AppTokens.space4,
      reason: 'UI-SET-16 标题与卡内文字左对齐（卡内行内缩 16）',
    );
    final cardDeco = decoOf(tester, const Key('settings-card-appearance'));
    expect(cardDeco.color, colors.custom['surfaceLow'], reason: 'UI-SET-17 卡底 surfaceLow');
    expect(cardDeco.border, isNull, reason: 'UI-SET-17 卡无边框');
    expect(
      cardDeco.borderRadius,
      const BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)),
      reason: 'UI-SET-17 卡圆角 12',
    );

    // 行
    final rowRect = tester.getRect(find.byKey(const Key('settings-row-theme')));
    expect(rowRect.height, AppTokens.settingsRowHeight, reason: 'UI-SET-17 行高 70');
    expect(rowRect.left, cardRect.left);
    final rowTitleRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('settings-row-theme')),
        matching: find.text('外观'),
      ),
    );
    expect(rowTitleRect.left - rowRect.left, AppTokens.space4, reason: 'UI-SET-17 行左右内缩 16');

    // 控件右对齐、垂直居中（外观行的控件是 ShadSelect 下拉，UI-SET-2 高 32）
    final selectRect = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('settings-row-theme')),
        matching: find.byWidgetPredicate((w) => w is ShadSelect),
      ),
    );
    expect(
      selectRect.height,
      AppTokens.topBarControlHeight,
      reason: 'UI-SET-2 下拉高 32',
    );
    expect(selectRect.right, rowRect.right - AppTokens.space4, reason: 'UI-SET-17 控件右对齐');
    expect(selectRect.center.dy, rowRect.center.dy, reason: 'UI-SET-17 控件垂直居中');
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-theme')),
        matching: find.text('跟随系统'),
      ),
      findsOneWidget,
      reason: 'UI-SET-2 触发器显示当前选中项',
    );
    await shot(tester, 'settings-02-appearance');
  });

  testWidgets('UI-SET-17 + UI-SET-3：收集分类：两行 70 高、相邻行 1px divider（首行上方末行下方不画）、开关开启色 primary、说明在标题下方', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'collect');
    final colors = routeColors(tester, 'settings');

    final cardRect = tester.getRect(find.byKey(const Key('settings-card-collect')));
    final row1 = tester.getRect(find.byKey(const Key('settings-row-continuousCapture')));
    final row2 = tester.getRect(find.byKey(const Key('settings-row-reliefExit')));
    expect(row1.height, AppTokens.settingsRowHeight);
    expect(row2.height, AppTokens.settingsRowHeight);
    expect(row2.top - row1.bottom, 1, reason: 'UI-SET-17 相邻行之间 1px divider');

    final dividers = cardDividers('collect');
    expect(dividers, findsOneWidget, reason: '两行只有中间一条 divider（首行上方与末行下方不画）');
    expect(tester.getRect(dividers.first).top, row1.bottom);
    expect(tester.getRect(dividers.first).bottom, row2.top);
    expect(
      tester.getRect(dividers.first).bottom,
      lessThanOrEqualTo(cardRect.bottom),
    );

    // 开关：开启色 primary（2026-12-07 文档改版，与行动页「显示已完成」开关相同），
    // 默认关、右对齐垂直居中。开启色不写在调用处，走全局主题
    // （theme.dart 的 switchTheme.checkedTrackColor = primary）。
    final sw = tester.widget<ShadSwitch>(
      find.byKey(const Key('settings-reliefExit')),
    );
    expect(sw.value, isFalse, reason: '减压出口默认关');
    expect(sw.checkedTrackColor, isNull, reason: 'UI-SET-3 调用处不传开启色，样式走全局主题');
    final swRect = tester.getRect(find.byKey(const Key('settings-reliefExit')));
    expect(swRect.right, row2.right - AppTokens.space4);
    expect(swRect.center.dy, row2.center.dy);

    // 开启后轨道渲染主题 primary（UI-SET-2 验收：浅色、深色下开启轨道都是 primary；
    // 本测试跑在系统主题下，colors 取路由根解析后的色）。开关的值在写入落库、
    // FutureBuilder 重读之后才翻（_saveMeta → setState → 新 future），用有界等待。
    // 开关子树里轨道的 ShadDecorator 在滑块的之前，取第一个。末尾点回默认关。
    Color? trackColor() => tester
        .widgetList<ShadDecorator>(
          find.descendant(
            of: find.byKey(const Key('settings-reliefExit')),
            matching: find.byType(ShadDecorator),
          ),
        )
        .first
        .decoration!
        .color;
    Future<void> pumpUntilTrack(Color color) async {
      for (var i = 0; i < 20 && trackColor() != color; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    expect(trackColor(), colors.input, reason: '关态轨道 input');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings-reliefExit')));
    await pumpUntilTrack(colors.primary);
    expect(
      trackColor(),
      colors.primary,
      reason: 'UI-SET-3 开启后轨道 primary',
    );
    await tester.tap(find.byKey(const Key('settings-reliefExit')));
    await pumpUntilTrack(colors.input);
    expect(trackColor(), colors.input, reason: '关回后轨道回 input');

    // 说明（UI-SET-17：标题下方说明 small 色 mutedForeground）
    final desc = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('settings-row-reliefExit')),
        matching: find.text('默认关；开启后收件箱可一键推迟整理'),
      ),
    );
    expect(desc.style!.fontSize, AppTokens.body);
    expect(desc.style!.fontWeight, FontWeight.w500);
    expect(desc.style!.color, colors.mutedForeground);
    await shot(tester, 'settings-03-collect');
  });

  testWidgets('UI-SET-18：回顾与归档分组：组标签 caption mutedForeground，距上一张卡 40、距本卡 20；其余分类不分组', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'reviewArchive');

    final titleRect = tester.getRect(contentTitle('回顾与归档').first);
    final cardReview = tester.getRect(find.byKey(const Key('settings-card-review')));
    final cardArchive = tester.getRect(find.byKey(const Key('settings-card-archive')));
    final cardTrash = tester.getRect(find.byKey(const Key('settings-card-trash')));
    final labelReview = tester.getRect(contentTitle('回顾').first);
    final labelArchive = tester.getRect(contentTitle('归档').first);
    final labelTrash = tester.getRect(contentTitle('垃圾箱').first);

    final labelStyle = tester.widget<Text>(contentTitle('回顾').first).style!;
    expect(labelStyle.fontSize, AppTokens.caption, reason: 'UI-SET-18 组标签 caption');
    expect(labelStyle.color, routeColors(tester, 'settings').mutedForeground);

    // 标题下 24 + 距上一张卡 40：回顾是第一组，标题到组标签的距离文档未单列，
    // 实现取 24 + 40 = 64（见报告「待确认」）。
    expect(labelReview.top - titleRect.bottom, 64);
    expect(cardReview.top - labelReview.bottom, 20, reason: 'UI-SET-18 距本卡 20');
    expect(labelArchive.top - cardReview.bottom, 40, reason: 'UI-SET-18 距上一张卡 40');
    expect(cardArchive.top - labelArchive.bottom, 20);
    expect(labelTrash.top - cardArchive.bottom, 40);
    expect(cardTrash.top - labelTrash.bottom, 20);

    // 组内行与分隔线（回顾组两行，归档 / 垃圾箱各一行）
    expect(cardDividers('review'), findsOneWidget);
    expect(cardDividers('archive'), findsNothing);
    expect(cardDividers('trash'), findsNothing);

    // 其余分类不分组（UI-SET-18）
    await openCategory(tester, 'collect');
    expect(contentTitle('回顾'), findsNothing);
    expect(contentTitle('归档'), findsNothing);
    expect(contentTitle('垃圾箱'), findsNothing);
    await shot(tester, 'settings-04-review-archive');
  });

  testWidgets('UI-SET-3 + AC-SET-1 冒烟：开关与主题三选落库（两栏布局下不回退）', (tester) async {
    await launchApp(tester);
    await openSettings(tester);

    // 主题：深色即时生效并落库；浅色；回到跟随系统（本机系统是深色，背景不断言浅色）
    await pickOption(tester, 'themeMode', 'dark');
    expect(
      ShadTheme.of(tester.element(find.byKey(const Key('titlebar')))).colorScheme.background,
      AppColorsDark.background,
      reason: 'AC-SET-1 全 App 即时变深色',
    );
    final db = await openDb();
    expect(await db.metaGet('themeMode'), 'dark');
    await db.close();
    await pickOption(tester, 'themeMode', 'light');
    expect(
      ShadTheme.of(tester.element(find.byKey(const Key('titlebar')))).colorScheme.background,
      AppColorsLight.background,
    );
    await pickOption(tester, 'themeMode', 'system');
    final db2 = await openDb();
    expect(await db2.metaGet('themeMode'), 'system');
    await db2.close();

    // 开关落库（收集分类）
    await openCategory(tester, 'collect');
    await tapAndWait(tester, find.byKey(const Key('settings-continuousCapture')));
    final db3 = await openDb();
    expect(await db3.metaGet('continuousCapture'), '1');
    await db3.close();
    await tapAndWait(tester, find.byKey(const Key('settings-continuousCapture')));
    final db4 = await openDb();
    expect(await db4.metaGet('continuousCapture'), '0');
    await db4.close();
  });

  testWidgets('UI-SET-5 + UI-SET-6：导出行未选目录显示「未选择」、「立即导出」禁用、「上次导出：还没有」；通用行版本 0.9.0', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'dataExport');
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-exportDir')),
        matching: find.text('未选择'),
      ),
      findsOneWidget,
      reason: 'UI-SET-5 未选目录显示「未选择」',
    );
    expect(
      tester.widget<ShadButton>(find.byKey(const Key('exportNow'))).onPressed,
      isNull,
      reason: 'UI-SET-5 无目录禁用「立即导出」',
    );
    final lastExport = tester.widget<Text>(
      find.byKey(const Key('lastExportAt')),
    );
    expect(lastExport.data!.startsWith('上次导出：'), isTrue);
    expect(lastExport.data!.contains('还没有'), isTrue);

    await openCategory(tester, 'general');
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-version')),
        matching: find.text('0.9.0'),
      ),
      findsOneWidget,
      reason: 'UI-SET-6 版本 0.9.0',
    );
    await shot(tester, 'settings-05-data-general');
  });

  testWidgets('AC-SET-6 落库半程：归档方式切「手动」持久化（行为半程随 PR3 全链路取证）', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'reviewArchive');
    await pickOption(tester, 'archiveMode', 'manual');
    final db = await openDb();
    expect(await db.metaGet('archiveMode'), 'manual');
    await db.close();
    // 还原默认，不给后续运行留状态
    await pickOption(tester, 'archiveMode', 'auto');
    final db2 = await openDb();
    expect(await db2.metaGet('archiveMode'), 'auto');
    await db2.close();
  });

  testWidgets('UI-SET-2：外观下拉：触发器 32 高、三个选项（跟随系统/浅色/深色）、选中项 accent 底、选完下拉收起且即时生效', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    final colors = routeColors(tester, 'settings');

    // 打开下拉：三个选项在浮层里（限定在 ShadOption 内，避开触发器同文案）
    await tapAndWait(tester, find.byKey(const Key('select-themeMode')));
    await settle(tester);
    final optionFinder = find.byWidgetPredicate((w) => w is ShadOption);
    for (final label in ['跟随系统', '浅色', '深色']) {
      expect(
        find.descendant(of: optionFinder, matching: find.text(label)),
        findsOneWidget,
        reason: 'UI-SET-2 选项「$label」',
      );
    }
    // 选中项底 accent（2026-12-07 已确认：下拉选中色 accent）
    final selectedOption = tester.widget<ShadOption>(
      find.byKey(const Key('choice-themeMode-system')),
    );
    expect(selectedOption.selectedBackgroundColor, colors.accent);

    // 选「深色」：下拉收起、全 App 即时变深色
    await tapAndWait(tester, find.byKey(const Key('choice-themeMode-dark')));
    await settle(tester);
    expect(find.byKey(const Key('choice-themeMode-dark')), findsNothing,
        reason: 'UI-SET-2 选中后下拉收起');
    expect(
      ShadTheme.of(tester.element(find.byKey(const Key('titlebar')))).colorScheme.background,
      AppColorsDark.background,
      reason: 'UI-SET-2 选中后即时生效',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-theme')),
        matching: find.text('深色'),
      ),
      findsOneWidget,
      reason: '触发器显示新选中项',
    );
    await shot(tester, 'settings-09-select-dark');
    // 还原跟随系统
    await pickOption(tester, 'themeMode', 'system');
  });

  testWidgets('UX-SET-1：左上「返回」回到进入设置前的页面（收集进 → 回收集；行动进 → 回行动）', (tester) async {
    await launchApp(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('settingsBack')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget, reason: 'UX-SET-1 返回回收集');

    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('settingsBack')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget, reason: 'UX-SET-1 返回回进入前的页面');
  });

  testWidgets('UI-SET-13 顶区结构：「返回」距栏顶 24、搜索框 32 高在返回下 24、分类列表在搜索框下 22；搜索框占位与放大镜', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    final barRect = tester.getRect(find.byKey(const Key('settingsCategoryBar')));

    final backRect = tester.getRect(find.byKey(const Key('settingsBack')));
    expect(backRect.height, AppTokens.topBarControlHeight);
    expect(backRect.top - barRect.top, AppTokens.space6, reason: 'UI-SET-13 返回距栏顶 24');
    expect(backRect.left - barRect.left, AppTokens.sidebarInset);

    // 搜索框量 DecoratedBox（getRect 拿到的外框含 12 margin；.first 是容器的装饰盒）。
    final searchRect = tester.getRect(
      find
          .descendant(
            of: find.byKey(const Key('settingsSearchBox')),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(searchRect.height, AppTokens.topBarControlHeight, reason: 'UI-SET-14 搜索框高 32');
    expect(searchRect.top - backRect.bottom, AppTokens.space6, reason: 'UI-SET-13 搜索框在返回下 24');
    expect(searchRect.width, AppTokens.settingsCategoryBarWidth - 2 * AppTokens.sidebarInset);
    expect(barRect.right - searchRect.right, AppTokens.sidebarInset);
    expect(inRoute('settings', find.text('搜索设置')), findsOneWidget, reason: 'UI-SET-14 占位「搜索设置」');
    final magnifier = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const Key('settingsSearchBox')),
        matching: find.byType(Icon),
      ),
    );
    expect(magnifier.size, 14, reason: 'UI-SET-14 左放大镜');

    final firstItem = tester.getRect(
      find.byKey(const Key('settings-category-appearance')),
    );
    expect(firstItem.top - searchRect.bottom, 22, reason: 'UI-SET-13 分类列表在搜索框下 22');
    await shot(tester, 'settings-06-bar-top');
  });

  testWidgets('UI-SET-14 + UX-SET-11 + AC-SET-10：搜索「导出」出「分类 › 条目」结果，回车切到该分类并清空；内容区定位匹配行', (tester) async {
    await launchApp(tester);
    await openSettings(tester);

    await tester.enterText(find.byKey(const Key('settingsSearchInput')), '导出');
    await settle(tester);
    // 分类列表被换成匹配条目
    expect(find.byKey(const Key('settings-category-appearance')), findsNothing);
    expect(
      find.byKey(const Key('settings-result-settings-row-exportDir')),
      findsOneWidget,
    );
    expect(inRoute('settings', find.text('数据与导出 › 导出目录')), findsOneWidget,
        reason: 'AC-SET-10 列出「数据与导出 › 导出目录」');
    expect(
      inRoute('settings', find.text('数据与导出 › 每日首次启动自动导出')),
      findsOneWidget,
      reason: '标题含「导出」的条目也命中',
    );

    // 回车选中高亮条目（默认第一条：导出目录）
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(find.byKey(const Key('settings-card-dataExport')), findsOneWidget,
        reason: 'UX-SET-11 内容区切到该分类');
    expect(textOf(tester, 'settingsSearchInput'), '', reason: 'UX-SET-11 搜索框清空');
    expect(find.byKey(const Key('settings-category-appearance')), findsOneWidget,
        reason: '清空后分类列表恢复');

    // 匹配行定位：本视口（892 高）内容不超屏，maxScrollExtent = 0，定位是 no-op，
    // 行顶停在自然位置（内容列上留白 64 + 标题 28 + 标题下 24 = 116）。
    final scrollRect = tester.getRect(find.byKey(const Key('settingsScroll')));
    final rowRect = tester.getRect(find.byKey(const Key('settings-row-exportDir')));
    debugPrint(
      'UI-SET-14 定位量值：scroll.top=${scrollRect.top} row.top=${rowRect.top} '
      '偏移=${rowRect.top - scrollRect.top}（小视口下的真实滚动定位由主机侧小窗测试覆盖）',
    );
    expect(rowRect.top - scrollRect.top, 64 + 28 + 24);
    expect(rowRect.top, greaterThanOrEqualTo(scrollRect.top), reason: '匹配行在内容区顶部区域可见');
    await shot(tester, 'settings-07-search-jump');
  });

  testWidgets('UI-SET-14：上下键移动结果高亮，回车选中第二条', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await tester.enterText(find.byKey(const Key('settingsSearchInput')), '导出');
    await settle(tester);
    final colors = routeColors(tester, 'settings');
    expect(
      decoOf(tester, const Key('settings-result-settings-row-exportDir')).color,
      colors.custom['accentSoft'],
      reason: '首条默认高亮',
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(
      decoOf(tester, const Key('settings-result-settings-row-autoExport')).color,
      colors.custom['accentSoft'],
      reason: '下键移动高亮',
    );
    expect(
      decoOf(tester, const Key('settings-result-settings-row-exportDir')).color,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(
      find.byKey(const Key('settings-row-autoExport')),
      findsOneWidget,
      reason: '回车选中的是高亮条目',
    );
    expect(find.byKey(const Key('settings-card-dataExport')), findsOneWidget);
  });

  testWidgets('AC-SET-11 + UI-SET-19：清空搜索词恢复分类列表；无结果显示「没有匹配的设置」且内容区不变', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await tester.enterText(find.byKey(const Key('settingsSearchInput')), '导出');
    await settle(tester);
    expect(find.byKey(const Key('settings-category-appearance')), findsNothing);

    // AC-SET-11：清空恢复完整分类列表（七分类，P5 起含快捷键）
    await tester.enterText(find.byKey(const Key('settingsSearchInput')), '');
    await settle(tester);
    for (final id in ['appearance', 'collect', 'reviewArchive', 'dataExport', 'shortcuts', 'general', 'tags']) {
      expect(find.byKey(Key('settings-category-$id')), findsOneWidget);
    }
    expect(find.text('没有匹配的设置'), findsNothing);

    // UI-SET-19：无匹配文案，内容区保持当前分类
    await tester.enterText(find.byKey(const Key('settingsSearchInput')), '不存在的设置关键词');
    await settle(tester);
    final empty = find.byKey(const Key('settingsSearchEmpty'));
    expect(empty, findsOneWidget);
    final emptyStyle = tester.widget<Text>(empty).style!;
    expect(emptyStyle.fontSize, AppTokens.caption);
    expect(emptyStyle.color, routeColors(tester, 'settings').mutedForeground);
    expect(
      find.byKey(const Key('settings-card-appearance')),
      findsOneWidget,
      reason: 'UI-SET-19 内容区保持当前分类不变',
    );
    await shot(tester, 'settings-08-search-empty');
  });

  testWidgets('AC-SET-2 + UX-SET-4：起算时刻记法：天数间切换不重置；「永不」作废；再开启重新起算', (
    tester,
  ) async {
    await launchApp(tester);
    final db0 = await openDb();
    final t0 = await db0.metaGet(AppDatabase.trashCleanupStartedAtKey);
    await db0.close();
    expect(t0, isNotNull, reason: '启动时周期默认开启（30）且库无起算时刻，启动只记起算');

    await openSettings(tester);
    await openCategory(tester, 'reviewArchive');

    // 30 → 7 → 90：开启状态在天数间切换，起算时刻不重置（settings.md）。
    await pickOption(tester, 'trashCycleDays', '7');
    var db = await openDb();
    expect(await db.metaGet('trashCycleDays'), '7');
    expect(await db.metaGet(AppDatabase.trashCleanupStartedAtKey), t0,
        reason: '改天数不重置起算');
    await db.close();
    await pickOption(tester, 'trashCycleDays', '90');
    db = await openDb();
    expect(await db.metaGet(AppDatabase.trashCleanupStartedAtKey), t0);
    await db.close();

    // 90 → 永不：关闭，起算时刻作废（清空）。
    await pickOption(tester, 'trashCycleDays', '0');
    db = await openDb();
    expect(await db.metaGet('trashCycleDays'), '0');
    expect(await db.metaGet(AppDatabase.trashCleanupStartedAtKey), '',
        reason: '选「永不」= 关闭，起算时刻作废');
    await db.close();

    // 永不 → 7：重新开启，起算时刻重新记（不再等于 t0）。
    await pickOption(tester, 'trashCycleDays', '7');
    db = await openDb();
    final reEnabled = await db.metaGet(AppDatabase.trashCleanupStartedAtKey);
    await db.close();
    expect(reEnabled, isNot(''));
    expect(int.parse(reEnabled!), greaterThan(int.parse(t0!)),
        reason: '再开启时重新起算');
  });

  testWidgets('AC-SET-2：开启已满 30 天启动：进回收站超 30 天的条目物理清除，未超期保留', (
    tester,
  ) async {
    await launchApp(tester);
    final expiredId = await makeTrashProbe('P8清理探针-31天', 31);
    final freshId = await makeTrashProbe('P8清理探针-29天', 29);
    // 前置直写（非用户路径）：「满 N 天」用起算时刻直写控制（隔离库，不用注入时钟）。
    await setCleanupGate('30', 31);

    await launchApp(tester);
    await openTrashAndCheck(tester);
    expect(inList('trashList', 'P8清理探针-31天'), findsNothing);
    expect(inList('trashList', 'P8清理探针-29天'), findsOneWidget);
    final db = await openDb();
    expect(await db.taskItemById(expiredId), isNull, reason: '超 30 天物理清除');
    expect(await db.taskItemById(freshId), isNotNull, reason: '未超期保留');
    final tomb = await db.customSelect(
      "SELECT recordID FROM tombstones WHERE recordType = 'task_item' AND recordID = ?",
      variables: [drift.Variable.withString(expiredId)],
    ).get();
    await db.close();
    expect(tomb, hasLength(1), reason: '物理清除留 tombstone');
    await shot(tester, 'settings-10-cleanup-due');
  });

  testWidgets('AC-SET-2：开启未满 30 天启动不清除（对照）', (tester) async {
    await launchApp(tester);
    final expiredId = await makeTrashProbe('P8清理探针B-31天', 31);
    final freshId = await makeTrashProbe('P8清理探针B-29天', 29);
    await setCleanupGate('30', 1);

    await launchApp(tester);
    await openTrashAndCheck(tester);
    expect(inList('trashList', 'P8清理探针B-31天'), findsOneWidget);
    expect(inList('trashList', 'P8清理探针B-29天'), findsOneWidget);
    final db = await openDb();
    expect(await db.taskItemById(expiredId), isNotNull, reason: '起算未满 30 天不清');
    expect(await db.taskItemById(freshId), isNotNull);
    await db.close();
    await shot(tester, 'settings-11-cleanup-not-due');
  });

  testWidgets('AC-SET-2：关闭（选过「永不」，起算已作废）启动不清除', (tester) async {
    await launchApp(tester);
    final probeId = await makeTrashProbe('P8清理探针C-31天', 31);
    // 关闭态：周期 0，起算时刻已作废（空串）。
    await setCleanupGate('0', null);

    await launchApp(tester);
    await openTrashAndCheck(tester);
    expect(inList('trashList', 'P8清理探针C-31天'), findsOneWidget);
    final db = await openDb();
    expect(await db.taskItemById(probeId), isNotNull);
    await db.close();
  });

  testWidgets('AC-SET-2：「永不」周期下起算时刻残留旧值也不清除（cycle<=0 短路）', (tester) async {
    await launchApp(tester);
    final probeId = await makeTrashProbe('P8清理探针D-31天', 31);
    // 永不态：周期 0，但起算时刻残留（防御：门控先看周期）。
    await setCleanupGate('0', 90);

    await launchApp(tester);
    await openTrashAndCheck(tester);
    expect(inList('trashList', 'P8清理探针D-31天'), findsOneWidget);
    final db = await openDb();
    expect(await db.taskItemById(probeId), isNotNull);
    await db.close();
  });

  // ---- P5 快捷键（docs/ui/windows/settings.md UI-SET-11/12、features AC-SET-7/8）----
  // 真实 OS 注册在集成测试里生效（main.dart enable 单例）；「App 未聚焦时的物理
  // 按键」驱动不了，触发取证用 debugPostWmHotkey（与 OS 同一投递→派发→回调路径），
  // 物理按键留 Release 人工（地图如实登记）。

  testWidgets('UI-SET-11：快捷键分类「快速入口」行：说明、默认组合按钮；已是默认时无「恢复默认」', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'shortcuts');

    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-quickEntryHotkey')),
        matching: find.text('快速入口'),
      ),
      findsOneWidget,
    );
    expect(find.text('在任何应用中按下即可打开收集'), findsOneWidget);
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget,
        reason: '按钮显示当前组合（默认）');
    expect(find.byKey(const Key('hotkeyReset')), findsNothing,
        reason: 'UI-SET-11 已是默认组合时不渲染「恢复默认」');
    await shot(tester, 'settings-10-shortcuts-default');
  });

  testWidgets('AC-SET-7 + UX-SET-10：改绑 Ctrl+Shift+J 立即生效并持久化，OS 层新组合被持、原组合释放；触发回调直达收集；恢复默认', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'shortcuts');

    // 录制 Ctrl+Shift+J（UI-SET-11：按出合法组合立即保存并生效）
    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    expect(find.text('按下新的组合键…'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);

    expect(find.text('Ctrl + Shift + J'), findsOneWidget);
    expect(find.byKey(const Key('hotkeyReset')), findsOneWidget,
        reason: '不再是默认组合后渲染「恢复默认」');
    final db = await openDb();
    expect(await db.metaGet(QuickEntryHotkey.metaKey), 'ctrl+shift+j',
        reason: 'AC-SET-7 组合持久化到 local_meta');
    await db.close();

    // OS 层生效证据：新组合已被 App 持有（第三方注册被拒，无可注销），原组合已释放。
    expect(
      probeRegisterHotkey(hkModControl | hkModShift, 0x4A),
      isFalse,
      reason: 'AC-SET-7 新组合 Ctrl+Shift+J 已被 App 注册（VK_J=0x4A）',
    );
    expect(
      probeRegisterHotkey(hkModControl | hkModAlt, 0x20),
      isTrue,
      reason: 'AC-SET-7 原组合 Ctrl+Alt+Space 已释放（第三方可注册）',
    );
    expect(probeUnregisterHotkey(), isTrue);

    // 改绑后的组合触发回调：直达收集录入并聚焦标题（AC-SET-7 行为半程）。
    expect(QuickEntryHotkey.instance.registered, 'ctrl+shift+j');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape); // 确保不在录制态
    await settle(tester);
    expect(QuickEntryHotkey.instance.debugPostWmHotkey(), isTrue);
    final focused = await waitForForegroundOurs();
    await settle(tester);
    expect(focused, isTrue, reason: '窗口到前台');
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester.widget<ShadInput>(find.byKey(const Key('titleField'))).focusNode!.hasFocus,
      isTrue,
    );
    await shot(tester, 'settings-11-rebound-trigger');

    // 回设置恢复默认；恢复后原组合重新被持、Ctrl+Shift+J 释放。
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    await openCategory(tester, 'shortcuts');
    await tapAndWait(tester, find.byKey(const Key('hotkeyReset')));
    await settle(tester);
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget);
    final db2 = await openDb();
    expect(await db2.metaGet(QuickEntryHotkey.metaKey), 'ctrl+alt+space',
        reason: 'AC-SET-7 重启保持的持久化层：meta 已写回默认');
    await db2.close();
    expect(
      probeRegisterHotkey(hkModControl | hkModShift, 0x4A),
      isTrue,
      reason: '恢复默认后 Ctrl+Shift+J 释放',
    );
    expect(probeUnregisterHotkey(), isTrue);
    await shot(tester, 'settings-12-shortcuts-reset');
  });

  testWidgets('AC-SET-8 + UI-SET-12：被其他应用占用的组合不保存，toast 提示，原组合保持可用（前置：本进程 FFI 占用）', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'shortcuts');

    // 前置：模拟其他应用已注册 Ctrl+Shift+F2（VK_F2=0x71）。
    expect(
      probeRegisterHotkey(hkModControl | hkModShift, 0x71),
      isTrue,
      reason: '前置直写：测试进程占住 Ctrl+Shift+F2',
    );
    addTearDown(probeUnregisterHotkey);

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);

    expect(find.text('快捷键设置失败'), findsOneWidget, reason: 'UI-SET-12 toast');
    expect(find.text('该组合已被占用，请换一个组合'), findsOneWidget);
    final db = await openDb();
    expect(await db.metaGet(QuickEntryHotkey.metaKey), 'ctrl+alt+space',
        reason: 'AC-SET-8 被占用组合不保存，meta 保持上一条改绑还原后的默认');
    await db.close();
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget,
        reason: 'UI-SET-12 原组合保持可用（按钮仍显示）');
    expect(
      QuickEntryHotkey.instance.registered,
      'ctrl+alt+space',
      reason: 'AC-SET-8 原组合仍在 OS 层注册',
    );
    expect(probeUnregisterHotkey(), isTrue);
    await shot(tester, 'settings-13-shortcuts-occupied');
  });

  testWidgets('UI-SET-12：录制不含修饰键的组合出 caption 提示不保存；Esc 退出保持原组合', (tester) async {
    await launchApp(tester);
    await openSettings(tester);
    await openCategory(tester, 'shortcuts');

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await settle(tester);
    expect(find.text('需要至少一个修饰键加一个普通键'), findsOneWidget,
        reason: 'UI-SET-12 caption 灰字提示');
    final db = await openDb();
    expect(await db.metaGet(QuickEntryHotkey.metaKey), 'ctrl+alt+space',
        reason: '不保存（meta 保持默认）');
    await db.close();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('需要至少一个修饰键加一个普通键'), findsNothing, reason: '退出录制后提示消失');
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget, reason: '保持原组合');
    expect(
      QuickEntryHotkey.instance.registered,
      'ctrl+alt+space',
      reason: '录制期间临时注销，Esc 后恢复注册',
    );
  });
}
