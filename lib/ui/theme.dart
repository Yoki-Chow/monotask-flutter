import 'package:flutter/material.dart' show ThemeData;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'tokens.dart';

/// 全局应用字体：shad 文本主题与 Material 文本主题共用（assets/fonts 三字重注册于 pubspec）。
const appFontFamily = 'Noto Sans SC';

/// Material 侧主题套用全局字体（ShadApp.materialThemeBuilder 注入），
/// 覆盖 ShadTextTheme 管不到的输入框等 Material 文本样式。
ThemeData applyAppFont(ThemeData theme) => theme.copyWith(
  textTheme: theme.textTheme.apply(fontFamily: appFontFamily),
);

/// 文本主题：把设计字阶（12 / 14 / 18 / 20 / 28）映射到 shadcn 的语义槽位，
/// 让 ShadButton（small）、ShadBadge、ShadDialog 标题等组件默认吃到设计值。
/// 颜色由组件自己从 colorScheme 取，这里只定字号 / 字重 / 行高 / 字体。
ShadTextTheme _buildTextTheme() => ShadTextTheme(
  family: appFontFamily,
  h1Large: const TextStyle(
    fontSize: AppTokens.title,
    fontWeight: FontWeight.w600,
    height: AppTokens.titleHeight / AppTokens.title,
    decoration: TextDecoration.none,
  ),
  // 页面标题（01-行动 318,100 fs=28 粗体）。
  h1: const TextStyle(
    fontSize: AppTokens.title,
    fontWeight: FontWeight.w600,
    height: AppTokens.titleHeight / AppTokens.title,
    decoration: TextDecoration.none,
  ),
  // 卡片标题（03-判断 340,188 fs=20 常规）。
  h2: const TextStyle(
    fontSize: AppTokens.subtitle,
    fontWeight: FontWeight.w500,
    height: AppTokens.subtitleHeight / AppTokens.subtitle,
    decoration: TextDecoration.none,
  ),
  // 分区标题（07-判断引导 340,324 fs=18 粗体）。
  h3: const TextStyle(
    fontSize: AppTokens.subtitleLarge,
    fontWeight: FontWeight.w600,
    height: AppTokens.subtitleLargeHeight / AppTokens.subtitleLarge,
    decoration: TextDecoration.none,
  ),
  // 正文加粗（列表分组头「今天 · 11月21日 周六」fs=14 粗体）。
  h4: const TextStyle(
    fontSize: AppTokens.body,
    fontWeight: FontWeight.w600,
    height: AppTokens.bodyHeight / AppTokens.body,
    decoration: TextDecoration.none,
  ),
  // 正文（任务标题 fs=14）。
  p: const TextStyle(
    fontSize: AppTokens.body,
    fontWeight: FontWeight.w400,
    height: AppTokens.bodyHeight / AppTokens.body,
    decoration: TextDecoration.none,
  ),
  lead: const TextStyle(
    fontSize: AppTokens.subtitleLarge,
    fontWeight: FontWeight.w400,
    height: AppTokens.subtitleLargeHeight / AppTokens.subtitleLarge,
    decoration: TextDecoration.none,
  ),
  large: const TextStyle(
    fontSize: AppTokens.subtitleLarge,
    fontWeight: FontWeight.w600,
    height: AppTokens.subtitleLargeHeight / AppTokens.subtitleLarge,
    decoration: TextDecoration.none,
  ),
  // 按钮文字（ShadButton 默认槽位；设计控件标签 12.5 → 14，字重 500）。
  small: const TextStyle(
    fontSize: AppTokens.body,
    fontWeight: FontWeight.w500,
    height: AppTokens.bodyHeight / AppTokens.body,
    decoration: TextDecoration.none,
  ),
  // 次级正文（判断卡说明 fs=14 #6B6F76）。
  muted: const TextStyle(
    fontSize: AppTokens.body,
    fontWeight: FontWeight.w400,
    height: AppTokens.bodyHeight / AppTokens.body,
    decoration: TextDecoration.none,
  ),
  custom: {
    // 说明文字 / 时间戳 / 标签 chip（fs=12）。
    'caption': const TextStyle(
      fontSize: AppTokens.caption,
      fontWeight: FontWeight.w400,
      height: AppTokens.captionHeight / AppTokens.caption,
      decoration: TextDecoration.none,
    ),
    // 侧栏分区说明「清单视图」「标签 · 两级分组」（fs=12 粗体）。
    'captionStrong': const TextStyle(
      fontSize: AppTokens.caption,
      fontWeight: FontWeight.w600,
      height: AppTokens.captionHeight / AppTokens.caption,
      decoration: TextDecoration.none,
    ),
  },
);

/// 按钮尺寸：常规 32（顶栏控件高 32）、小 28（筛选 tab 28）、大 36、图标 32。
ShadButtonSizesTheme _buildButtonSizes() => const ShadButtonSizesTheme(
  regular: ShadButtonSizeTheme(
    height: AppTokens.topBarControlHeight,
    padding: EdgeInsets.symmetric(horizontal: AppTokens.space3),
  ),
  sm: ShadButtonSizeTheme(
    height: AppTokens.filterRowHeight,
    padding: EdgeInsets.symmetric(horizontal: AppTokens.space2),
  ),
  lg: ShadButtonSizeTheme(
    height: 36,
    padding: EdgeInsets.symmetric(horizontal: AppTokens.space4),
  ),
  icon: ShadButtonSizeTheme(
    height: 32,
    width: 32,
    padding: EdgeInsets.zero,
  ),
);

/// 开关：轨道 38x22 全圆角，滑块 18，四周内缩 2（13-交互状态）。
ShadSwitchTheme _buildSwitchTheme(ShadColorScheme colors) => ShadSwitchTheme(
  width: AppTokens.switchTrackWidth,
  height: AppTokens.switchTrackHeight,
  margin: (AppTokens.switchTrackHeight - AppTokens.switchThumbSize) / 2,
  thumbColor: colors.background,
  uncheckedTrackColor: colors.input,
  checkedTrackColor: colors.primary,
);

ShadThemeData _buildTheme({
  required Brightness brightness,
  required ShadColorScheme colorScheme,
}) => ShadThemeData(
  brightness: brightness,
  colorScheme: colorScheme,
  textTheme: _buildTextTheme(),
  // 控件圆角 4；容器 / 浮层圆角由各组件主题单独覆盖为 8 / 12。
  radius: const BorderRadius.all(Radius.circular(AppTokens.radiusControl)),
  buttonSizesTheme: _buildButtonSizes(),
  switchTheme: _buildSwitchTheme(colorScheme),
  cardTheme: const ShadCardTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusContainer)),
  ),
  primaryDialogTheme: const ShadDialogTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)),
  ),
  alertDialogTheme: const ShadDialogTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)),
  ),
  sheetTheme: const ShadSheetTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusOverlay)),
  ),
  primaryToastTheme: const ShadToastTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusContainer)),
  ),
  destructiveToastTheme: const ShadToastTheme(
    radius: BorderRadius.all(Radius.circular(AppTokens.radiusContainer)),
  ),
);

/// 浅色主题（色板：AppColorsLight）。
final appThemeLight = _buildTheme(
  brightness: Brightness.light,
  colorScheme: const ShadColorScheme(
    background: AppColorsLight.background,
    foreground: AppColorsLight.foreground,
    card: AppColorsLight.card,
    cardForeground: AppColorsLight.foreground,
    popover: AppColorsLight.popover,
    popoverForeground: AppColorsLight.foreground,
    primary: AppColorsLight.primary,
    primaryForeground: AppColorsLight.primaryForeground,
    secondary: AppColorsLight.secondary,
    secondaryForeground: AppColorsLight.secondaryForeground,
    muted: AppColorsLight.muted,
    mutedForeground: AppColorsLight.mutedForeground,
    accent: AppColorsLight.accent,
    accentForeground: AppColorsLight.accentForeground,
    destructive: AppColorsLight.destructive,
    destructiveForeground: AppColorsLight.destructiveForeground,
    border: AppColorsLight.border,
    input: AppColorsLight.input,
    ring: AppColorsLight.ring,
    selection: AppColorsLight.selection,
    custom: {
      'surfaceLow': AppColorsLight.surfaceLow,
      'surfaceHigh': AppColorsLight.surfaceHigh,
      'divider': AppColorsLight.divider,
      'borderStrong': AppColorsLight.borderStrong,
      'textFaint': AppColorsLight.textFaint,
      'accentSoft': AppColorsLight.accentSoft,
      'accentBorder': AppColorsLight.accentBorder,
      'dangerSoft': AppColorsLight.dangerSoft,
      'dangerText': AppColorsLight.dangerText,
      'success': AppColorsLight.success,
      'successSoft': AppColorsLight.successSoft,
      'warning': AppColorsLight.warning,
      'someday': AppColorsLight.someday,
      'somedaySoft': AppColorsLight.somedaySoft,
      'reference': AppColorsLight.reference,
    },
  ),
);

/// 深色主题（色板：AppColorsDark，surface 翻转，accent 提亮）。
final appThemeDark = _buildTheme(
  brightness: Brightness.dark,
  colorScheme: const ShadColorScheme(
    background: AppColorsDark.background,
    foreground: AppColorsDark.foreground,
    card: AppColorsDark.card,
    cardForeground: AppColorsDark.foreground,
    popover: AppColorsDark.popover,
    popoverForeground: AppColorsDark.foreground,
    primary: AppColorsDark.primary,
    primaryForeground: AppColorsDark.primaryForeground,
    secondary: AppColorsDark.secondary,
    secondaryForeground: AppColorsDark.secondaryForeground,
    muted: AppColorsDark.muted,
    mutedForeground: AppColorsDark.mutedForeground,
    accent: AppColorsDark.accent,
    accentForeground: AppColorsDark.accentForeground,
    destructive: AppColorsDark.destructive,
    destructiveForeground: AppColorsDark.destructiveForeground,
    border: AppColorsDark.border,
    input: AppColorsDark.input,
    ring: AppColorsDark.ring,
    selection: AppColorsDark.selection,
    custom: {
      'surfaceLow': AppColorsDark.surfaceLow,
      'surfaceHigh': AppColorsDark.surfaceHigh,
      'divider': AppColorsDark.divider,
      'borderStrong': AppColorsDark.borderStrong,
      'textFaint': AppColorsDark.textFaint,
      'accentSoft': AppColorsDark.accentSoft,
      'accentBorder': AppColorsDark.accentBorder,
      'dangerSoft': AppColorsDark.dangerSoft,
      'dangerText': AppColorsDark.dangerText,
      'success': AppColorsDark.success,
      'successSoft': AppColorsDark.successSoft,
      'warning': AppColorsDark.warning,
      'someday': AppColorsDark.someday,
      'somedaySoft': AppColorsDark.somedaySoft,
      'reference': AppColorsDark.reference,
    },
  ),
);
