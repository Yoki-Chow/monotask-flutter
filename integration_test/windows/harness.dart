// Windows 桌面端 integration test 公共装配（integration_test/windows/ 各测试共用）。
// 真实时钟、真实窗口、真实磁盘库（--db= 隔离库），与主机侧 widget 测试的假时钟不同：
// 禁止 pumpAndSettle，等待一律有界。
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/main.dart' as app;
import 'package:shadcn_ui/shadcn_ui.dart' show ShadColorScheme, ShadTheme;

/// 初始化 binding。测试文件 main() 开头调用一次。
IntegrationTestWidgetsFlutterBinding windowsBinding() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // fullyLive：帧按真实时间推进；pumpAndSettle 会死等永不 settle 的帧调度，禁用。
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  // 副作用断言要二开同一个库文件（独立 executor），drift 的多实例告警在这里是误报。
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return binding;
}

/// 本次运行的隔离库路径（环境变量 MONOTASK_VERIFY_DB）。
/// 未设置时直接失败：Windows 端验证不允许无 --db 启动，那会打开用户真实库。
String verifyDbPath() {
  final path = Platform.environment['MONOTASK_VERIFY_DB'];
  if (path == null || path.isEmpty) {
    fail('MONOTASK_VERIFY_DB 未设置：拒绝启动（无 --db 时 App 会打开用户真实库）');
  }
  return path;
}

/// 证据目录（环境变量 MONOTASK_VERIFY_EVIDENCE）。
Directory evidenceDir() => Directory(
  Platform.environment['MONOTASK_VERIFY_EVIDENCE'] ??
      '${Directory.systemTemp.path}${Platform.pathSeparator}monotask-verify',
);

/// 起真实 App：真实 main() + `--db=` 隔离库，等到首帧之后的可用状态。
/// 每个 testWidgets 开头调用一次：框架在每个测试结束后重置 widget 树（实测第二个测试里
/// 全部 finder 落空），隔离库文件保留，库里的状态跨测试延续。
FocusNode? _shellFocus;

Future<void> launchApp(WidgetTester tester) async {
  // 启动期的库读取偶发撞上上一条测试没写完的事务（SQLITE_BUSY，2026-12-06 实机复现）。
  // main() 在 runApp 之前只做窗口初始化与库读写，重试安全。
  for (var attempt = 1; ; attempt++) {
    try {
      await app.main(['--db=${verifyDbPath()}']);
      break;
    } catch (e) {
      if (attempt >= 3 || !e.toString().contains('database is locked')) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }
  await settle(tester);
  // 启动时焦点在 App 壳层子树内，记下它，供 refocusShell 用。
  _shellFocus = FocusManager.instance.primaryFocus;
}

/// 把焦点放回 App 壳层子树，发快捷键前调用。
/// 持有焦点的控件被销毁后（提交后收集面板收起、离开搜索页、切路由），primaryFocus 落到
/// 路由的 FocusScope，它在 CallbackShortcuts 之外，之后所有快捷键都不触发，直到用户再点进
/// 一个输入框。这里等价于「用户点了一下能拿焦点的常驻控件」，不是用户路径的替代：
/// 要取证「自然状态下快捷键是否可用」，不要调用它。
Future<void> refocusShell(WidgetTester tester) async {
  final node = _shellFocus;
  if (node == null || !node.canRequestFocus) {
    fail('壳层焦点节点不可用：先在本测试开头调用 launchApp');
  }
  node.requestFocus();
  await tester.pump();
}

/// 两拍：等一帧 + 流发射后的重绘。流驱动视图（切页、进盒子、开详情）断言前调用。
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}

/// 点一下再等 [wait]（默认盖过 200ms 级过渡动画）。
/// 点之前先 pump 一帧：界面状态依赖上一条输入（onChanged → setState）时，按钮可用性才已更新。
Future<void> tapAndWait(
  WidgetTester tester,
  Finder finder, [
  Duration wait = const Duration(milliseconds: 300),
]) async {
  await tester.pump();
  await tester.tap(finder);
  await tester.pump(wait);
}

/// 有界等待：每拍 100ms，直到 [finder] 命中；超过 [timeout] 失败并点名等的是什么。
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
  String? reason,
}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
    if (DateTime.now().isAfter(end)) {
      fail('等待超时（${timeout.inSeconds}s）：$finder${reason == null ? '' : '；$reason'}');
    }
  }
}

/// 有界等待控件消失（详情面板收起、列表被空态替换）。写库慢时固定等 300ms 会误判。
Future<void> waitUntilGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
  String? reason,
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isNotEmpty) {
    await tester.pump(const Duration(milliseconds: 100));
    if (DateTime.now().isAfter(end)) {
      fail('等待消失超时（${timeout.inSeconds}s）：$finder${reason == null ? '' : '；$reason'}');
    }
  }
}

/// 列表 Key 的 descendant 内按文案定位（断言条目出现 / 消失一律限定列表范围）。
Finder inList(String listKey, String text) => find.descendant(
  of: find.byKey(Key(listKey)),
  matching: find.text(text),
);

/// 路由根 `route-<name>` 内定位。侧栏也渲染视图名与标签名，按文案断言页内控件时限定它。
Finder inRoute(String route, Finder finder) => find.descendant(
  of: find.byKey(Key('route-$route')),
  matching: finder,
);

/// 路由根处的 ShadColorScheme：UI 色值断言读它（面板底、描边、悬停底等）。
ShadColorScheme routeColors(WidgetTester tester, String route) => ShadTheme.of(
  tester.element(find.byKey(Key('route-$route'))),
).colorScheme;

/// 二开隔离库做一次性查询（taskItemById / searchItems / metaGet），用完 close。
/// 禁止 watch 流式断言：取消订阅后任何 pump 永久卡死。
/// 实测（2026-12-06）：App 的写入还没结束时直接二开会撞 SQLITE_BUSY；打开失败的连接不关
/// 会泄漏。这里给第二个连接设 busy_timeout，失败先关再重试，三次都失败才判失败。
Future<AppDatabase> openDb() async {
  final file = File(verifyDbPath());
  Object? lastError;
  for (var attempt = 1; attempt <= 3; attempt++) {
    final db = AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (sqlite) => sqlite.execute('PRAGMA busy_timeout = 5000'),
      ),
    );
    try {
      await db.ensureReady();
      return db;
    } catch (e) {
      await db.close().catchError((_) {});
      lastError = e;
      if (attempt < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }
  fail('二开隔离库失败（已重试 3 次）：$lastError');
}

/// 输入框当前文本。Key 挂在外层输入组件（如 ShadInput）上，取它内部的 EditableText。
String textOf(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(EditableText),
      ),
    )
    .controller.text;

/// 截图落证据目录。Windows 引擎没有实现 integration_test 的原生 captureScreenshot
/// 通道（MissingPluginException），改用根 RepaintBoundary 转 PNG：覆盖整个 Flutter 视图
/// （含自绘标题栏），不含系统窗口边框。
Future<void> shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  final image = await boundary.toImage(pixelRatio: 1);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(
      '${evidenceDir().path}${Platform.pathSeparator}$name.png',
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  } finally {
    image.dispose();
  }
}
