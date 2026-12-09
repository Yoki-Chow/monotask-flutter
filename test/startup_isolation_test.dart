// 启动序列错误隔离（issue #84）：backupBeforeMigration 失败仍抛出
//（docs/features/data-sync.md「迁移」：备份失败就不迁移）；其余非关键步骤
//（seedIfEmpty、startupTrashCleanup、autoExportIfDue、reminder.checkOnce）
// 失败只损失该步能力，不阻断应用启动。issue #124 起每次失败写进运行日志
//（步骤名、错误、栈），不再有 skipped 列表（生产没有读取方）。
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/markdown_exporter.dart';
import 'package:monotask/domain/review_reminder.dart';
import 'package:monotask/main.dart';
import 'package:monotask/platform/app_log.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// autoExportIfDue 必抛的导出器：验证导出失败不阻断启动。
/// 注入的 db 不会被用到（autoExportIfDue 直接抛错），内存库不落盘。
class _ThrowingExporter extends MarkdownExporter {
  _ThrowingExporter() : super(AppDatabase.memory());

  @override
  Future<int> autoExportIfDue() async {
    throw StateError('自动导出失败（模拟磁盘满）');
  }
}

/// checkOnce 必抛的提醒器：验证补发检查失败不阻断启动。
class _ThrowingReminder extends ReviewReminder {
  _ThrowingReminder()
    : super(db: AppDatabase.memory(), channel: _SilentChannel(), log: (_) {});

  @override
  Future<void> checkOnce() async {
    throw StateError('补发检查失败（模拟通道异常）');
  }
}

class _SilentChannel implements ReviewNotificationChannel {
  @override
  Future<void> show({
    required String title,
    required String body,
    required void Function() onTap,
  }) async {}
}

void main() {
  late Directory dir;
  late AppLog appLog;
  late Logger log;
  final fixedNow = DateTime(2026, 12, 9, 12);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('monotask-startup');
    appLog = AppLog.open(logDir: dir, now: () => fixedNow);
    log = Logger('startup');
  });

  tearDown(() async {
    await appLog.close();
    await dir.delete(recursive: true);
  });

  File dbFileNamed(String name) =>
      File('${dir.path}${Platform.pathSeparator}$name');

  String logText() {
    final file = appLog.fileFor(fixedNow);
    return file.existsSync() ? file.readAsStringSync() : '';
  }

  Future<BootstrapResult> bootstrap({
    MarkdownExporter? exporter,
    ReviewReminder? reminder,
    Future<void> Function(AppDatabase db)? seed,
    Future<int> Function()? trashCleanup,
  }) {
    final result = bootstrapApp(
      dbFile: dbFileNamed('monotask.sqlite'),
      log: log,
      exporter: exporter,
      reminder: reminder,
      seed: seed,
      trashCleanup: trashCleanup,
    );
    return result;
  }

  test('seedIfEmpty 失败：日志含步骤名与错误文本，库可用、启动完成', () async {
    final result = await bootstrap(
      seed: (_) async => throw StateError('种子失败（模拟写库被拒）'),
    );
    addTearDown(result.db.close);

    expect(logText(), contains('[SEVERE] startup: 启动步骤 seedIfEmpty 失败，跳过'));
    expect(logText(), contains('种子失败（模拟写库被拒）'));
    expect(await result.db.metaGet('seeded'), isNull, reason: '种子没写入，但库本身可查询');
    expect(result.themeMode.value, ThemeMode.system);
  });

  test('startupTrashCleanup 失败：日志含步骤名与错误文本，其余步骤照常', () async {
    final result = await bootstrap(
      trashCleanup: () async => throw StateError('清理失败（模拟库被锁）'),
    );
    addTearDown(result.db.close);

    expect(
      logText(),
      contains('[SEVERE] startup: 启动步骤 startupTrashCleanup 失败，跳过'),
    );
    expect(logText(), contains('清理失败（模拟库被锁）'));
    expect(await result.db.metaGet('seeded'), '1', reason: '其余启动步骤正常');
  });

  test('autoExportIfDue 失败：日志含步骤名与错误文本，其余步骤照常', () async {
    final result = await bootstrap(exporter: _ThrowingExporter());
    addTearDown(result.db.close);

    expect(logText(), contains('[SEVERE] startup: 启动步骤 autoExportIfDue 失败，跳过'));
    expect(logText(), contains('自动导出失败（模拟磁盘满）'));
    expect(await result.db.metaGet('seeded'), '1', reason: '其余启动步骤正常');
    expect('失败，跳过'.allMatches(logText()).length, 1, reason: '只有这一步失败');
  });

  test('reminder.checkOnce 失败：日志含步骤名与错误文本，启动完成且仍返回该提醒器', () async {
    final reminder = _ThrowingReminder();
    final result = await bootstrap(reminder: reminder);
    addTearDown(result.db.close);

    expect(
      logText(),
      contains('[SEVERE] startup: 启动步骤 reminder.checkOnce 失败，跳过'),
    );
    expect(logText(), contains('补发检查失败（模拟通道异常）'));
    expect(result.reminder, same(reminder));
    expect(await result.db.metaGet('seeded'), '1', reason: '其余启动步骤正常');
  });

  test('四步都正常时日志里没有 SEVERE', () async {
    final result = await bootstrap();
    addTearDown(result.db.close);

    expect(logText(), isNot(contains('[SEVERE]')));
    expect(logText(), isNot(contains('失败，跳过')));
  });

  test('备份失败仍阻断启动（data-sync.md「备份失败就不迁移」）：抛出且不返回 db', () async {
    final badDb = dbFileNamed('not-a-db.sqlite');
    await badDb.writeAsBytes(List.filled(64, 0x41)); // 非 SQLite 内容

    await expectLater(
      bootstrapApp(dbFile: badDb, log: log),
      throwsA(isA<SqliteException>()),
      reason: '备份失败抛出、不迁移，启动函数不返回 db',
    );
  });
}
