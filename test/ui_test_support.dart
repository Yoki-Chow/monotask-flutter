import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/main.dart';

/// UI 测试公共装配（full_ui_test 与各页测试共用）。

/// 流 / FutureBuilder 切流的第一帧没有数据（渲染成空态或骨架），drift 发射后的重绘、
/// FutureBuilder 拿到数据后的再重绘各需要再过一帧：可见断言前统一 settle（三帧）。
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  await tester.pump();
}

/// 设计稿基准画布 1440x900：侧栏展开、详情面板可用（≤1200 会自动折叠并收起详情）。
Future<void> pumpAppUi(
  WidgetTester tester, {
  required AppDatabase db,
  required ValueNotifier<ThemeMode> themeMode,
  double width = 1440,
  double height = 900,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
  await settle(tester);
}

/// 点侧栏入口：行动 nav-item-0 / 项目 nav-item-1 / 收集 nav-item-2 /
/// 设置 nav-item-3，以及「沉淀」分区五项 nav-someday / nav-reference /
/// nav-archive / nav-trash / nav-review（2026-12-07 侧栏改版，UI-SHELL-2）。
Future<void> go(WidgetTester tester, String label) async {
  final key = switch (label) {
    '行动' => 'nav-item-0',
    '项目' => 'nav-item-1',
    '收集' => 'nav-item-2',
    '设置' => 'nav-item-3',
    '未来可能会' => 'nav-someday',
    '参考资料' => 'nav-reference',
    '归档' => 'nav-archive',
    '回收站' => 'nav-trash',
    '回顾' => 'nav-review',
    _ => 'nav-item-3',
  };
  await tester.tap(find.byKey(Key(key)));
  await settle(tester);
}

/// 侧栏也渲染标签名（#组 / 子标签），页面内按文字定位时限定在路由根节点下。
Finder inRoute(String route, Finder finder) =>
    find.descendant(of: find.byKey(Key('route-$route')), matching: finder);

/// 测试体收尾：先卸载整棵 App（切断 drift stream 的活跃订阅，否则
/// 写库后的再订阅会让 close() 在 fake async 下等一个永不到达的时刻），
/// 再把假时钟推过 drift stream 缓存的 grace-period 后关库。
/// 注意：DB 侧断言一律用一次性查询（taskItemById / searchItems），
/// 不要 `await db.watchX().first`——first 取消订阅会让后续 pump 永久卡死。
Future<void> closeTestDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(days: 1));
  await tester.pump();
  try {
    await db.close();
  } catch (_) {}
}

/// 连续 capture 可能落在同一毫秒，updatedAt 平局时按 id 排序（随机 UUID），
/// 列表序不确定。按 seed.dart 先例回写 updatedAt 固定顺序（只动展示序，不动状态机）。
Future<void> pinItemOrder(
  AppDatabase db,
  List<String> titlesOldestFirst,
) async {
  final base = DateTime.now().millisecondsSinceEpoch;
  for (final (i, title) in titlesOldestFirst.indexed) {
    await (db.update(db.taskItems)..where((t) => t.title.equals(title))).write(
      TaskItemsCompanion(
        updatedAt: Value(base - (titlesOldestFirst.length - 1 - i) * 1000),
      ),
    );
  }
}

/// 本地日期的 09:00 毫秒时间戳（日程测试用）。
int at9am(DateTime day) =>
    DateTime(day.year, day.month, day.day, 9).millisecondsSinceEpoch;
