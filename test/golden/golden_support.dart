import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// golden 取证用的真实字体加载。
/// `flutter test` 默认用测试字体渲染所有文字（方块），这里把 pubspec 里声明的
/// 三套字体按同一 family 名注册进来，golden 图里的文字与图标才和真机一致。
/// 必须在 `tester.runAsync` 里调用：FakeAsync 下引擎不会把 FontLoader 的字体
/// 送进光栅化器，截图仍是方块（已实测，见 .audit/ui-refactor/font-probe.png）。
Future<void> loadGoldenFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pubCache =
      Platform.environment['PUB_CACHE'] ??
      '${Platform.environment['LOCALAPPDATA']}\\Pub\\Cache';
  final lucide = Directory('$pubCache\\hosted\\pub.flutter-io.cn')
      .listSync()
      .whereType<Directory>()
      .where((d) => d.path.contains('lucide_icons_flutter-'))
      .first
      .path;
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? 'D:\\flutter';

  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final p in paths) {
      final f = File(p);
      if (!await f.exists()) {
        throw StateError('golden 字体文件不存在: $p');
      }
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('Noto Sans SC', [
    'assets/fonts/NotoSansSC-Regular.ttf',
    'assets/fonts/NotoSansSC-Medium.ttf',
    'assets/fonts/NotoSansSC-Bold.ttf',
  ]);
  await load('MaterialIcons', [
    '$flutterRoot\\bin\\cache\\artifacts\\material_fonts\\MaterialIcons-Regular.otf',
  ]);
  await load('packages/lucide_icons_flutter/Lucide', [
    '$lucide\\assets\\lucide.ttf',
  ]);
}

const goldenRootKey = Key('golden-root');

/// 把 [child] 包进带主题的 ShadApp，固定成 [size] 的画布，外层 RepaintBoundary 供截图。
Widget goldenHarness({
  required Widget child,
  required bool dark,
  Size size = const Size(1440, 900),
}) {
  return ShadApp(
    theme: dark ? appThemeDark : appThemeLight,
    darkTheme: appThemeDark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    materialThemeBuilder: (_, theme) => applyAppFont(theme),
    home: Center(
      child: SizedBox.fromSize(
        size: size,
        child: RepaintBoundary(key: goldenRootKey, child: child),
      ),
    ),
  );
}

/// 自绘 golden 比对：在 runAsync 里截图（字体已光栅化），与 `test/golden/<path>`
/// 的 PNG 逐字节比对；`flutter test --update-goldens` 时写基线。
/// 不用 matchesGoldenFile：它在 FakeAsync 截图，文字全是方块。
Future<void> expectGolden(WidgetTester tester, String path) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(goldenRootKey),
  );
  late final Uint8List actual;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    actual = bytes!.buffer.asUint8List();
  });
  final file = File('test/golden/$path');
  if (autoUpdateGoldenFiles || !file.existsSync()) {
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(actual);
    return;
  }
  final expected = file.readAsBytesSync();
  if (!_pngEquals(expected, actual)) {
    final failed = File('test/golden/$path.failed.png');
    failed.writeAsBytesSync(actual);
    fail('golden 不一致：$path（实际输出见 ${failed.path}，确认后用 --update-goldens 更新）');
  }
}

/// PNG 字节级比对（同机同字体渲染是确定性的）。解码后逐像素比对更稳，
/// 但 dart:ui 的 Image 在测试里没有同步解码通道，先走字节比对。
bool _pngEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
