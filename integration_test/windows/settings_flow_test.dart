// Windows 桌面端设置页取证（verify-monotask-windows 的主驱动面）。
// 判据来源：docs/features/settings.md（AC-SET-n）、docs/ux/settings.md（UX-SET-n）、
// docs/ui/windows/settings.md（UI-SET-n：两栏几何、分类项、卡与行、组标签、色值、文案）。
// 工作包 .trae/prompts/windows-code/03-settings-page.md：PR1 两栏布局 → PR2 返回与搜索
// → PR3 短枚举换下拉。快捷键分类随 P5 落地，本文件不含。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module settings
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/shared/controls.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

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

    // 控件右对齐、垂直居中（外观行的控件是三个选项按钮）
    final controls = find.descendant(
      of: find.byKey(const Key('settings-row-theme')),
      matching: find.byType(TopBarButton),
    );
    expect(controls, findsAtLeastNWidgets(2));
    final lastControlRect = tester.getRect(controls.last);
    expect(lastControlRect.right, rowRect.right - AppTokens.space4, reason: 'UI-SET-17 控件右对齐');
    expect(
      tester.getRect(controls.first).center.dy,
      rowRect.center.dy,
      reason: 'UI-SET-17 控件垂直居中',
    );
    await shot(tester, 'settings-02-appearance');
  });

  testWidgets('UI-SET-17 + UI-SET-3：收集分类：两行 70 高、相邻行 1px divider（首行上方末行下方不画）、开关开启色 accent、说明在标题下方', (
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

    // 开关：开启色 accent（仓库主人 2026-12-07 裁定），默认关、右对齐垂直居中
    final sw = tester.widget<ShadSwitch>(
      find.byKey(const Key('settings-reliefExit')),
    );
    expect(sw.value, isFalse, reason: '减压出口默认关');
    expect(sw.checkedTrackColor, colors.accent, reason: 'UI-SET 开关开启色 accent');
    final swRect = tester.getRect(find.byKey(const Key('settings-reliefExit')));
    expect(swRect.right, row2.right - AppTokens.space4);
    expect(swRect.center.dy, row2.center.dy);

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
    // 实现取 24 + 40 = 64（见报告「需要仓库主人裁定」）。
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
    await tapAndWait(tester, find.byKey(const Key('choice-themeMode-dark')));
    expect(
      ShadTheme.of(tester.element(find.byKey(const Key('titlebar')))).colorScheme.background,
      AppColorsDark.background,
      reason: 'AC-SET-1 全 App 即时变深色',
    );
    final db = await openDb();
    expect(await db.metaGet('themeMode'), 'dark');
    await db.close();
    await tapAndWait(tester, find.byKey(const Key('choice-themeMode-light')));
    expect(
      ShadTheme.of(tester.element(find.byKey(const Key('titlebar')))).colorScheme.background,
      AppColorsLight.background,
    );
    await tapAndWait(tester, find.byKey(const Key('choice-themeMode-system')));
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
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-manual')));
    final db = await openDb();
    expect(await db.metaGet('archiveMode'), 'manual');
    await db.close();
    // 还原默认，不给后续运行留状态
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-auto')));
    final db2 = await openDb();
    expect(await db2.metaGet('archiveMode'), 'auto');
    await db2.close();
  });
}
