import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/migration_backup.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  // 建一个 user_version=1 的旧库（低于 targetVersion，触发备份），返回
  // 目录、库文件、源文件字节数。字节数由文件系统读取，不从被测代码推导。
  Future<(Directory, File, int)> seedOldDb(String prefix) async {
    final dir = await Directory.systemTemp.createTemp(prefix);
    final file = File('${dir.path}${Platform.pathSeparator}db.sqlite');
    final raw = sqlite3.open(file.path);
    raw.execute('PRAGMA user_version = 1');
    raw.close();
    return (dir, file, file.lengthSync());
  }

  bool isFinalBackup(File f) =>
      f.path.contains('-backup-') && !f.path.endsWith('.part');
  bool isPart(File f) => f.path.endsWith('.part');

  test('拷贝中断不留截断备份：最终路径无文件，重跑清理 .part 并备份完整', () async {
    final (dir, dbFile, sourceLength) = await seedOldDb('monotask-bak-cut');
    addTearDown(() => dir.delete(recursive: true));

    var calls = 0;
    Future<void> dieMidway(File source, File target) async {
      calls += 1;
      if (calls == 1) {
        // 模拟拷贝在第 N 字节中断：写半截后崩，来不及清理任何残留。
        final half = source.readAsBytesSync();
        target.writeAsBytesSync(half.sublist(0, half.length ~/ 2));
        throw FileSystemException('模拟拷贝中断', target.path);
      }
      await source.copy(target.path);
    }

    await expectLater(
      backupBeforeMigration(
        dbFile: dbFile,
        targetVersion: 2,
        copyFile: dieMidway,
      ),
      throwsA(isA<FileSystemException>()),
    );

    // 中断后最终带时间戳路径上不得出现截断备份文件。
    final finals = dir
        .listSync()
        .whereType<File>()
        .where(isFinalBackup)
        .toList();
    expect(finals, isEmpty, reason: '中断后最终路径不得有截断备份');

    // 模拟「进程崩溃、连清理都没跑」留下的陈旧 .part，重跑必须清掉。
    final stale = File(
      '${dir.path}${Platform.pathSeparator}db-backup-stale.sqlite.part',
    );
    stale.writeAsBytesSync(const [1, 2, 3]);

    final backupPath = await backupBeforeMigration(
      dbFile: dbFile,
      targetVersion: 2,
      copyFile: dieMidway,
    );
    expect(backupPath, isNotNull);
    expect(File(backupPath!).lengthSync(), sourceLength, reason: '重跑备份完整');
    final parts = dir.listSync().whereType<File>().where(isPart).toList();
    expect(parts, isEmpty, reason: '重跑后不得残留 .part');
  });

  test('备份成功路径收敛：最终文件字节数等于源文件，无 .part 残留', () async {
    final (dir, dbFile, sourceLength) = await seedOldDb('monotask-bak-ok');
    addTearDown(() => dir.delete(recursive: true));

    final backupPath = await backupBeforeMigration(
      dbFile: dbFile,
      targetVersion: 2,
    );
    expect(backupPath, isNotNull);
    expect(File(backupPath!).lengthSync(), sourceLength);
    final parts = dir.listSync().whereType<File>().where(isPart).toList();
    expect(parts, isEmpty);
  });
}
