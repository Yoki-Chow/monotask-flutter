import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/tokens.dart' show AppColorsLight;

/// 回收站整页取证（08-回收站 / audit B1）：
/// meta 未写 trashCycleDays 时用默认周期渲染行 chip（与启动清理同源兜底）。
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

  Future<void> openTrashPage(WidgetTester tester) async {
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('openTrashPage')));
    await settle(tester);
  }

  testWidgets('B1：meta 未写时行 chip 用默认 30 天周期，剩余 ≤7 天红底', (tester) async {
    final item = await db.createItem(kind: Kind.reference, title: '过期传单');
    await TransitionService(db).trash(item.id);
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
    await openTrashPage(tester);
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
}
