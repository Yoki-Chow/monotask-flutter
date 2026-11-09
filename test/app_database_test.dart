import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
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
    // 最小 v1 库：tags（旧形状，无 parentID）+ local_meta（beforeOpen 依赖）。
    v1.execute(
      'CREATE TABLE local_meta ("key" TEXT NOT NULL PRIMARY KEY, '
      '"value" TEXT NOT NULL)',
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
    v1.dispose();

    final migrated = AppDatabase.file(file);
    final row = await migrated.customSelect(
      'SELECT name, parentID FROM tags WHERE id = ?',
      variables: [drift.Variable.withString('t1')],
    ).getSingle();
    expect(row.read<String>('name'), '工作');
    expect(row.read<String?>('parentID'), isNull, reason: '迁移不丢行，新列默认空');
    await migrated.close();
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
