import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 全局字体回归（theme.md 观感契约）：shad 文本主题与 Material 文本主题
/// 均须落在 Noto Sans SC（assets/fonts 三字重注册于 pubspec）。
void main() {
  testWidgets('ShadTextTheme 与 Material 文本主题均为 Noto Sans SC', (tester) async {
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
            materialFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(shadFamily, 'Noto Sans SC');
    expect(materialFamily, 'Noto Sans SC');
  });
}
