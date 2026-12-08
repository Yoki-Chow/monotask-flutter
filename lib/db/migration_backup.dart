import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

const _partSuffix = '.part';

Future<void> _copyToTemp(File source, File tempTarget) =>
    source.copy(tempTarget.path);

/// 测试注入拷贝动作的接缝：把 source 写到 tempTarget（备份的 `.part`
/// 临时路径）。临时名选择、字节数核对、改名、失败清理都由
/// backupBeforeMigration 负责，注入函数绕不过。
@visibleForTesting
typedef BackupFileCopy = Future<void> Function(File source, File tempTarget);

/// 迁移前备份（docs/features/data-sync.md「迁移」）：库版本低于当前
/// schemaVersion 时，先把数据库文件复制成带时间戳的备份，成功才迁移；
/// 备份或版本读取失败时抛出，调用方不得继续迁移。
///
/// 备份在 drift 打开库之前做（此刻没有任何连接在写），db 文件与
/// `-wal` / `-shm` 一起原样复制，不带 wal 的库（默认 journal 模式）只复制
/// 主文件。每个文件都先写 `*.part` 临时名再改名到位，拷贝中途崩溃只会
/// 留下可识别、下次运行会清理的 `.part`，不会留下与完整备份不可区分的
/// 截断文件。返回备份主文件路径；全新安装或已是当前版本返回 null（无需
/// 备份）。
Future<String?> backupBeforeMigration({
  required File dbFile,
  required int targetVersion,
  @visibleForTesting BackupFileCopy? copyFile,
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

  final copy = copyFile ?? _copyToTemp;
  final copied = <File>[];
  try {
    // 上次运行崩溃留下的 `.part` 是可识别的陈旧半成品，每次备份前先清掉，
    // 跑多少次、上次停在哪都收敛到同一终态。
    final stem = '${p.basenameWithoutExtension(dbFile.path)}-backup-';
    for (final entity in dbFile.parent.listSync()) {
      if (entity is File &&
          p.basename(entity.path).startsWith(stem) &&
          entity.path.endsWith(_partSuffix)) {
        entity.deleteSync();
      }
    }
    for (final suffix in ['', '-wal', '-shm']) {
      final source = File('${dbFile.path}$suffix');
      if (!source.existsSync()) continue;
      final target = File('$backupPath$suffix');
      final temp = File('${target.path}$_partSuffix');
      try {
        await copy(source, temp);
        // 字节数核对通过才改名：改名到位的备份一定是完整拷贝。
        if (temp.lengthSync() != source.lengthSync()) {
          throw FileSystemException('备份拷贝字节数不符', temp.path);
        }
        temp.renameSync(target.path);
      } on FileSystemException {
        // 临时名是半成品，拷贝中断或校验失败都不可留在备份目录里。
        if (temp.existsSync()) temp.deleteSync();
        rethrow;
      }
      copied.add(target);
    }
  } on FileSystemException {
    // 拷贝或改名失败：删掉已改名到位的文件，不留下不完整的备份。
    for (final f in copied) {
      if (f.existsSync()) f.deleteSync();
    }
    rethrow;
  }
  return backupPath;
}
