// 启动序列错误隔离（issue #84）：backupBeforeMigration 失败仍抛出
//（docs/features/data-sync.md「迁移」：备份失败就不迁移）；其余非关键步骤
//（seedIfEmpty、startupTrashCleanup、autoExportIfDue、reminder.checkOnce）
// 失败只记入 skipped，不阻断应用启动。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/markdown_exporter.dart';
import 'package:monotask/main.dart';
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

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('monotask-startup');
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  File dbFileNamed(String name) =>
      File('${dir.path}${Platform.pathSeparator}$name');

  test('非关键步骤失败不阻断启动：autoExportIfDue 抛错仍完成并记入 skipped', () async {
    final result = await bootstrapApp(
      dbFile: dbFileNamed('monotask.sqlite'),
      exporter: _ThrowingExporter(),
    );
    addTearDown(result.db.close);

    expect(
      result.skipped.where((s) => s.startsWith('autoExportIfDue')),
      hasLength(1),
      reason: '导出失败记入跳过记录',
    );
    expect(result.skipped, hasLength(1), reason: '其余启动步骤正常、无跳过记录');
    expect(await result.db.metaGet('seeded'), '1', reason: '启动函数完成：种子已正常落库');
  });

  test('备份失败仍阻断启动（data-sync.md「备份失败就不迁移」）：抛出且不返回 db', () async {
    final badDb = dbFileNamed('not-a-db.sqlite');
    await badDb.writeAsBytes(List.filled(64, 0x41)); // 非 SQLite 内容

    await expectLater(
      bootstrapApp(dbFile: badDb),
      throwsA(isA<SqliteException>()),
      reason: '备份失败抛出、不迁移，启动函数不返回 db',
    );
  });
}
