// 安卓端真机取证 harness（verify-monotask-android 技能的主驱动面）。
// 与 test/ 下的 widget 测试不同：这里驱动的是真实 main() 起的完整 App——
// 真实文件库（getApplicationSupportDirectory）、真实种子、真实安卓平台链路。
// 驱动句柄与 widget 测试共用同一套稳定 Key（见 .trae/skills/verify-monotask-android/features/README.md）。
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:monotask/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // fullyLive：帧按真实时间推进，pump 不等待引擎 vsync 回调——
  // 模拟器上 pumpAndSettle 会死等永不 settle 的帧调度（实测挂死教训）。
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('收集-1 安卓真机：输入标题提交后收件箱立即可见', (tester) async {
    // 启动真实 App（真实文件库 + 空库自动种子）。
    await app.main([]);
    // 有界等待库开 + 种子 + 首帧（不用 pumpAndSettle，理由见上）。
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));

    // 默认落点是收集页（nav-item-2），收集面板入口在。
    expect(find.byKey(const Key('openCapture')), findsOneWidget);

    // 打开收集面板，输入标题，提交。
    await tester.tap(find.byKey(const Key('openCapture')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('titleField')), '安卓验证-收集一条');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('submitCapture')));
    await tester.pump(const Duration(milliseconds: 300));

    // 可见终态：收件箱列表出现新条目（种子预置 3 条不含此标题）。
    expect(
      find.descendant(
        of: find.byKey(const Key('inboxList')),
        matching: find.text('安卓验证-收集一条'),
      ),
      findsOneWidget,
      reason: '收集判据：提交后条目应出现在收件箱列表（安卓真机）',
    );

    await binding.convertFlutterSurfaceToImage();
    await binding.takeScreenshot('collect-flow');
  },
      // 不带 --db= 的 app.main([]) 会打开默认库：Windows 上那是用户真实库，所以非安卓平台跳过。
      // Windows 端取证走 integration_test/windows/（verify-monotask-windows）。
      skip: !Platform.isAndroid);
}
