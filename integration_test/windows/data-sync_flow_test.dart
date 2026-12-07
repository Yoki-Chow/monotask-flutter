// ignore_for_file: file_names
// P1 数据层：迁移与备份（AC-SYNC-7，docs/features/data-sync.md「迁移」两条取证）。
// 真实 main() + `--db=` 隔离库。Preconditions: 全新隔离库；第 1 条测试把它预置成
// schema v2 旧库并直写 4 条旧数据（前置直写，非用户路径：迁移验证必须有历史数据），
// 第 2 条测试在迁移后的库上继续，第 3 条测试用独立 WAL 库做备份实验，不碰主隔离库。
// Q7 追加末条：UX-SYNC-3 + UI-SHELL-9 点同步状态按钮（无动作），不依赖前面前置。
// 文件名带连字符：drive -Module data-sync 按 <模块>_flow_test.dart 找文件。
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/migration_backup.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  /// 用 fixtures/schema_v2.sql（真 v2 隔离库原样导出的 DDL）预置旧版本库，
  /// 直写 4 条旧数据后 user_version = 2，交给新版 App 走真实迁移。
  Future<void> createSchemaV2DbWithOldRows(File dbFile) async {
    final fixture = File('integration_test/windows/fixtures/schema_v2.sql');
    if (!fixture.existsSync()) {
      fail('找不到迁移夹具 ${fixture.path}（flutter test 的工作目录应为 app\\flutter）');
    }
    final raw = sqlite3.open(dbFile.path);
    raw.execute(fixture.readAsStringSync());
    final now = DateTime.now();
    final today9 = DateTime(
      now.year,
      now.month,
      now.day,
      9,
    ).millisecondsSinceEpoch;
    String hlc(int n) => '000000000000000$n-00000-a1b2c3d4';
    final stmt = raw.prepare(
      'INSERT INTO task_items (id, kind, title, note, parentID, status, '
      'scheduledAt, estimatedMinutes, recurrenceDays, trashedAt, '
      'ekEventIdentifier, hlc, updatedAt) VALUES '
      '(?, ?, ?, NULL, NULL, ?, ?, NULL, NULL, ?, NULL, ?, ?)',
    );
    final rows = <List<Object?>>[
      ['old-inbox-1', 'inbox', '旧数据-收件箱', 'inbox', null, null, hlc(1), 1],
      ['old-action-1', 'action', '旧数据-行动', 'active', today9, null, hlc(2), 2],
      [
        'old-archive-1',
        'action',
        '旧数据-已归档',
        'archived',
        null,
        null,
        hlc(3),
        3,
      ],
      [
        'old-trash-1',
        'reference',
        '旧数据-回收站',
        'trashed',
        null,
        now.millisecondsSinceEpoch,
        hlc(4),
        4,
      ],
    ];
    for (final r in rows) {
      stmt.execute(r);
    }
    stmt.close();
    raw.execute('PRAGMA user_version = 2');
    raw.close();
  }

  /// 库旁的备份主文件（`<库名>-backup-<时间戳>.sqlite`）。
  List<File> backupFilesOf(File dbFile) => dbFile.parent
      .listSync()
      .whereType<File>()
      .where(
        (f) => p
            .basename(f.path)
            .startsWith('${p.basenameWithoutExtension(dbFile.path)}-backup-'),
      )
      .toList();

  testWidgets('AC-SYNC-7 升级前自动备份可查：v2 旧库启动新版，库旁生成带时间戳备份，备份是迁移前的 v2 且行数一致', (
    tester,
  ) async {
    final dbFile = File(verifyDbPath());
    expect(dbFile.existsSync(), isFalse, reason: 'drive 应提供全新隔离库');
    await createSchemaV2DbWithOldRows(dbFile);
    final rawBefore = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
    final beforeCount =
        rawBefore.select('SELECT count(*) AS n FROM task_items').first['n']
            as int;
    rawBefore.close();

    // 启动即备份 → 迁移 → 种子 → 首帧。
    await launchApp(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);

    final backups = backupFilesOf(dbFile);
    expect(backups, hasLength(1), reason: '升级前自动备份落在库文件旁');
    final raw = sqlite3.open(backups.single.path, mode: OpenMode.readOnly);
    final rows = raw.select(
      'SELECT id, title FROM task_items ORDER BY updatedAt',
    );
    expect(rows, hasLength(beforeCount), reason: '备份行数与原库一致');
    expect(rows.first['id'], 'old-inbox-1');
    // 备份是迁移前的 v2：还没有新三列。
    expect(
      () => raw.select('SELECT archivedAt FROM task_items'),
      throwsA(anything),
      reason: '备份保留迁移前的旧 schema',
    );
    raw.close();
    await shot(tester, 'data-sync-01-migrated');
  });

  testWidgets('AC-SYNC-7 迁移后旧数据可读：四条旧条目在收集 / 行动 / 归档 / 回收站可见，三列为空，重启不再新增备份', (
    tester,
  ) async {
    final dbFile = File(verifyDbPath());
    await launchApp(tester);

    // 库已是当前版本：重启不产生第二个备份。
    expect(backupFilesOf(dbFile), hasLength(1));

    // 收集页：迁移前的收件箱旧条目。
    expect(inList('inboxList', '旧数据-收件箱'), findsOneWidget);

    // 行动页：迁移前的活跃行动（行 Key 是 task-row-<id>，id 固定）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('task-row-old-action-1')), findsOneWidget);

    // 回收站（侧栏「沉淀」分区的「回收站」）：迁移前的 trashed 条目。
    await tapAndWait(tester, find.byKey(const Key('nav-trash')));
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('trashList')),
        matching: find.text('旧数据-回收站'),
      ),
    );

    // 归档页：迁移前的 archived 条目。
    await tapAndWait(tester, find.byKey(const Key('nav-archive')));
    await settle(tester);
    expect(inRoute('archive', find.text('旧数据-已归档')), findsOneWidget);
    await shot(tester, 'data-sync-02-old-data-readable');

    // 库侧：三列存在且旧行全为空。
    final db = await openDb();
    for (final id in [
      'old-inbox-1',
      'old-action-1',
      'old-archive-1',
      'old-trash-1',
    ]) {
      final item = await db.taskItemById(id);
      expect(item, isNotNull, reason: '$id 迁移后可读');
      expect(item!.archivedAt, isNull, reason: '$id 的 archivedAt 为空');
      expect(item.spawnedFromID, isNull, reason: '$id 的 spawnedFromID 为空');
      expect(
        item.statusBeforeTrash,
        isNull,
        reason: '$id 的 statusBeforeTrash 为空',
      );
    }
    // searchItems 不含回收站条目（search.md），四条旧行用一次性 SQL 计数。
    final oldRows = await db
        .customSelect("SELECT count(*) AS n FROM task_items WHERE title LIKE '旧数据-%'")
        .getSingle();
    expect(oldRows.read<int>('n'), 4);
    await db.close();
  });

  testWidgets('AC-SYNC-7 迁移实验：带 wal 文件的旧库，备份可被 sqlite3 只读打开且行数与原库一致', (tester) async {
    final walDb = File(
      '${evidenceDir().path}${Platform.pathSeparator}db'
      '${Platform.pathSeparator}wal-experiment.sqlite',
    );
    final writer = sqlite3.open(walDb.path);
    writer.execute('PRAGMA journal_mode = WAL');
    writer.execute(
      'CREATE TABLE task_items ("id" TEXT NOT NULL PRIMARY KEY, '
      '"title" TEXT NOT NULL, "status" TEXT NOT NULL, '
      '"hlc" TEXT NOT NULL, "updatedAt" INTEGER NOT NULL)',
    );
    for (var i = 1; i <= 3; i++) {
      writer.execute(
        "INSERT INTO task_items VALUES ('wal-$i', 'wal 旧数据-$i', 'active', "
        "'000000000000000$i-00000-a1b2c3d4', $i)",
      );
    }
    writer.execute('PRAGMA user_version = 2');
    // 写入留在 wal 里（writer 不关、不 checkpoint），备份必须把 wal 一起带走。
    expect(File('${walDb.path}-wal').existsSync(), isTrue, reason: '实验前提：wal 文件在');

    final backupPath = await backupBeforeMigration(dbFile: walDb, targetVersion: 3);
    expect(backupPath, isNotNull);
    expect(File('$backupPath-wal').existsSync(), isTrue, reason: 'wal 随备份复制');

    // 备份只读可打开，行数与原库一致。
    final raw = sqlite3.open(backupPath!, mode: OpenMode.readOnly);
    final rows = raw.select('SELECT id FROM task_items ORDER BY id');
    expect(rows, hasLength(3));
    expect(rows.last['id'], 'wal-3');
    raw.close();

    writer.close();
    final original = sqlite3.open(walDb.path, mode: OpenMode.readOnly);
    final originalCount =
        original.select('SELECT count(*) AS n FROM task_items').first['n'];
    original.close();
    expect(originalCount, 3);
  });

  testWidgets('UX-SYNC-3 + UI-SHELL-9：点同步状态按钮（无动作）：路由不变、文案不变、悬停手型、不写库', (
    tester,
  ) async {
    await launchApp(tester);
    await settle(tester);

    // 展开态：sync-status 内有「仅本地」（同步状态标记本体）。
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-status')),
        matching: find.text('仅本地'),
      ),
      findsOneWidget,
    );

    // 按钮语义：鼠标移到 sync-status 上是手型光标。
    final regions = tester.widgetList<MouseRegion>(
      find.ancestor(
        of: find.byKey(const Key('sync-status')),
        matching: find.byType(MouseRegion),
      ),
    );
    expect(regions, isNotEmpty, reason: '同步状态按钮应有 MouseRegion 提供手型');
    expect(
      regions.first.cursor,
      SystemMouseCursors.click,
      reason: 'UI-SHELL-9 悬停手型（SystemMouseCursors.click）',
    );

    // 库基线：同步留痕表在点击前为空（无同步引擎）。
    final dbBefore = await openDb();
    final before = await dbBefore
        .customSelect('SELECT count(*) AS n FROM sync_log')
        .getSingle();
    await dbBefore.close();

    // 点击：同步通道实现之前无动作（2026-12-07 已确认），不弹提示。
    await tapAndWait(tester, find.byKey(const Key('sync-status')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget,
        reason: '点击后路由根不变');
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-status')),
        matching: find.text('仅本地'),
      ),
      findsOneWidget,
      reason: '点击后「仅本地」仍在',
    );
    expect(find.text('同步中'), findsNothing);
    expect(find.text('已同步'), findsNothing);
    final dbAfter = await openDb();
    final after = await dbAfter
        .customSelect('SELECT count(*) AS n FROM sync_log')
        .getSingle();
    await dbAfter.close();
    expect(
      after.read<int>('n'),
      before.read<int>('n'),
      reason: '点击不写库（sync_log 行数不变）',
    );
    await shot(tester, 'data-sync-03-sync-button-noop');
  });
}
