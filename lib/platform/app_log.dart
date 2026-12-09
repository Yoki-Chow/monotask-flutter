import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart'
    show
        FlutterError,
        FlutterErrorDetails,
        FlutterExceptionHandler,
        debugPrint,
        visibleForTesting;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

// 日志出口只有这一个文件 import package:logging；其余文件经这里的 export 用
// Logger / Level / LogRecord。
export 'package:logging/logging.dart' show Level, LogRecord, Logger;

/// runZonedGuarded 的 zone 错误处理器签名。
typedef ZoneErrorHandler = void Function(Object error, StackTrace stack);

/// 应用运行日志的唯一出口（issue #124；需求方决策「错误内容写进日志，如果不阻塞
/// 初始化则打开」）。做法跟 ente 的 super_logging.dart 与 Obtainium 的
/// app_logger.dart：记录来自 package:logging，落成一天一个文件，debug 另回控制台。
///
/// - 文件：`<logDir>/monotask-YYYYMMDD.log`，每条 `writeAsStringSync(mode: append,
///   flush: true)` 同步落盘，写完这一行才返回，之后崩溃也留下这一行。
/// - 行格式：`yyyy-MM-dd HH:mm:ss.SSS [LEVEL] logger: message`，之后跟 error 与
///   stack trace（各占一行起）。
/// - 保留期：open 时删掉 7 天前的日志（Obtainium 7 天、ente 5 个、AppFlowy 6 个）。
/// - 日志自身出错（目录建不出、写盘失败）只回控制台，绝不抛给调用方、绝不记日志。
class AppLog {
  /// 进程里同时只挂一个出口：再次 open 先关上一个。integration test 在同一进程里
  /// 反复起真实 main，不关会让同一条记录写多遍。
  static AppLog? _current;

  factory AppLog.open({
    required Directory logDir,
    bool console = false,
    void Function(String)? consoleSink,
    DateTime Function()? now,
  }) {
    final previous = _current;
    _current = AppLog._(logDir, console, consoleSink, now);
    unawaited(previous?._subscription.cancel());
    return _current!;
  }

  AppLog._(
    this.logDir,
    this.console,
    void Function(String)? consoleSink,
    DateTime Function()? now,
  ) : _consoleSink = consoleSink ?? debugPrint,
      _now = now ?? DateTime.now {
    _subscription = Logger.root.onRecord.listen(_write);
    _purgeOldFiles();
  }

  final Directory logDir;

  /// 是否把格式化后的行也送到 [consoleSink]；生产传 kDebugMode，release 只写文件。
  final bool console;

  final void Function(String) _consoleSink;
  final DateTime Function() _now;
  late final StreamSubscription<LogRecord> _subscription;

  /// 保留期：文件名日期早于「今天 - 7 天」的日志删掉。
  static const retention = Duration(days: 7);

  static final _fileNamePattern = RegExp(
    r'^monotask-(\d{4})(\d{2})(\d{2})\.log$',
  );

  /// 日志目录跟库文件走：库文件旁的 `logs/`。`--db=` 隔离运行时库在隔离目录里，
  /// 日志就在隔离目录里，不查也不碰应用数据目录；默认启动时库在应用数据目录。
  static Directory logDirFor(File dbFile) =>
      Directory(p.join(dbFile.parent.path, 'logs'));

  static String fileNameFor(DateTime time) =>
      'monotask-${_four(time.year)}${_two(time.month)}${_two(time.day)}.log';

  File fileFor(DateTime time) => File(p.join(logDir.path, fileNameFor(time)));

  Future<void> close() async {
    await _subscription.cancel();
    if (identical(_current, this)) _current = null;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _three(int n) => n.toString().padLeft(3, '0');
  static String _four(int n) => n.toString().padLeft(4, '0');

  static String formatTime(DateTime t) =>
      '${_four(t.year)}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}.${_three(t.millisecond)}';

  /// 一条记录的文件文本：首行 `yyyy-MM-dd HH:mm:ss.SSS [LEVEL] logger: message`，
  /// 之后 error、stack trace 各自另起一行（有时才写）。
  static String formatRecord(LogRecord record, DateTime time) {
    final out = StringBuffer(
      '${formatTime(time)} [${record.level.name}] ${record.loggerName}: '
      '${record.message}\n',
    );
    if (record.error != null) out.writeln(record.error);
    if (record.stackTrace != null) out.writeln(record.stackTrace);
    return out.toString();
  }

  void _write(LogRecord record) {
    final time = _now();
    final text = formatRecord(record, time);
    try {
      fileFor(time).writeAsStringSync(text, mode: FileMode.append, flush: true);
    } on FileSystemException catch (e) {
      // 写盘失败不能反过来再走日志（会再失败一次），只回控制台。
      _consoleSink('日志写盘失败: ${e.message}；原记录: ${text.trimRight()}');
    }
    if (console) _consoleSink(text.trimRight());
  }

  /// 删掉超过 [retention] 的日志。按文件名里的日期算，不读 mtime（拷贝来的文件
  /// mtime 不可信）；不符合命名的文件不动。目录建不出、文件删不掉只回控制台。
  void _purgeOldFiles() {
    try {
      logDir.createSync(recursive: true);
      final now = _now();
      final today = DateTime(now.year, now.month, now.day);
      for (final entity in logDir.listSync()) {
        if (entity is! File) continue;
        final match = _fileNamePattern.firstMatch(p.basename(entity.path));
        if (match == null) continue;
        final date = DateTime(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
        if (today.difference(date) > retention) entity.deleteSync();
      }
    } on FileSystemException catch (e) {
      _consoleSink('日志目录清理失败: ${e.message}');
    }
  }
}

// ------------------------------------------------------------------ 未捕获错误钩子

FlutterExceptionHandler? _installedFlutterHook;

/// 装上全局的两个未捕获错误出口（ente 与 Obtainium 同款）：
/// - FlutterError.onError：框架在 build / 帧回调里捕到的错误。
/// - PlatformDispatcher.onError：根 zone 里没人接的异步错误，返回 true 进程不退出。
/// 同一进程重复调用（integration test 反复起真实 main）不重复包 FlutterError 的链；
/// 别人换掉了 FlutterError.onError（flutter_test 每个用例都会换）就重新包一层。
void installErrorHooks(Logger log) {
  if (!identical(FlutterError.onError, _installedFlutterHook)) {
    final hook = flutterErrorHook(log, previous: FlutterError.onError);
    FlutterError.onError = hook;
    _installedFlutterHook = hook;
  }
  PlatformDispatcher.instance.onError = platformErrorHook(log);
}

/// 测试恢复全局钩子后清掉「已装」标记，下一个用例能重新装。
@visibleForTesting
void resetErrorHooksForTest() {
  _installedFlutterHook = null;
}

/// FlutterErrorDetails 的一句话：上下文（during…）与出错的库，异常本身另起一行。
@visibleForTesting
String flutterErrorMessage(FlutterErrorDetails details) {
  final context = details.context?.toDescription();
  final library = details.library;
  return [
    '未捕获的 Flutter 框架错误',
    if (library != null) '（$library）',
    if (context != null) '：$context',
  ].join();
}

/// `FlutterError.onError` 的替换：先交前一个处理器（debug 下是框架的转储），
/// 再记 SEVERE，异常与栈原样带上。
@visibleForTesting
FlutterExceptionHandler flutterErrorHook(
  Logger log, {
  FlutterExceptionHandler? previous,
}) => (details) {
  previous?.call(details);
  log.severe(flutterErrorMessage(details), details.exception, details.stack);
};

/// `PlatformDispatcher.onError` 的替换：记 SEVERE 并返回 true，错误到此为止。
@visibleForTesting
bool Function(Object error, StackTrace stack) platformErrorHook(Logger log) =>
    (error, stack) {
      log.severe('未捕获的平台错误', error, stack);
      return true;
    };

/// runZonedGuarded 的处理器：zone 里没被等待的异步错误（定时器、流、没 await 的
/// Future）记 SEVERE。
@visibleForTesting
ZoneErrorHandler zoneErrorHook(Logger log) =>
    (error, stack) => log.severe('未捕获的异步错误', error, stack);

/// 在带错误处理的 zone 里跑 [body]（main 的启动序列）。
///
/// 两条路分开走：zone 里没被等待的异步错误由 [zoneErrorHook] 记 SEVERE；被等待的
/// 调用链抛出的错误在 zone 外原样抛回调用方（integration test 的 launchApp 靠它
/// 重试 locked 库；release 下没人接，由 PlatformDispatcher.onError 记录）。
/// 不能直接 await runZonedGuarded 的返回值：错误 zone 里的 Future 以错误完成时，
/// 外层 zone 的 await 永远收不到（dart:async 文档），调用方会挂住。
Future<void> runGuarded(Future<void> Function() body, Logger log) async {
  Object? failure;
  StackTrace? failureStack;
  await runZonedGuarded(() async {
    try {
      await body();
    } on Object catch (e, s) {
      failure = e;
      failureStack = s;
    }
  }, zoneErrorHook(log));
  if (failure != null) {
    Error.throwWithStackTrace(failure!, failureStack ?? StackTrace.current);
  }
}
