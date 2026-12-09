import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/main.dart';
import 'package:monotask/platform/app_log.dart';

/// 设置保存失败态取证（06-设置 p01）：写入失败 → 右下角错误 toast +
/// 「修改暂存在内存中」+ 重试；重试成功后落库并撤 toast。
/// issue #98 起，这次失败同时进运行日志（ui.settings WARNING）。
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

  int failCount = 0;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MonotaskApp(
        db: db,
        themeMode: themeMode,
        // 前一次写入失败（配置文件被占用），之后恢复
        writeMeta: (key, value) async {
          if (key == 'reliefExit' && failCount == 0) {
            failCount++;
            throw StateError('occupied');
          }
          await db.metaSet(key, value);
        },
      ),
    );
    await settle(tester);
  }

  testWidgets('写入失败出错误 toast，重试成功落库', (tester) async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('nav-item-3')));
    await settle(tester);
    // 两栏布局：减压出口开关在「收集」分类页里。
    await tester.tap(find.byKey(const Key('settings-category-collect')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('settings-reliefExit')));
    await settle(tester);
    expect(find.text('设置保存失败 · 配置文件被占用'), findsOneWidget);
    expect(find.text('修改暂存在内存中'), findsOneWidget);
    expect(await db.metaGet('reliefExit'), isNull, reason: '失败未落库');
    final record = records.single;
    expect(record.loggerName, 'ui.settings');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('reliefExit'));
    expect(record.error, isA<StateError>());

    await tester.tap(find.byKey(const Key('toast-retry')));
    await settle(tester);
    expect(await db.metaGet('reliefExit'), '1', reason: '重试成功落库');
    expect(find.text('设置保存失败 · 配置文件被占用'), findsNothing, reason: '成功后撤 toast');
    await closeDb(tester);
  });
}
