import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';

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
    await tester.drag(find.byKey(const Key('searchResults')), const Offset(0, -400));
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
}
