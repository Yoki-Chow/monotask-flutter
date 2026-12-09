// 运行日志出口（issue #124）：文件 sink、保留期、控制台开关、--db= 隔离、
// 三个未捕获错误钩子与 runGuarded。需求方决策：「错误内容写进日志，如果不阻塞初始化则打开」。
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/main.dart' show defaultDbFile;
import 'package:monotask/platform/app_log.dart';

void main() {
  late Directory dir;
  final fixedNow = DateTime(2026, 12, 9, 15, 40, 8, 123);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('monotask-app-log');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  File logFile(DateTime day) =>
      File('${dir.path}${Platform.pathSeparator}${AppLog.fileNameFor(day)}');

  group('文件 sink', () {
    test('message、error、stack 写进按日命名的文件，行首是时间 [LEVEL] logger:', () {
      final log = AppLog.open(logDir: dir, now: () => fixedNow);
      addTearDown(log.close);
      final stack = StackTrace.current;

      Logger('startup').info('应用启动');
      Logger(
        'startup',
      ).severe('启动步骤 seedIfEmpty 失败，跳过', StateError('模拟种子失败'), stack);

      final text = log.fileFor(fixedNow).readAsStringSync();
      expect(
        log.fileFor(fixedNow).uri.pathSegments.last,
        'monotask-20261209.log',
      );
      expect(
        text,
        startsWith(
          '2026-12-09 15:40:08.123 [INFO] startup: 应用启动\n'
          '2026-12-09 15:40:08.123 [SEVERE] startup: 启动步骤 seedIfEmpty 失败，跳过\n'
          'Bad state: 模拟种子失败\n',
        ),
      );
      expect(
        text,
        contains(stack.toString()),
        reason: 'stack trace 跟在 error 之后',
      );
    });

    test('写盘失败不抛出：日志目录被同名文件占住时错误回到控制台出口', () {
      final blocked = Directory('${dir.path}${Platform.pathSeparator}logs');
      File(blocked.path).writeAsStringSync('not a dir');
      final console = <String>[];
      AppLog.open(logDir: blocked, consoleSink: console.add);

      // 下一行不抛：日志写不进去不能反过来打断启动。
      Logger('startup').severe('写不进去', StateError('磁盘满'));

      expect(console.where((line) => line.contains('写不进去')), hasLength(1));
    });

    test('同一条记录只写一次：再次 open 替换上一个出口，不叠加监听', () {
      AppLog.open(logDir: dir, now: () => fixedNow);
      final second = AppLog.open(logDir: dir, now: () => fixedNow);
      addTearDown(second.close);

      Logger('startup').warning('只写一次');

      expect('只写一次'.allMatches(logFile(fixedNow).readAsStringSync()).length, 1);
    });
  });

  group('保留期', () {
    test('删掉 7 天前的日志，7 天内与不按命名的文件都保留', () {
      for (final name in [
        'monotask-20261201.log', // 8 天前：删
        'monotask-20261202.log', // 7 天前：留
        'monotask-20261208.log', // 昨天：留
        'monotask-20261209.log', // 今天：留
        'notes.txt', // 不是日志：留
        'monotask-abc.log', // 不按命名：留
      ]) {
        File(
          '${dir.path}${Platform.pathSeparator}$name',
        ).writeAsStringSync('x');
      }

      final log = AppLog.open(logDir: dir, now: () => DateTime(2026, 12, 9, 9));
      addTearDown(log.close);

      final names = dir.listSync().map((e) => e.uri.pathSegments.last).toList()
        ..sort();
      expect(names, [
        'monotask-20261202.log',
        'monotask-20261208.log',
        'monotask-20261209.log',
        'monotask-abc.log',
        'notes.txt',
      ]);
    });
  });

  group('控制台开关', () {
    test('console=true 时格式化后的行也进控制台出口，false 时只写文件', () async {
      final echoed = <String>[];
      final on = AppLog.open(
        logDir: dir,
        console: true,
        consoleSink: echoed.add,
        now: () => fixedNow,
      );
      Logger('startup').info('控制台可见');
      await on.close();

      final quiet = <String>[];
      final off = AppLog.open(
        logDir: dir,
        console: false,
        consoleSink: quiet.add,
        now: () => fixedNow,
      );
      addTearDown(off.close);
      Logger('startup').info('控制台不可见');

      expect(echoed, ['2026-12-09 15:40:08.123 [INFO] startup: 控制台可见']);
      expect(quiet, isEmpty);
      expect(
        logFile(fixedNow).readAsStringSync(),
        contains('2026-12-09 15:40:08.123 [INFO] startup: 控制台不可见'),
      );
    });
  });

  group('--db= 隔离', () {
    test('日志目录是隔离库文件旁的 logs/，与应用数据目录无关', () {
      final isolated = File(r'D:\evidence\release\db\release.sqlite');
      expect(AppLog.logDirFor(isolated).path, r'D:\evidence\release\db\logs');
    });

    test('默认启动时库在应用数据目录，日志目录是 <support dir>/logs', () {
      final support = Directory(
        r'C:\Users\x\AppData\Roaming\dev.monotask\monotask',
      );
      expect(
        AppLog.logDirFor(defaultDbFile(support)).path,
        r'C:\Users\x\AppData\Roaming\dev.monotask\monotask\logs',
      );
    });

    test('按隔离库定位后，日志文件落在隔离目录里', () {
      final evidence = Directory('${dir.path}${Platform.pathSeparator}evidence')
        ..createSync();
      final dbFile = File(
        '${evidence.path}${Platform.pathSeparator}isolated.sqlite',
      );
      final log = AppLog.open(logDir: AppLog.logDirFor(dbFile));
      addTearDown(log.close);

      Logger('startup').info('隔离启动');

      final written = log.fileFor(DateTime.now());
      expect(written.path, startsWith(evidence.path));
      expect(written.readAsStringSync(), contains('隔离启动'));
    });
  });

  group('未捕获错误钩子', () {
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> sub;
    late Logger log;

    setUp(() {
      records = [];
      sub = Logger.root.onRecord.listen(records.add);
      log = Logger('hooks');
    });

    tearDown(() async {
      await sub.cancel();
    });

    test('FlutterError.onError：先调前一个处理器，再记 SEVERE（含异常与栈）', () {
      final previousCalls = <FlutterErrorDetails>[];
      final stack = StackTrace.current;
      final details = FlutterErrorDetails(
        exception: StateError('build 时抛出'),
        stack: stack,
        library: 'widgets',
      );

      flutterErrorHook(log, previous: previousCalls.add)(details);

      expect(previousCalls, [details]);
      expect(records.single.level, Level.SEVERE);
      expect(records.single.message, '未捕获的 Flutter 框架错误（widgets）');
      expect(records.single.error, same(details.exception));
      expect(records.single.error.toString(), contains('build 时抛出'));
      expect(records.single.stackTrace, same(stack));
    });

    test('PlatformDispatcher.onError：记 SEVERE 并返回 true（进程不退出）', () {
      final error = StateError('定时器里抛出');
      final stack = StackTrace.current;

      final handled = platformErrorHook(log)(error, stack);

      expect(handled, isTrue);
      expect(records.single.level, Level.SEVERE);
      expect(records.single.error, same(error));
      expect(records.single.stackTrace, same(stack));
    });

    test('zone 钩子：runZonedGuarded 内没被等待的异步错误记 SEVERE', () async {
      await runZonedGuarded(() async {
        unawaited(
          Future<void>.error(StateError('没人等这个 Future'), StackTrace.current),
        );
        await Future<void>.delayed(Duration.zero);
      }, zoneErrorHook(log));

      expect(records.single.level, Level.SEVERE);
      expect(records.single.error.toString(), contains('没人等这个 Future'));
    });

    test('installErrorHooks 把 Flutter 与平台两个钩子装到全局出口', () {
      final oldFlutter = FlutterError.onError;
      final oldPlatform = PlatformDispatcher.instance.onError;
      final previousCalls = <FlutterErrorDetails>[];
      FlutterError.onError = previousCalls.add;
      addTearDown(() {
        FlutterError.onError = oldFlutter;
        PlatformDispatcher.instance.onError = oldPlatform;
      });

      installErrorHooks(log);
      addTearDown(() => resetErrorHooksForTest());

      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('框架错误'), library: 'test'),
      );
      expect(previousCalls, hasLength(1), reason: '前一个处理器仍被调用');
      expect(records.last.level, Level.SEVERE);
      expect(records.last.error.toString(), contains('框架错误'));

      expect(
        PlatformDispatcher.instance.onError!(
          StateError('平台错误'),
          StackTrace.current,
        ),
        isTrue,
      );
      expect(records.last.error.toString(), contains('平台错误'));
    });

    test('runGuarded：body 抛出的错误原样回到调用方', () async {
      final error = StateError('备份失败就不迁移');
      Object? caught;
      try {
        await runGuarded(() async => throw error, log);
      } catch (e) {
        caught = e;
      }
      expect(caught, same(error));
    });

    test('runGuarded：zone 内没被等待的异步错误记 SEVERE，body 正常完成', () async {
      var completed = false;
      await runGuarded(() async {
        unawaited(
          Future<void>.error(StateError('启动期间的野错误'), StackTrace.current),
        );
        await Future<void>.delayed(Duration.zero);
        completed = true;
      }, log);

      expect(completed, isTrue);
      expect(records.single.level, Level.SEVERE);
      expect(records.single.error.toString(), contains('启动期间的野错误'));
    });
  });
}
