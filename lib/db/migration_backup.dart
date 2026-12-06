import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// 迁移前备份（docs/features/data-sync.md「迁移」）：库版本低于当前
/// schemaVersion 时，先把数据库文件复制成带时间戳的备份，成功才迁移；
/// 备份或版本读取失败时抛出，调用方不得继续迁移。
///
/// 备份在 drift 打开库之前做（此刻没有任何连接在写），db 文件与
/// `-wal` / `-shm` 一起原样复制，不带 wal 的库（默认 journal 模式）只复制
/// 主文件。返回备份主文件路径；全新安装或已是当前版本返回 null（无需备份）。
Future<String?> backupBeforeMigration({
  required File dbFile,
  required int targetVersion,
}) async {
  if (!dbFile.existsSync()) return null;
  final raw = sqlite3.open(dbFile.path);
  int version;
  try {
    version = raw.select('PRAGMA user_version').first.values.first as int;
  } finally {
    raw.close();
  }
  // user_version = 0 是未初始化的空库，drift 会按当前版本直接建表，无旧数据可保。
  if (version <= 0 || version >= targetVersion) return null;

  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp =
      '${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}${two(now.second)}'
      '${now.millisecond.toString().padLeft(3, '0')}';
  final backupPath = p.join(
    dbFile.parent.path,
    p.setExtension(
      '${p.basenameWithoutExtension(dbFile.path)}-backup-$stamp',
      '.sqlite',
    ),
  );

  final copied = <File>[];
  try {
    for (final suffix in ['', '-wal', '-shm']) {
      final source = File('${dbFile.path}$suffix');
      if (!source.existsSync()) continue;
      final target = File('$backupPath$suffix');
      await source.copy(target.path);
      copied.add(target);
    }
  } catch (_) {
    for (final f in copied) {
      if (f.existsSync()) f.deleteSync();
    }
    rethrow;
  }
  return backupPath;
}
