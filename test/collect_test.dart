import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/main.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 对照 features/collect.md 完成判据 1–5 的行为级取证。
/// 判据 6（系统分享接收）按 collect.md 标注「Windows 端待定」跳过。
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    try {
      await db.close();
    } catch (_) {}
  });

  // drift 的 stream 查询缓存持有 grace-period Timer：先卸载整棵 App 切断
  // 壳层侧栏 / 页面的活跃订阅，再把假时钟推过 grace-period 后关库，
  // 否则 close() 在 fake async 下永等（同 full_ui_test 的 closeDb）。
  Future<void> closeDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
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

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('openCapture')));
    await tester.pump();
    expect(find.byKey(const Key('submitCapture')), findsOneWidget);
  }

  testWidgets('判据1+5: 提交标题+描述后列表出现该条目，面板收起（默认连续收集关）', (tester) async {
    await pumpApp(tester);
    await openPanel(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '买牛奶');
    await tester.enterText(find.byKey(const Key('noteField')), '下班顺路');
    await tester.tap(find.byKey(const Key('submitCapture')));
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.byKey(const Key('submitCapture')),
      findsNothing,
      reason: '判据5：默认关，提交后面板收起',
    );
    expect(find.text('买牛奶'), findsOneWidget);
    expect(find.text('下班顺路'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据2: 只填描述不填标题时，提交不可用', (tester) async {
    await pumpApp(tester);
    await openPanel(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '  ');
    await tester.enterText(find.byKey(const Key('noteField')), '只有描述');
    await tester.pump();

    final button = tester.widget<ShadButton>(
      find.byKey(const Key('submitCapture')),
    );
    expect(button.onPressed, isNull, reason: '标题必填未生效');
    await closeDb(tester);
  });

  testWidgets('判据3: 收起面板再打开，未提交的草稿仍在', (tester) async {
    await pumpApp(tester);
    await openPanel(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '草稿标题');
    await tester.enterText(find.byKey(const Key('noteField')), '草稿描述');
    await tester.tap(find.byKey(const Key('collapseCapture')));
    await tester.pump();
    expect(find.byKey(const Key('titleField')), findsNothing);

    await openPanel(tester);

    final title = tester
        .widget<ShadInput>(find.byKey(const Key('titleField')))
        .controller!
        .text;
    final note = tester
        .widget<ShadInput>(find.byKey(const Key('noteField')))
        .controller!
        .text;
    expect(title, '草稿标题');
    expect(note, '草稿描述');
    await closeDb(tester);
  });

  testWidgets('判据4: 连续收集开时提交，面板不收起、字段清空、可继续录入', (tester) async {
    await pumpApp(tester);
    await openPanel(tester);

    await tester.tap(find.byKey(const Key('continuousSwitch')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('titleField')), '第一条');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitCapture')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: '连续收集开，面板不收起',
    );
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .controller!
          .text,
      '',
      reason: '标题已清空',
    );

    await tester.enterText(find.byKey(const Key('titleField')), '第二条');
    await tester.tap(find.byKey(const Key('submitCapture')));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('第一条'), findsOneWidget);
    expect(find.text('第二条'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('连续收集选择持久化：换新 App 实例（同库）开关状态保留', (tester) async {
    await pumpApp(tester);
    await openPanel(tester);
    await tester.tap(find.byKey(const Key('continuousSwitch')));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(
      MonotaskApp(db: db, themeMode: ValueNotifier(ThemeMode.light)),
    );
    await tester.pump();
    await openPanel(tester);

    final sw = tester.widget<ShadSwitch>(
      find.byKey(const Key('continuousSwitch')),
    );
    expect(sw.value, isTrue, reason: '选择应持久化到 local_meta');
    await closeDb(tester);
  });
}
