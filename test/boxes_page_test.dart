import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/tokens.dart' show AppColorsLight;
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton;

/// 沉淀页与回收站取证（05-沉淀 / 08-回收站 / boxes.md 判据 1-7）：
/// 分区卡计数与跳转、卡片 / 列表视图切换持久化、回收站内联详情与
/// 清除 chip、回收站整页两步清空、统计入口占位响应。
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

  Future<void> go(WidgetTester tester, String label) async {
    final idx = switch (label) {
      '行动' => 0,
      '项目' => 1,
      '收集' => 2,
      '沉淀' => 3,
      _ => 4,
    };
    await tester.tap(find.byKey(Key('nav-item-$idx')));
    await settle(tester);
  }

  int at(int dayOffset) {
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      9,
    ).millisecondsSinceEpoch;
  }

  Future<TaskItem> seedItem(
    Kind kind,
    String title, {
    required int updatedAt,
  }) async {
    final item = await db.createItem(kind: kind, title: title);
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(updatedAt: Value(updatedAt)),
    );
    return item;
  }

  testWidgets('判据1/2/5：分区卡计数一致，回炉与升级为行动落库', (tester) async {
    await seedItem(Kind.someday, '想学陶艺', updatedAt: at(0));
    await seedItem(Kind.someday, '学吉他', updatedAt: at(-1));
    await seedItem(Kind.reference, '证件扫描件', updatedAt: at(-1));

    await pumpApp(tester);
    await go(tester, '沉淀');

    final somedayCount =
        tester.widget<Text>(find.byKey(const Key('box-count-someday')));
    expect(somedayCount.data, '2', reason: '未来可能会计数');
    final refCount =
        tester.widget<Text>(find.byKey(const Key('box-count-reference')));
    expect(refCount.data, '1', reason: '参考资料计数');

    await tester.tap(find.byKey(const Key('boxSomeday')));
    await settle(tester);
    expect(find.byKey(const Key('somedayList')), findsOneWidget);
    expect(find.text('想学陶艺'), findsOneWidget);

    // 升级为行动：kind/status = action/active（用一次性查询取 id，
    // watch 流在 FakeAsync 测试体里拿不到首帧）
    final somedayItem = (await db.searchItems('想学陶艺')).single;
    await tester.tap(find.byKey(Key('upgrade-${somedayItem.id}')));
    await settle(tester);
    final upgraded = await db.taskItemById(somedayItem.id);
    expect(upgraded!.kind, Kind.action);
    expect(upgraded.status, Status.active);

    // 回炉：reference → inbox
    final refItem = (await db.searchItems('证件扫描件')).single;
    await tester.tap(find.byKey(const Key('boxReference')));
    await settle(tester);
    await tester.tap(find.byKey(Key('recycle-${refItem.id}')));
    await settle(tester);
    final recycled = await db.taskItemById(refItem.id);
    expect(recycled!.kind, Kind.inbox);
    expect(recycled.status, Status.inbox);
    await closeDb(tester);
  });

  testWidgets('判据3：视图切换持久化，退出再进保持所选视图', (tester) async {
    await seedItem(Kind.someday, '学吉他', updatedAt: at(0));
    await pumpApp(tester);
    await go(tester, '沉淀');
    expect(find.byKey(const Key('boxes-detail')), findsOneWidget);

    await tester.tap(find.byKey(const Key('boxesView-list')));
    await settle(tester);
    expect(find.byKey(const Key('boxes-table')), findsOneWidget);

    await go(tester, '行动');
    await go(tester, '沉淀');
    expect(find.byKey(const Key('boxes-table')), findsOneWidget,
        reason: '视图选择持久化到 local_meta');
    expect(await db.metaGet('boxesView'), 'list');

    await tester.tap(find.byKey(const Key('boxesView-card')));
    await settle(tester);
    expect(find.byKey(const Key('boxes-detail')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('回收站内联详情：清除 chip 与恢复', (tester) async {
    await db.metaSet('trashCycleDays', '30');
    final item = await db.createItem(kind: Kind.reference, title: '过期海报');
    await TransitionService(db).trash(item.id);

    await pumpApp(tester);
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trashList')), findsOneWidget);
    expect(find.text('30 天后清除'), findsOneWidget);

    // 恢复 → 回收站清空；UX-BOX-7：回原处（reference 回参考资料，不是回炉）
    await tester.tap(find.byKey(Key('restore-${item.id}')));
    await settle(tester);
    expect(find.byKey(const Key('trashList')), findsNothing);
    final restored = await db.taskItemById(item.id);
    expect(restored!.kind, Kind.reference, reason: '恢复回原处（UX-BOX-7）');
    expect(restored.status, Status.active);
    expect(restored.trashedAt, isNull);
    await closeDb(tester);
  });

  testWidgets('B1：meta 未写时 chip 用默认 30 天周期渲染，剩余 ≤7 天红底', (tester) async {
    // 不写 trashCycleDays meta（审计 B1：默认设置下 chip 永不显示）。
    final item = await db.createItem(kind: Kind.reference, title: '过期海报');
    await TransitionService(db).trash(item.id);
    // 回写 trashedAt = 29 天前：30 天周期剩 1 天 → 红底紧迫态。
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(
        trashedAt: Value(
          DateTime.now()
              .subtract(const Duration(days: 29))
              .millisecondsSinceEpoch,
        ),
      ),
    );

    await pumpApp(tester);
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(find.text('1 天后清除'), findsOneWidget);
    final chip = tester.widget<Container>(
      find.byKey(Key('trash-clear-${item.id}')),
    );
    expect(
      (chip.decoration! as BoxDecoration).color,
      AppColorsLight.dangerSoft,
      reason: '剩余 ≤7 天 dangerSoft 红底',
    );
    await closeDb(tester);
  });

  testWidgets('08-回收站：两步清空（取消 / 确认），空态清空按钮置灰', (tester) async {
    await db.metaSet('trashCycleDays', '30');
    for (var i = 0; i < 2; i++) {
      final item = await db.createItem(kind: Kind.someday, title: '废稿 $i');
      await TransitionService(db).trash(item.id);
    }

    await pumpApp(tester);
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('openTrashPage')));
    await settle(tester);
    expect(find.text('待清除'), findsOneWidget);

    // 取消：确认条消失，条目还在
    await tester.tap(find.byKey(const Key('emptyTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trashConfirmBar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cancelEmptyTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trashConfirmBar')), findsNothing);
    expect(find.byKey(const Key('trashList')), findsOneWidget);

    // 确认：物理清除，回收站空，按钮置灰
    await tester.tap(find.byKey(const Key('emptyTrash')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('confirmEmptyTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trash-state-card')), findsOneWidget);
    expect(find.text('回收站是空的'), findsOneWidget);
    // TopBarButton 的 key 落在内部 ShadButton 上：断言 onPressed 为 null = 置灰
    final btn = tester.widget<ShadButton>(find.byKey(const Key('emptyTrash')));
    expect(btn.onPressed, isNull, reason: '空态清空按钮置灰');
    await closeDb(tester);
  });

  testWidgets('判据7：统计入口点击有响应（占位）', (tester) async {
    await pumpApp(tester);
    await go(tester, '沉淀');
    expect(find.byKey(const Key('boxes-stats')), findsNothing);
    await tester.tap(find.byKey(const Key('boxStats')));
    await settle(tester);
    expect(find.byKey(const Key('boxes-stats')), findsOneWidget);
    await closeDb(tester);
  });
}
