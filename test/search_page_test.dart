import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/search/search_page.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 全局搜索取证（10-搜索 / search.md 判据 1-5）：跨收件 / 行动 / 归档命中
/// 且垃圾箱排除、类型筛选、标签筛选（组展开）、点结果进详情无直接操作、
/// 初始态最近搜索与热门标签、无结果范围说明。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> closeDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    try {
      await db.close();
    } catch (_) {}
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);
  }

  Future<void> openSearch(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(
      find.byKey(const Key('search-input-globalSearch')),
      query,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('判据1：跨收件 / 行动 / 归档命中，垃圾箱不出现', (tester) async {
    await db.captureInboxItem(title: '牛奶待判断');
    await db.createItem(kind: Kind.action, title: '牛奶行动');
    final archived = await db.createItem(kind: Kind.action, title: '牛奶归档');
    final ts = TransitionService(db);
    await ts.complete(archived.id);
    await ts.archive(archived.id);
    final trashed = await db.createItem(kind: Kind.someday, title: '牛奶垃圾');
    await ts.trash(trashed.id);

    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, '牛奶');

    expect(find.text('牛奶待判断'), findsOneWidget);
    expect(find.text('牛奶行动'), findsOneWidget);
    expect(find.text('牛奶归档'), findsOneWidget);
    expect(find.text('牛奶垃圾'), findsNothing, reason: '垃圾箱不在搜索范围');
    expect(find.text('收件'), findsWidgets, reason: '分组头存在');
    await closeDb(tester);
  });

  testWidgets('判据2：类型筛选「项目」后结果只剩项目', (tester) async {
    await db.createItem(kind: Kind.action, title: '标高行动');
    final project = await db.createItem(kind: Kind.project, title: '标高项目');
    await db.createItem(
      kind: Kind.action,
      title: '标高子行动',
      parentID: project.id,
    );
    await db.captureInboxItem(title: '标高收件');

    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, '标高');
    // 分组头在前，项目行可能落在视口下方：滚动让 ListView 构建它
    await tester.drag(
      find.byKey(const Key('searchResults')),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(find.text('标高项目'), findsOneWidget);

    await tester.tap(find.byKey(const Key('search-type-project')));
    await settle(tester);
    expect(find.text('标高项目'), findsOneWidget);
    expect(find.text('标高行动'), findsNothing);
    expect(find.text('标高子行动'), findsNothing);
    expect(find.text('标高收件'), findsNothing);
    await closeDb(tester);
  });

  testWidgets('判据3：标签筛选后结果全部挂该标签（含经项目继承的子行动）', (tester) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    final deep = await tagSvc.createTag(name: '深排', parentID: work.id);

    final taggedProject = await db.createItem(
      kind: Kind.project,
      title: '家中装修项目',
    );
    await tagSvc.attachTags(taggedProject.id, [home.id]);
    await db.createItem(
      kind: Kind.action,
      title: '装修采购清单',
      parentID: taggedProject.id,
    );
    final other = await db.createItem(kind: Kind.action, title: '装修其他行动');
    await tagSvc.attachTags(other.id, [deep.id]);
    await db.createItem(kind: Kind.action, title: '装修无标签行动');

    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, '装修');

    // 组筛选 = 组 ∪ 子标签（tags.md 判据 3/4 同规则）：挂 #深排 的命中，
    // 完全没标签的被滤掉
    await tester.tap(find.byKey(Key('searchTagFilter-${work.id}')));
    await tester.pumpAndSettle();
    expect(find.text('装修其他行动'), findsOneWidget, reason: '挂组子标签命中');
    expect(find.text('装修无标签行动'), findsNothing);
    await tester.tap(find.byKey(const Key('searchTagFilter-all')));
    await tester.pumpAndSettle();
    expect(find.text('装修无标签行动'), findsOneWidget);

    // 挂 #在家中 的项目与其子行动（viaParent）命中
    await tester.tap(find.byKey(Key('searchTagFilter-${home.id}')));
    await tester.pumpAndSettle();
    expect(find.text('家中装修项目'), findsOneWidget);
    expect(find.text('装修采购清单'), findsOneWidget, reason: '子行动经项目继承标签');
    expect(find.text('装修其他行动'), findsNothing);
    await closeDb(tester);
  });

  testWidgets('判据4：点结果进详情，结果行无直接操作', (tester) async {
    final item = await db.createItem(kind: Kind.action, title: '牛奶行动');
    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, '牛奶');

    expect(find.byKey(const Key('detail-panel')), findsNothing);
    await tester.tap(find.byKey(Key('search-result-${item.id}')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    // 结果列表里没有完成 / 删除按钮（详情页操作不进结果行）
    expect(
      find.descendant(
        of: find.byKey(const Key('searchResults')),
        matching: find.text('完成'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('searchResults')),
        matching: find.text('删除'),
      ),
      findsNothing,
    );
    await closeDb(tester);
  });

  testWidgets('初始态：最近搜索与热门标签；再次进入保留最近搜索', (tester) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    await tagSvc.createTag(name: '深排', parentID: work.id);

    await pumpApp(tester);
    await openSearch(tester);
    expect(find.text('最近搜索'), findsNothing, reason: '还没有搜索记录');
    expect(find.text('热门标签'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Key('hot-tag-${home.id}')),
        matching: find.text('#在家中'),
      ),
      findsOneWidget,
    );

    await search(tester, '标高');
    expect(find.text('最近搜索'), findsNothing, reason: '结果视图无初始态');
    // 清空关键词回到初始态：最近搜索来自 local_meta（重挂 App 后 Ctrl+F
    // 受测试焦点恢复限制不稳定，改用同会话验证 + meta 断言）
    await search(tester, '');
    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.byKey(const Key('recent-search-标高')), findsOneWidget);
    expect(find.text('热门标签'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Key('hot-tag-${home.id}')),
        matching: find.text('#在家中'),
      ),
      findsOneWidget,
    );
    expect(await db.metaGet('recentSearches'), '["标高"]');
    await closeDb(tester);
  });

  testWidgets('无结果：范围说明与更换关键词引导（10-无结果）', (tester) async {
    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, 'xyz abc');
    expect(find.text('没有找到「xyz abc」的相关内容'), findsOneWidget);
    expect(find.text('搜索范围：行动 / 项目 / 收件 / 沉淀 / 归档（不含垃圾箱）'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('#87：热门标签 Future 在页面销毁后返回，不抛 setState-after-dispose', (
    tester,
  ) async {
    // 本用例自建门控库；先关掉 setUp 的库，避免 drift 多实例警告。
    await db.close();
    final gate = _Gate();
    final gatedDb = AppDatabase(NativeDatabase.memory().interceptWith(gate));
    final tag = await TagService(gatedDb).createTag(name: '在家中');

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        home: SearchPage(db: gatedDb, onOpenDetail: (_) {}),
      ),
    );
    await settle(tester);
    expect(find.byKey(Key('hot-tag-${tag.id}')), findsOneWidget);

    // 关门：filterTagIDs 的 tagById 查询已执行，结果被门拦住，Future 挂起。
    gate.completer = Completer<void>();
    await tester.tap(find.byKey(Key('hot-tag-${tag.id}')));
    await settle(tester);

    // Future 未返回时移除页面，dispose 先于 await 续体。
    await tester.pumpWidget(const SizedBox.shrink());

    // 放行 Future：改前 setState-after-dispose 抛 FlutterError，改后无事。
    gate.completer!.complete();
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    // 关库纪律同 closeDb：先 pump 一天清掉 drift 流移除计时器，FakeAsync
    // 下计时器不自行前进，直接 close 会死等。
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await gatedDb.close();
  });

  testWidgets('build 纪律：搜索结果 200 条时列表惰性构建，只建可见行（issue #88）', (tester) async {
    final ids = <String>[];
    for (var i = 0; i < 200; i++) {
      final item = await db.createItem(kind: Kind.action, title: '牛奶行动$i');
      ids.add(item.id);
    }
    await pumpApp(tester);
    await openSearch(tester);
    await search(tester, '牛奶');

    // children: 版本在 build() 时全量构造全部行 widget
    //（SliverChildListDelegate.children），SliverList 只挂载可见 Element，
    // 行数区分不了构建方式；惰性构建的可观察保证是 builder delegate。
    final list = tester.widget<ListView>(
      find.byKey(const Key('searchResults')),
    );
    expect(
      list.childrenDelegate,
      isA<SliverChildBuilderDelegate>(),
      reason: 'ListView.builder 按需构造行，build() 不再全量构造 ${ids.length} 行',
    );
    final builtRows = tester
        .widgetList(
          find.byWidgetPredicate((w) {
            final key = w.key;
            return key is ValueKey<String> &&
                key.value.startsWith('search-result-');
          }),
        )
        .length;
    expect(builtRows, lessThan(100), reason: '未滚动时只有可见行挂载');
    await closeDb(tester);
  });
}

/// 门控 executor（#87 时序构造）：completer 非空时，runSelect 在底层查询
/// 完成后先挂起，等 completer 放行才交回结果，让页面 await 的 Future
/// 在测试里可控。
class _Gate extends QueryInterceptor {
  Completer<void>? completer;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    final c = completer;
    if (c != null && !c.isCompleted) await c.future;
    return rows;
  }
}
