import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/shell/title_bar.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 标题栏窗口键取证（audit A7）：最大化状态可注入，最大化后显示还原图标。
/// widget 测试无法触发 window_manager 回调，_maximized 经 ValueListenable 注入。
void main() {
  testWidgets('A7：注入 maximized=true 时最大化键显示还原图标（copy），无 square', (
    tester,
  ) async {
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        home: TitleBar(maximized: ValueNotifier<bool>(true)),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('titlebar-maximize')), findsOneWidget);
    expect(find.byIcon(LucideIcons.copy), findsOneWidget, reason: '还原图标');
    expect(find.byIcon(LucideIcons.square), findsNothing);
  });

  testWidgets('A7：注入 maximized=false 时显示最大化图标（square）', (tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        home: TitleBar(maximized: ValueNotifier<bool>(false)),
      ),
    );
    await tester.pump();
    expect(find.byIcon(LucideIcons.square), findsOneWidget);
    expect(find.byIcon(LucideIcons.copy), findsNothing);
  });
}
