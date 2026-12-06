import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/db/migration_backup.dart';
import 'package:monotask/domain/enums.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    await db.close();
  });

  test('schema contains all seven contract tables', () async {
    final rows = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ).get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    for (final expected in [
      'task_items',
      'tags',
      'item_tags',
      'tombstones',
      'sync_peers',
      'sync_log',
      'local_meta',
    ]) {
      expect(names, contains(expected), reason: '$expected missing');
    }
  });

  test('captured inbox item appears in inbox watch with full fields', () async {
    final emitted = <List<TaskItem>>[];
    final sub = db.watchInbox().listen(emitted.add);

    final item = await db.captureInboxItem(title: '买牛奶', note: '下班顺路');

    await pumpEventQueue();
    expect(item.title, '买牛奶');
    expect(item.note, '下班顺路');
    expect(item.kind, Kind.inbox);
    expect(item.status, Status.inbox);
    expect(item.id, isNotEmpty);
    expect(item.hlc, isNotEmpty);

    final flat = emitted.expand((l) => l).toList();
    expect(flat.any((i) => i.id == item.id), isTrue);
    await sub.cancel();
  });

  test('kind/status land in storage as contract TEXT values', () async {
    final item = await db.captureInboxItem(title: 't');
    final row = await db.customSelect(
      'SELECT kind, status FROM task_items WHERE id = ?',
      variables: [drift.Variable.withString(item.id)],
    ).getSingle();
    expect(row.read<String>('kind'), 'inbox');
    expect(row.read<String>('status'), 'inbox');
  });

  test('hard-deleting a project sets child parentID to NULL, not cascade', () async {
    final projectId = 'p-1';
    await db.into(db.taskItems).insert(
      TaskItemsCompanion.insert(
        id: projectId,
        kind: Kind.project,
        title: '装修',
        status: Status.active,
        hlc: '0000000000000001-00000-a1b2c3d4',
        updatedAt: 1,
      ),
    );
    await db.into(db.taskItems).insert(
      TaskItemsCompanion.insert(
        id: 'a-1',
        kind: Kind.action,
        title: '量尺寸',
        parentID: drift.Value(projectId),
        status: Status.active,
        hlc: '0000000000000002-00000-a1b2c3d4',
        updatedAt: 2,
      ),
    );

    await (db.delete(db.taskItems)
          ..where((t) => t.id.equals(projectId)))
        .go();

    final child = await db.taskItemById('a-1');
    expect(child, isNotNull, reason: '子行动不得级联删除');
    expect(child!.parentID, isNull, reason: 'ON DELETE SET NULL');
  });

  test('tags 表带 parentID 列（两级分组的父子边，schema v2）', () async {
    final cols = await db.customSelect('PRAGMA table_info(tags)').get();
    final names = cols.map((r) => r.read<String>('name')).toSet();
    expect(names, contains('parentID'), reason: '两级分组需要真实父子边');
  });

  test('v1 库文件迁移到 v2：补 parentID 列且保留已有标签行', () async {
    final dir = await Directory.systemTemp.createTemp('monotask-mig');
    final file = File('${dir.path}${Platform.pathSeparator}db.sqlite');

    final v1 = sqlite3.open(file.path);
    // 最小 v1 库：task_items（v1 形状，与 v2 同形）+ tags（旧形状，无 parentID）
    // + local_meta（beforeOpen 依赖）。1→3 迁移要给两张表都补列。
    v1.execute(
      'CREATE TABLE local_meta ("key" TEXT NOT NULL PRIMARY KEY, '
      '"value" TEXT NOT NULL)',
    );
    v1.execute(
      'CREATE TABLE task_items ("id" TEXT NOT NULL PRIMARY KEY, '
      '"kind" TEXT NOT NULL, "title" TEXT NOT NULL, "note" TEXT NULL, '
      '"parentID" TEXT NULL, "status" TEXT NOT NULL, "scheduledAt" INTEGER NULL, '
      '"estimatedMinutes" INTEGER NULL, "recurrenceDays" INTEGER NULL, '
      '"trashedAt" INTEGER NULL, "ekEventIdentifier" TEXT NULL, '
      '"hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL)',
    );
    v1.execute(
      "INSERT INTO task_items (id, kind, title, status, hlc, updatedAt) VALUES "
      "('old-1', 'inbox', '旧收件条目', 'inbox', '0000000000000009-00000-a1b2c3d4', 9)",
    );
    v1.execute(
      'CREATE TABLE tags (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, '
      '"isGroup" INTEGER NOT NULL, "deleted" INTEGER NOT NULL DEFAULT 0, '
      'hlc TEXT NOT NULL, "updatedAt" INTEGER NOT NULL)',
    );
    v1.execute(
      'INSERT INTO tags (id, name, "isGroup", "deleted", hlc, "updatedAt") '
      "VALUES ('t1', '工作', 1, 0, '0000000000000001-00000-a1b2c3d4', 1)",
    );
    v1.execute('PRAGMA user_version = 1');
    v1.close();

    final migrated = AppDatabase.file(file);
    final row = await migrated.customSelect(
      'SELECT name, parentID FROM tags WHERE id = ?',
      variables: [drift.Variable.withString('t1')],
    ).getSingle();
    expect(row.read<String>('name'), '工作');
    expect(row.read<String?>('parentID'), isNull, reason: '迁移不丢行，新列默认空');
    final item = await migrated.taskItemById('old-1');
    expect(item, isNotNull, reason: '1→3 迁移不丢已有条目');
    expect(item!.spawnedFromID, isNull);
    expect(item.archivedAt, isNull);
    expect(item.statusBeforeTrash, isNull);
    await migrated.close();
    await dir.delete(recursive: true);
  });

  test('v2 库文件迁移到 v2→v3 前先落备份：备份可只读打开且旧行原样，迁移后三列为空', () async {
    final dir = await Directory.systemTemp.createTemp('monotask-mig3');
    final file = File('${dir.path}${Platform.pathSeparator}db.sqlite');
    final v2 = sqlite3.open(file.path);
    // 最小 v2 库：task_items（v2 形状，无新三列）+ local_meta（beforeOpen 依赖）。
    v2.execute(
      'CREATE TABLE local_meta ("key" TEXT NOT NULL PRIMARY KEY, '
      '"value" TEXT NOT NULL)',
    );
    v2.execute(
      'CREATE TABLE task_items ("id" TEXT NOT NULL PRIMARY KEY, '
      '"kind" TEXT NOT NULL, "title" TEXT NOT NULL, "note" TEXT NULL, '
      '"parentID" TEXT NULL, "status" TEXT NOT NULL, "scheduledAt" INTEGER NULL, '
      '"estimatedMinutes" INTEGER NULL, "recurrenceDays" INTEGER NULL, '
      '"trashedAt" INTEGER NULL, "ekEventIdentifier" TEXT NULL, '
      '"hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL)',
    );
    v2.execute(
      "INSERT INTO task_items (id, kind, title, status, hlc, updatedAt) VALUES "
      "('old-1', 'inbox', '旧数据-收件箱', 'inbox', '0000000000000001-00000-a1b2c3d4', 1), "
      "('old-2', 'action', '旧数据-行动', 'active', '0000000000000002-00000-a1b2c3d4', 2)",
    );
    v2.execute('PRAGMA user_version = 2');
    v2.close();

    // main() 的顺序：先备份，成功才打开库让 drift 迁移。
    final backupPath = await backupBeforeMigration(
      dbFile: file,
      targetVersion: AppDatabase.currentSchemaVersion,
    );
    expect(backupPath, isNotNull);
    final backup = File(backupPath!);
    expect(backup.existsSync(), isTrue, reason: '升级前自动备份可查');
    final raw = sqlite3.open(backup.path, mode: OpenMode.readOnly);
    final rows = raw.select('SELECT id, title, status FROM task_items ORDER BY id');
    expect(rows, hasLength(2), reason: '备份行数与原库一致');
    expect(rows.first['title'], '旧数据-收件箱');
    expect(rows.last['status'], 'active');
    raw.close();

    final migrated = AppDatabase.file(file);
    final cols = await migrated
        .customSelect('PRAGMA table_info(task_items)')
        .get();
    final names = cols.map((r) => r.read<String>('name')).toSet();
    expect(names, containsAll(<String>[
      'archivedAt',
      'spawnedFromID',
      'statusBeforeTrash',
    ]));
    final item = await migrated.taskItemById('old-1');
    expect(item, isNotNull, reason: '迁移后旧条目可读');
    expect(item!.archivedAt, isNull);
    expect(item.spawnedFromID, isNull);
    expect(item.statusBeforeTrash, isNull, reason: '旧数据三列为空，读取不报错');
    await migrated.close();
    await dir.delete(recursive: true);
  });

  test('backupBeforeMigration：全新安装与已是当前版本的库都不备份', () async {
    final dir = await Directory.systemTemp.createTemp('monotask-mig3-skip');
    final file = File('${dir.path}${Platform.pathSeparator}db.sqlite');

    expect(
      await backupBeforeMigration(
        dbFile: file,
        targetVersion: AppDatabase.currentSchemaVersion,
      ),
      isNull,
      reason: '库文件不存在（全新安装）',
    );

    final fresh = AppDatabase.file(file);
    await fresh.captureInboxItem(title: '新库');
    await fresh.close();
    expect(
      await backupBeforeMigration(
        dbFile: file,
        targetVersion: AppDatabase.currentSchemaVersion,
      ),
      isNull,
      reason: 'user_version 已是当前版本，无需备份',
    );
    final backups = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('-backup-'))
        .toList();
    expect(backups, isEmpty);
    await dir.delete(recursive: true);
  });

  test('backupBeforeMigration：带 wal 文件的库备份可只读打开且行数与原库一致', () async {
    final dir = await Directory.systemTemp.createTemp('monotask-mig3-wal');
    final file = File('${dir.path}${Platform.pathSeparator}wal.sqlite');
    final writer = sqlite3.open(file.path);
    writer.execute('PRAGMA journal_mode = WAL');
    writer.execute(
      'CREATE TABLE task_items ("id" TEXT NOT NULL PRIMARY KEY, '
      '"title" TEXT NOT NULL, "status" TEXT NOT NULL, '
      '"hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL)',
    );
    for (var i = 1; i <= 3; i++) {
      writer.execute(
        "INSERT INTO task_items VALUES ('old-$i', '旧数据-$i', 'active', "
        "'000000000000000$i-00000-a1b2c3d4', $i)",
      );
    }
    writer.execute('PRAGMA user_version = 2');
    // 写入留在 wal 里（不 checkpoint，writer 不关），备份须把 wal 一起带走。
    expect(File('${file.path}-wal').existsSync(), isTrue);

    final backupPath = await backupBeforeMigration(
      dbFile: file,
      targetVersion: AppDatabase.currentSchemaVersion,
    );
    expect(backupPath, isNotNull);

    writer.close();
    final original = sqlite3.open(file.path, mode: OpenMode.readOnly);
    final originalCount =
        original.select('SELECT count(*) AS n FROM task_items').first['n'];
    original.close();

    final raw = sqlite3.open(backupPath!, mode: OpenMode.readOnly);
    final rows = raw.select('SELECT id FROM task_items ORDER BY id');
    expect(rows, hasLength(originalCount), reason: '备份行数与原库一致');
    expect(rows.last['id'], 'old-3');
    raw.close();
    await dir.delete(recursive: true);
  });

  test('file-backed db persists items and deviceId across reopen', () async {
    final dir = await Directory.systemTemp.createTemp('monotask-test');
    final file = File('${dir.path}${Platform.pathSeparator}db.sqlite');

    final first = AppDatabase.file(file);
    final captured = await first.captureInboxItem(title: '持久化');
    final deviceId = first.deviceId;
    await first.close();

    final second = AppDatabase.file(file);
    final reloaded = await second.taskItemById(captured.id);

    expect(reloaded, isNotNull);
    expect(reloaded!.title, '持久化');
    expect(reloaded.hlc, captured.hlc);
    expect(second.deviceId, deviceId);
    await second.close();
    await dir.delete(recursive: true);
  });
}
