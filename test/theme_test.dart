import 'dart:math' show pow;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/theme.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 设计 token 回归。期望值全部来自 design/pages/ 的 drawio XML
/// （色板：00-总览；字阶 / 圆角 / 开关规格：13-交互状态；深色：12-深色主题）。
/// 任何一处改动都意味着偏离设计稿，需同步改设计稿或在此说明。
void main() {
  /// WCAG 2.1 相对亮度对比度。
  double contrast(Color a, Color b) {
    double lum(Color c) {
      double channel(double v) =>
          v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * channel(c.r) +
          0.7152 * channel(c.g) +
          0.0722 * channel(c.b);
    }

    final la = lum(a);
    final lb = lum(b);
    return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
  }

  group('浅色色板 = 00-总览 色板', () {
    final c = appThemeLight.colorScheme;
    test('主色 / 危险色 / 文字色 / 边框色', () {
      expect(c.primary, const Color(0xFF2B63D9));
      expect(c.destructive, const Color(0xFFD93036));
      expect(c.foreground, const Color(0xFF1C1C1E));
      expect(c.mutedForeground, const Color(0xFF6B6F76));
      expect(c.custom['textFaint'], const Color(0xFF8A8D96));
      expect(c.border, const Color(0xFFE9EAEE));
      expect(c.background, const Color(0xFFFFFFFF));
    });
    test('选中软底与表面色阶', () {
      expect(c.accent, const Color(0xFFEAF1FF));
      expect(c.custom['surfaceLow'], const Color(0xFFF7F7F9));
      expect(c.custom['surfaceHigh'], const Color(0xFFF2F2F6));
    });
    test('语义色：成功 / 等待 / 未来可能会 / 参考资料', () {
      expect(c.custom['success'], const Color(0xFF22803C));
      expect(c.custom['warning'], const Color(0xFF9A6D00));
      expect(c.custom['someday'], const Color(0xFF7A5AF8));
      expect(c.custom['reference'], const Color(0xFF0F8A7D));
    });
  });

  group('深色色板 = 12-深色主题', () {
    final c = appThemeDark.colorScheme;
    test('surface 翻转，accent 提亮至 #4C8DFF', () {
      expect(c.background, const Color(0xFF232529));
      expect(c.custom['surfaceLow'], const Color(0xFF1F2126));
      expect(c.card, const Color(0xFF26282D));
      expect(c.primary, const Color(0xFF4C8DFF));
      expect(c.accent, const Color(0xFF1E2F4D));
      expect(c.foreground, const Color(0xFFE8E9EC));
      expect(c.mutedForeground, const Color(0xFFA6A9AF));
      expect(c.border, const Color(0xFF3A3D44));
      expect(c.destructive, const Color(0xFFE5646A));
    });
    test('扩展角色键在浅深两套里成对存在', () {
      for (final key in appCustomColorKeys) {
        expect(appThemeLight.colorScheme.custom, contains(key));
        expect(appThemeDark.colorScheme.custom, contains(key));
      }
    });
  });

  group('对比度（WCAG 2.1 SC 1.4.3）', () {
    test('浅色正文 ≥ 4.5，主按钮白字 ≥ 4.5，危险按钮白字 ≥ 4.5', () {
      final c = appThemeLight.colorScheme;
      expect(contrast(c.foreground, c.background), greaterThanOrEqualTo(4.5));
      expect(
        contrast(c.mutedForeground, c.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(c.primaryForeground, c.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(c.destructiveForeground, c.destructive),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(c.accentForeground, c.accent), greaterThanOrEqualTo(4.5));
    });
    test('占位 / 时间戳最弱文字 ≥ 3.0（UI 信息，非正文）', () {
      final c = appThemeLight.colorScheme;
      expect(
        contrast(c.custom['textFaint']!, c.background),
        greaterThanOrEqualTo(3.0),
      );
    });
    test('深色正文 ≥ 4.5，主色作为文字 ≥ 4.5，主按钮白字 ≥ 3.0', () {
      final c = appThemeDark.colorScheme;
      expect(contrast(c.foreground, c.background), greaterThanOrEqualTo(4.5));
      expect(
        contrast(c.mutedForeground, c.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(c.primary, c.background), greaterThanOrEqualTo(4.5));
      expect(
        contrast(c.primaryForeground, c.primary),
        greaterThanOrEqualTo(3.0),
      );
    });
  });

  group('字阶 = 13-交互状态（12 / 14 / 18 / 20 / 28）', () {
    final t = appThemeLight.textTheme;
    test('h1 28/600，h2 20/500，h3 18/600，h4 14/600', () {
      expect(t.h1.fontSize, 28);
      expect(t.h1.fontWeight, FontWeight.w600);
      expect(t.h2.fontSize, 20);
      expect(t.h2.fontWeight, FontWeight.w500);
      expect(t.h3.fontSize, 18);
      expect(t.h3.fontWeight, FontWeight.w600);
      expect(t.h4.fontSize, 14);
      expect(t.h4.fontWeight, FontWeight.w600);
    });
    test('p 14/400，small（按钮）14/500，caption 12/400，captionStrong 12/600', () {
      expect(t.p.fontSize, 14);
      expect(t.p.fontWeight, FontWeight.w400);
      expect(t.small.fontSize, 14);
      expect(t.small.fontWeight, FontWeight.w500);
      expect(t.custom['caption']!.fontSize, 12);
      expect(t.custom['caption']!.fontWeight, FontWeight.w400);
      expect(t.custom['captionStrong']!.fontSize, 12);
      expect(t.custom['captionStrong']!.fontWeight, FontWeight.w600);
    });
    test('所有槽位不出现 12 以下字号', () {
      final sizes = [
        t.h1Large,
        t.h1,
        t.h2,
        t.h3,
        t.h4,
        t.p,
        t.lead,
        t.large,
        t.small,
        t.muted,
        ...t.custom.values,
      ].map((s) => s.fontSize);
      expect(sizes.every((s) => s! >= AppTokens.caption), isTrue);
    });
    test('每个槽位都显式带 fontFamily：自定义槽位不套字体就会回落到系统字体', () {
      final styles = [
        t.h1Large,
        t.h1,
        t.h2,
        t.h3,
        t.h4,
        t.p,
        t.lead,
        t.large,
        t.small,
        t.muted,
        ...t.custom.values,
      ];
      expect(
        styles.every((s) => s.fontFamily == 'Noto Sans SC'),
        isTrue,
        reason:
            'slots: ${styles.where((s) => s.fontFamily != 'Noto Sans SC').map((s) => s.fontSize)}',
      );
    });
  });

  group('圆角与尺寸', () {
    test('全局控件圆角 4，卡片 8，对话框 12', () {
      expect(
        appThemeLight.radius,
        const BorderRadius.all(Radius.circular(AppTokens.radiusControl)),
      );
      expect(
        appThemeLight.cardTheme.radius,
        const BorderRadius.all(Radius.circular(AppTokens.radiusContainer)),
      );
      expect(
        appThemeLight.primaryDialogTheme.radius,
        const BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)),
      );
    });
    test('按钮高：常规 32，小 28，图标 32x32', () {
      final s = appThemeLight.buttonSizesTheme;
      expect(s.regular!.height, 32);
      expect(s.sm!.height, 28);
      expect(s.icon!.height, 32);
      expect(s.icon!.width, 32);
    });
    test('开关轨道 38x22，滑块内缩 2', () {
      final sw = appThemeLight.switchTheme;
      expect(sw.width, 38);
      expect(sw.height, 22);
      expect(sw.margin, 2.0);
      expect(sw.checkedTrackColor, appThemeLight.colorScheme.primary);
    });
    test('几何常量与 01-行动 页坐标一致', () {
      expect(AppTokens.titleBarHeight, 40);
      expect(AppTokens.sidebarWidth, 244);
      expect(AppTokens.sidebarCollapsedWidth, 64);
      expect(AppTokens.sidebarItemHeight, 38);
      expect(AppTokens.pagePaddingHorizontal, 32);
      expect(AppTokens.searchFieldWidth, 260);
      expect(AppTokens.filterRowHeight, 28);
      expect(AppTokens.detailPanelWidth, 240);
      expect(AppTokens.breakpointCompact, 1200);
      expect(AppTokens.breakpointMinimal, 900);
    });
  });

  group('全局字体（theme.md 观感契约）', () {
    testWidgets('浅色：ShadTextTheme 与 Material 文本主题均为 Noto Sans SC', (
      tester,
    ) async {
      String? shadFamily;
      String? materialFamily;
      await tester.pumpWidget(
        ShadApp(
          theme: appThemeLight,
          themeMode: ThemeMode.light,
          materialThemeBuilder: (_, theme) => applyAppFont(theme),
          home: Builder(
            builder: (context) {
              shadFamily = ShadTheme.of(context).textTheme.family;
              materialFamily = Theme.of(
                context,
              ).textTheme.bodyMedium?.fontFamily;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(shadFamily, 'Noto Sans SC');
      expect(materialFamily, 'Noto Sans SC');
    });

    testWidgets('深色：ShadApp 按主题取深色 colorScheme，字体不变', (tester) async {
      ShadColorScheme? scheme;
      String? family;
      await tester.pumpWidget(
        ShadApp(
          theme: appThemeLight,
          darkTheme: appThemeDark,
          themeMode: ThemeMode.dark,
          materialThemeBuilder: (_, theme) => applyAppFont(theme),
          home: Builder(
            builder: (context) {
              scheme = ShadTheme.of(context).colorScheme;
              family = ShadTheme.of(context).textTheme.family;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(scheme!.background, const Color(0xFF232529));
      expect(family, 'Noto Sans SC');
    });

    testWidgets('shadcn 组件吃到 token：主按钮 32 高、14 号字、主色底；开关 38x22', (
      tester,
    ) async {
      await tester.pumpWidget(
        ShadApp(
          theme: appThemeLight,
          themeMode: ThemeMode.light,
          materialThemeBuilder: (_, theme) => applyAppFont(theme),
          home: Scaffold(
            body: Column(
              children: [
                ShadButton(child: const Text('新建行动'), onPressed: () {}),
                ShadSwitch(value: true, onChanged: (_) {}),
              ],
            ),
          ),
        ),
      );
      final button = tester.getSize(find.byType(ShadButton));
      expect(button.height, AppTokens.topBarControlHeight);
      final effective = tester
          .widget<DefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('新建行动'),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(effective.fontSize, AppTokens.body);
      final ctx = tester.element(find.byType(ShadButton));
      expect(
        ShadTheme.of(ctx).primaryButtonTheme.backgroundColor,
        appThemeLight.colorScheme.primary,
      );
      final switchSize = tester.getSize(find.byType(ShadSwitch));
      expect(switchSize.width, AppTokens.switchTrackWidth);
      expect(switchSize.height, AppTokens.switchTrackHeight);
    });

    test('A8：primary 按钮悬停 #4072DC、按下 #2557C4（13-交互状态）', () {
      expect(
        appThemeLight.primaryButtonTheme.backgroundColor,
        appThemeLight.colorScheme.primary,
        reason: '常态底色不变',
      );
      expect(
        appThemeLight.primaryButtonTheme.hoverBackgroundColor,
        const Color(0xFF4072DC),
        reason: 'A8 悬停 #4072DC',
      );
      expect(
        appThemeLight.primaryButtonTheme.pressedBackgroundColor,
        const Color(0xFF2557C4),
        reason: 'A8 按下 #2557C4',
      );
    });
  });
}
