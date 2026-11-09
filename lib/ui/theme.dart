import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 品牌主色 rgb(217, 119, 87) = #D97757（暖陶土）。
/// 中性面沿用 shadcn stone 系（orange 预设的底色族），主色族整体覆写。
const brandPrimary = Color(0xFFD97757);

final appThemeLight = ShadThemeData(
  brightness: Brightness.light,
  colorScheme: const ShadOrangeColorScheme.light(
    primary: brandPrimary,
    primaryForeground: Color(0xFFFAFAF9),
    ring: brandPrimary,
    selection: Color(0x33D97757),
  ),
);

final appThemeDark = ShadThemeData(
  brightness: Brightness.dark,
  colorScheme: const ShadOrangeColorScheme.dark(
    primary: brandPrimary,
    ring: brandPrimary,
    selection: Color(0x40D97757),
  ),
);
