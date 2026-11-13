import 'package:flutter/material.dart' show ThemeData;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 品牌主色 rgb(217, 119, 87) = #D97757（暖陶土）。
/// 中性面沿用 shadcn stone 系（orange 预设的底色族），主色族整体覆写。
const brandPrimary = Color(0xFFD97757);

/// 主文字色 rgb(20,20,20)：界面主要文字（标题、条目名等）。
const textPrimaryLight = Color(0xFF141414);

/// 副文字色 rgb(128,128,128)：描述、副标题等次级信息。
const textMutedLight = Color(0xFF808080);

/// 深色主题对称值：主文字近白、副文字中灰。
const textPrimaryDark = Color(0xFFEDEDED);
const textMutedDark = Color(0xFF9A9A9A);

/// 全局应用字体：shad 文本主题与 Material 文本主题共用。
const appFontFamily = 'Noto Sans SC';

/// Material 侧主题套用全局字体（ShadApp.materialThemeBuilder 注入），
/// 覆盖 ShadTextTheme 管不到的输入框等 Material 文本样式。
ThemeData applyAppFont(ThemeData theme) => theme.copyWith(
  textTheme: theme.textTheme.apply(fontFamily: appFontFamily),
);

final appThemeLight = ShadThemeData(
  brightness: Brightness.light,
  colorScheme: const ShadOrangeColorScheme.light(
    primary: brandPrimary,
    primaryForeground: Color(0xFFFAFAF9),
    ring: brandPrimary,
    selection: Color(0x33D97757),
    foreground: textPrimaryLight,
    mutedForeground: textMutedLight,
  ),
  textTheme: ShadTextTheme(family: appFontFamily),
);

final appThemeDark = ShadThemeData(
  brightness: Brightness.dark,
  colorScheme: const ShadOrangeColorScheme.dark(
    primary: brandPrimary,
    ring: brandPrimary,
    selection: Color(0x40D97757),
    foreground: textPrimaryDark,
    mutedForeground: textMutedDark,
  ),
  textTheme: ShadTextTheme(family: appFontFamily),
);
