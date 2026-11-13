import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/main.dart';

/// 壳层结构回归：
/// - 自绘标题栏占满全窗口宽，窗口控制三键在顶栏右侧（不挤在侧栏顶部）；
/// - 侧栏折叠为纯图标（64px）后，标题栏与三键原样保留，折叠开关可往返。
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  Future<void> closeDb() async {
    try {
      await db.close();
    } catch (_) {}
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MonotaskApp(db: db, themeMode: ValueNotifier(ThemeMode.light)),
    );
    await tester.pump();
  }

  testWidgets('窗口控制三键位于全宽顶栏右侧，不落在侧栏宽度内', (tester) async {
    await pumpApp(tester);

    // 顶栏占满窗口宽（默认测试面 800 逻辑像素）。
    final titlebarRect = tester.getRect(find.byKey(const Key('titlebar')));
    expect(titlebarRect.width, 800, reason: '标题栏应为全窗口宽');
    expect(titlebarRect.top, 0, reason: '标题栏应贴窗口顶');

    // 三键都在侧栏（展开 220px）右边界之外，靠窗口右缘排布。
    final minimizeLeft = tester.getRect(find.byKey(const Key('titlebar-minimize'))).left;
    final closeRect = tester.getRect(find.byKey(const Key('titlebar-close')));
    expect(minimizeLeft, greaterThan(220), reason: '窗口键不应缩在侧栏顶部');
    expect(closeRect.right, closeTo(800, 1.0), reason: '关闭键应贴窗口右缘');

    await closeDb();
  });

  testWidgets('侧栏折叠为纯图标后，标题栏与窗口键原样保留；可再展开', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('titlebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    // 折叠态：侧栏纯图标（标签文本不渲染），宽度收窄。
    final railRect = tester.getRect(find.byKey(const Key('nav-rail')));
    expect(railRect.width, 64, reason: '折叠态侧栏应为 64px 纯图标');
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('行动'),
      ),
      findsNothing,
      reason: '折叠态不渲染导航标签文本',
    );

    // 核心回归点：折叠只影响侧栏，标题栏与窗口键不受影响。
    expect(find.byKey(const Key('titlebar-collapse')), findsOneWidget);
    expect(find.byKey(const Key('titlebar-minimize')), findsOneWidget);
    expect(find.byKey(const Key('titlebar-maximize')), findsOneWidget);
    expect(find.byKey(const Key('titlebar-close')), findsOneWidget);

    // 再点还原展开。
    await tester.tap(find.byKey(const Key('titlebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('行动'),
      ),
      findsOneWidget,
    );

    await closeDb();
  });
}
