import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/app_clock.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// golden 的固定时钟：页面数据与渲染都锚定这一天，与运行日无关。
/// goldens/*.png 基线按 2026-12-02 生成，注入时间必须等于基线生成日，
/// 比对才成立；审核工人重录基线时同步改这一行。
final DateTime goldenNow = DateTime(2026, 12, 2, 12);

/// 测试体开头调用一次：注入固定时钟（数据写库与页面渲染都用它），
/// 测试结束时还原真实时钟。
void useGoldenClock(WidgetTester tester) {
  setAppClockForTest(() => goldenNow);
  addTearDown(() => setAppClockForTest(DateTime.now));
}

/// 从 .dart_tool/package_config.json 解析包的安装目录。
/// 不再按 pub 镜像目录名猜路径：pub.dev、pub.flutter-io.cn 或任意
/// PUB_CACHE 位置都适用（CI 上 18 条 golden 之前全挂在硬编码镜像目录）。
String _packageRoot(String name) {
  final config = File('.dart_tool/package_config.json');
  if (!config.existsSync()) {
    throw StateError(
      '找不到 .dart_tool/package_config.json：先在 app/flutter 下跑 flutter pub get',
    );
  }
  final map = jsonDecode(config.readAsStringSync()) as Map<String, dynamic>;
  for (final package in (map['packages'] as List).cast<Map>()) {
    if (package['name'] == name) {
      final uri = config.uri.resolveUri(Uri.parse(package['rootUri'] as String));
      return _dirPath(uri);
    }
  }
  throw StateError('package_config.json 里没有 $name');
}

String _dirPath(Uri uri) {
  final path = uri.toFilePath(windows: Platform.isWindows);
  return path.endsWith('/') || path.endsWith(r'\')
      ? path.substring(0, path.length - 1)
      : path;
}

/// flutter 安装根：优先 FLUTTER_ROOT；`flutter test` 的 VM 在
/// `<flutterRoot>/bin/cache/dart-sdk/bin/dart.exe`，缺环境变量时由此回推。
String get _flutterRoot {
  final env = Platform.environment['FLUTTER_ROOT'];
  if (env != null) return env;
  return Directory(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.path;
}

/// golden 取证用的真实字体加载。
/// `flutter test` 默认用测试字体渲染所有文字（方块），这里把 pubspec 里声明的
/// 三套字体按同一 family 名注册进来，golden 图里的文字与图标才和真机一致。
/// 必须在 `tester.runAsync` 里调用：FakeAsync 下引擎不会把 FontLoader 的字体
/// 送进光栅化器，截图仍是方块（已实测，见 .audit/ui-refactor/font-probe.png）。
Future<void> loadGoldenFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lucideRoot = _packageRoot('lucide_icons_flutter');
  final flutterRoot = _flutterRoot;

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
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
  await load('packages/lucide_icons_flutter/Lucide', [
    '$lucideRoot/assets/lucide.ttf',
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
