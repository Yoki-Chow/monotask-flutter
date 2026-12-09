// 页面里已处理的写库失败要进运行日志（issue #98，需求方决策「什么错都吞掉的改成只接
// 预期的错，并写进日志」）。故障注入走真实故障：页面加载后第二个连接对库文件加独占锁，
// App 的连接没有 busy_timeout，之后的写立即得到 SqliteException(database is locked)，
// 锁前已加载的页面数据不动。每条用例断言两件事：用户看到的结果不变；Logger.root 收到
// 一条记录，写明用户当时在做什么。
// 离开页面时的提交点是 fire-and-forget：预期的错由页面记日志，非预期的错上抛到 zone
// 钩子（与 main() 的 runGuarded 同一个 zoneErrorHook），后者用 runZonedGuarded 取证。
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart' show Kind, Status;
import 'package:monotask/domain/transition.dart' show TransitionService;
import 'package:monotask/platform/app_log.dart';
import 'package:monotask/ui/actions/actions_page.dart';
import 'package:monotask/ui/collect/judge_page.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadApp;
import 'package:sqlite3/sqlite3.dart' as sq;

import 'ui_test_support.dart';

/// 文件库加可控的独占锁：[lock] 之后任何写都抛 SqliteException，[release] 解锁。
/// 目录用同步 API 建：testWidgets 的 fake async 里 dart:io 的异步操作永远不完成。
class _LockedDb {
  _LockedDb._(this.db, this._file, this._dir);

  final AppDatabase db;
  final File _file;
  final Directory _dir;
  sq.Database? _blocker;

  static Future<_LockedDb> open() async {
    final dir = Directory.systemTemp.createTempSync('monotask-ui-failure');
    final file = File('${dir.path}${Platform.pathSeparator}ui.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    await db.metaSet('opened', '1'); // 先把 schema 建好
    return _LockedDb._(db, file, dir);
  }

  void lock() {
    _blocker = sq.sqlite3.open(_file.path)..execute('BEGIN EXCLUSIVE');
  }

  void release() {
    final blocker = _blocker;
    if (blocker == null) return;
    blocker.execute('ROLLBACK');
    blocker.close();
    _blocker = null;
  }

  /// 收尾：解锁、删临时目录。库要先关（Windows 上开着文件删不掉，留着给系统清理）。
  Future<void> dispose() async {
    release();
    try {
      if (_dir.existsSync()) await _dir.delete(recursive: true);
    } on FileSystemException {
      // 用例中途失败时库还开着，目录留给系统清理。
    }
  }
}

/// 读归档方式时抛非预期类型（既不是 SqliteException 也不是 StateError）：页面不该接它。
class _BoomDb extends AppDatabase {
  _BoomDb() : super(NativeDatabase.memory());

  @override
  Future<String?> metaGet(String key) async {
    if (key == 'archiveMode') throw Exception('boom');
    return super.metaGet(key);
  }
}

/// 行动行的完成圈：每行各有一个 completeDot，按行 Key 限定到一条。
Finder _dotOf(String id) => find.descendant(
  of: find.byKey(Key('task-row-$id')),
  matching: find.byKey(const Key('completeDot')),
);

/// 建一个带一条子行动的项目，返回子行动。
Future<TaskItem> _seedChild(AppDatabase db) async {
  final project = await db.createItem(kind: Kind.project, title: '装修书房');
  return db.createItem(
    kind: Kind.action,
    title: '确定书桌位置与尺寸',
    parentID: project.id,
  );
}

/// 收集 Logger.root 的记录：页面日志经 package:logging 的根流，测试从这里读。
List<LogRecord> captureLog() {
  final records = <LogRecord>[];
  final sub = Logger.root.onRecord.listen(records.add);
  addTearDown(sub.cancel);
  return records;
}

Future<void> _pumpAt(
  WidgetTester tester,
  _LockedDb locked,
  String route,
) async {
  final themeMode = ValueNotifier(ThemeMode.light);
  addTearDown(themeMode.dispose);
  await pumpAppUi(tester, db: locked.db, themeMode: themeMode);
  await go(tester, route);
}

void main() {
  testWidgets('行动页：新建行动写库失败，toast 不变且日志记下用户在做什么', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    await _pumpAt(tester, locked, '行动');
    locked.lock();
    final records = captureLog();

    await tester.tap(find.byKey(const Key('newAction')));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), '写不进去的行动');
    await tester.tap(find.byKey(const Key('newAction-confirm')));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    expect(find.text('保存失败'), findsOneWidget, reason: '用户看到的 toast 与改前相同');
    expect(find.text('更改暂存在内存中，请重试'), findsOneWidget);
    final record = records.single;
    expect(record.loggerName, 'ui.actions');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('新建行动'));
    expect(record.error, isA<sq.SqliteException>(), reason: '错误对象与栈原样带进日志');
    expect(record.stackTrace.toString(), contains('_createAction'));

    locked.release();
    await closeTestDb(tester, locked.db);
  });

  testWidgets('行动页：建流时抛 StateError，加载失败态不变且日志记下', (tester) async {
    final db = AppDatabase.memory();
    final records = captureLog();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        materialThemeBuilder: (_, theme) => applyAppFont(theme),
        home: ActionsPage(
          db: db,
          onOpenDetail: (_) {},
          watchActionsOverride: () => throw StateError('db locked'),
        ),
      ),
    );
    await settle(tester);

    expect(
      find.byKey(const Key('state-error')),
      findsOneWidget,
      reason: '加载失败态与改前相同',
    );
    final record = records.single;
    expect(record.loggerName, 'ui.actions');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('行动列表建流失败'));
    expect(record.error, isA<StateError>());
    await closeTestDb(tester, db);
  });

  testWidgets('判断页：快照加载抛 StateError，加载失败态不变且日志记下', (tester) async {
    final db = AppDatabase.memory();
    final records = captureLog();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        materialThemeBuilder: (_, theme) => applyAppFont(theme),
        home: JudgePage(
          db: db,
          onExit: () {},
          inboxSnapshotOverride: () async => throw StateError('db locked'),
        ),
      ),
    );
    await settle(tester);

    expect(
      find.byKey(const Key('state-error')),
      findsOneWidget,
      reason: '加载失败态与改前相同',
    );
    final record = records.single;
    expect(record.loggerName, 'ui.judge');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('判断队列加载失败'));
    expect(record.error, isA<StateError>());
    await closeTestDb(tester, db);
  });

  testWidgets('收集页：收进收件箱写库失败，面板不收起、toast 不变且日志记下', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    await _pumpAt(tester, locked, '收集');
    locked.lock();
    final records = captureLog();

    await tester.tap(find.byKey(const Key('expandCapture')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '写不进去的收集');
    await tester.pump();
    await tester.tap(find.byKey(const Key('submitCapture')));
    await settle(tester);

    expect(find.text('保存失败'), findsOneWidget, reason: '用户看到的 toast 与改前相同');
    expect(find.text('条目尚未写入收件箱，请重试'), findsOneWidget);
    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: '面板保持展开，可重试',
    );
    final record = records.single;
    expect(record.loggerName, 'ui.collect');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('收集条目写库失败'));
    expect(record.error, isA<sq.SqliteException>());
    expect(record.stackTrace.toString(), contains('_submit'));

    locked.release();
    await closeTestDb(tester, locked.db);
  });

  testWidgets('项目页：保存「显示已完成」开关写库失败，toast 不变且日志记下', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    await _pumpAt(tester, locked, '项目');
    locked.lock();
    final records = captureLog();

    await tester.tap(find.byKey(const Key('switch-showCompleted')));
    await settle(tester);

    expect(find.text('保存失败'), findsOneWidget, reason: '用户看到的 toast 与改前相同');
    final record = records.single;
    expect(record.loggerName, 'ui.projects');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('显示已完成'));
    expect(record.error, isA<sq.SqliteException>());

    locked.release();
    await closeTestDb(tester, locked.db);
  });

  testWidgets('归档页：恢复时读库失败，条目列入「未能恢复」提示且日志记下', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    final item = await locked.db.createItem(kind: Kind.action, title: '要恢复的行动');
    final ts = TransitionService(locked.db);
    await ts.complete(item.id);
    await ts.archive(item.id); // 默认自动归档：完成即进归档页
    await _pumpAt(tester, locked, '归档');
    locked.lock();
    final records = captureLog();

    await tester.tap(find.byKey(Key('archive-restore-${item.id}')));
    await settle(tester);

    expect(find.text('已恢复 0 条，1 条未能恢复'), findsOneWidget, reason: '结果提示与改前相同');
    final record = records.single;
    expect(record.loggerName, 'ui.archive');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('要恢复的行动'));
    expect(record.error, isA<sq.SqliteException>());

    locked.release();
    await closeTestDb(tester, locked.db);
  });

  // ---- 离开页面时的提交点（fire-and-forget）与开启档的立即提交 ----

  testWidgets('行动页：撤销窗口内离开列表，落库写失败不提示、行仍为未完成，日志记 SEVERE', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    final item = await locked.db.createItem(
      kind: Kind.action,
      title: '窗口内离开的行动',
    );
    await _pumpAt(tester, locked, '行动');
    await tester.tap(_dotOf(item.id));
    await settle(tester);
    locked.lock();
    final records = captureLog();

    // 离开行动列表：整棵 App 卸载，页面 dispose 到提交点。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final record = records.single;
    expect(record.loggerName, 'ui.actions');
    expect(record.level, Level.SEVERE, reason: '弹不了 toast，没有任何提示的记 SEVERE');
    expect(record.message, contains('提交点'));
    expect(record.message, contains(item.id));
    expect(record.error, isA<sq.SqliteException>());
    expect(record.stackTrace.toString(), contains('_commitOnLeave'));
    expect(tester.takeException(), isNull, reason: '预期的错由页面接住，不到框架');

    locked.release();
    expect(
      (await locked.db.taskItemById(item.id))!.status,
      Status.active,
      reason: '写库失败，回来时行仍是未完成，与改前相同',
    );
    await closeTestDb(tester, locked.db);
  });

  testWidgets('行动页：离开列表时落库抛非预期类型，页面不接，上抛到 zone 错误钩子', (tester) async {
    final db = _BoomDb();
    final item = await db.createItem(kind: Kind.action, title: '窗口内离开的行动');
    final themeMode = ValueNotifier(ThemeMode.light);
    addTearDown(themeMode.dispose);
    final records = captureLog();

    // 断言都放在 zone 外：zone 里抛出的 TestFailure 也会进这个钩子。
    await runZonedGuarded(() async {
      await pumpAppUi(tester, db: db, themeMode: themeMode);
      await go(tester, '行动');
      await tester.tap(_dotOf(item.id));
      await settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, zoneErrorHook(Logger('zone')));

    final record = records.single;
    expect(record.loggerName, 'zone');
    expect(record.level, Level.SEVERE);
    expect(record.message, '未捕获的异步错误');
    expect(record.error.toString(), contains('boom'));
    expect(
      records.where((r) => r.loggerName == 'ui.actions'),
      isEmpty,
      reason: '非预期类型不是页面接的',
    );
    await closeTestDb(tester, db);
  });

  testWidgets('项目页：撤销窗口内离开页面，落库写失败不提示、行仍为未完成，日志记 SEVERE', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    final child = await _seedChild(locked.db);
    await _pumpAt(tester, locked, '项目');
    await tester.tap(find.byKey(Key('complete-child-${child.id}')));
    await settle(tester);
    locked.lock();
    final records = captureLog();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final record = records.single;
    expect(record.loggerName, 'ui.projects');
    expect(record.level, Level.SEVERE);
    expect(record.message, contains('提交点'));
    expect(record.message, contains(child.id));
    expect(record.error, isA<sq.SqliteException>());
    expect(record.stackTrace.toString(), contains('_commitOnLeave'));
    expect(tester.takeException(), isNull);

    locked.release();
    expect(
      (await locked.db.taskItemById(child.id))!.status,
      Status.active,
      reason: '写库失败，回来时行仍是未完成，与改前相同',
    );
    await closeTestDb(tester, locked.db);
  });

  testWidgets('项目页：离开页面时落库抛非预期类型，页面不接，上抛到 zone 错误钩子', (tester) async {
    final db = _BoomDb();
    final child = await _seedChild(db);
    final themeMode = ValueNotifier(ThemeMode.light);
    addTearDown(themeMode.dispose);
    final records = captureLog();

    await runZonedGuarded(() async {
      await pumpAppUi(tester, db: db, themeMode: themeMode);
      await go(tester, '项目');
      await tester.tap(find.byKey(Key('complete-child-${child.id}')));
      await settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }, zoneErrorHook(Logger('zone')));

    final record = records.single;
    expect(record.loggerName, 'zone');
    expect(record.level, Level.SEVERE);
    expect(record.message, '未捕获的异步错误');
    expect(record.error.toString(), contains('boom'));
    expect(records.where((r) => r.loggerName == 'ui.projects'), isEmpty);
    await closeTestDb(tester, db);
  });

  testWidgets('行动页：开启「显示已完成」后完成行动写库失败，toast 不变且日志记下', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    await locked.db.metaSet('showCompleted', '1');
    final item = await locked.db.createItem(
      kind: Kind.action,
      title: '开启档完成的行动',
    );
    await _pumpAt(tester, locked, '行动');
    locked.lock();
    final records = captureLog();

    await tester.tap(_dotOf(item.id));
    await settle(tester);

    expect(find.text('保存失败'), findsOneWidget, reason: '用户看到的 toast 与改前相同');
    expect(find.text('更改暂存在内存中，请重试'), findsOneWidget);
    final record = records.single;
    expect(record.loggerName, 'ui.actions');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('完成行动'));
    expect(record.error, isA<sq.SqliteException>());
    expect(record.stackTrace.toString(), contains('_commitNow'));

    locked.release();
    await closeTestDb(tester, locked.db);
  });

  testWidgets('项目页：开启「显示已完成」后完成子行动写库失败，toast 不变且日志记下', (tester) async {
    final locked = await _LockedDb.open();
    addTearDown(locked.dispose);
    await locked.db.metaSet('showCompleted', '1');
    final child = await _seedChild(locked.db);
    await _pumpAt(tester, locked, '项目');
    locked.lock();
    final records = captureLog();

    await tester.tap(find.byKey(Key('complete-child-${child.id}')));
    await settle(tester);

    expect(find.text('保存失败'), findsOneWidget, reason: '用户看到的 toast 与改前相同');
    final record = records.single;
    expect(record.loggerName, 'ui.projects');
    expect(record.level, Level.WARNING);
    expect(record.message, contains('子行动完成'));
    expect(record.error, isA<sq.SqliteException>());
    expect(record.stackTrace.toString(), contains('_commitNow'));

    locked.release();
    await closeTestDb(tester, locked.db);
  });
}
