import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';

import '../domain/enums.dart';
import '../domain/hlc.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  TaskItems,
  Tags,
  ItemTags,
  Tombstones,
  SyncPeers,
  SyncLog,
  LocalMeta,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(QueryExecutor e) : super(e);

  AppDatabase.memory() : this(NativeDatabase.memory());

  AppDatabase.file(File file)
    : this(NativeDatabase.createInBackground(file));

  @override
  int get schemaVersion => 1;

  late HlcClock hlcClock;
  late String deviceId;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await _ensureDeviceId();
    },
  );

  /// deviceId 首次生成后持久化在 local_meta，重开不变（同步身份的种子）。
  Future<void> _ensureDeviceId() async {
    final existing = await (select(localMeta)
          ..where((m) => m.key.equals('deviceId')))
        .getSingleOrNull();
    if (existing != null) {
      deviceId = existing.value;
    } else {
      deviceId = const Uuid().v4();
      await into(localMeta).insert(
        LocalMetaCompanion.insert(key: 'deviceId', value: deviceId),
        mode: InsertMode.insertOrIgnore,
      );
    }
    hlcClock = HlcClock(deviceId.replaceAll('-', '').substring(0, 8));
  }

  // beforeOpen（含 deviceId/hlcClock 初始化）要等第一条查询才执行；
  // 写方法在构造 companion 前先等 open 完成。
  Future<void>? _ready;

  Future<void> ensureReady() =>
      _ready ??= customSelect('SELECT 1').get().then((_) {});

  int _nowMillis() => DateTime.now().millisecondsSinceEpoch;

  /// 收集落库：标题必填，note 可选。id/hlc/updatedAt 在此单点打标。
  Future<TaskItem> captureInboxItem({
    required String title,
    String? note,
  }) async {
    await ensureReady();
    final id = const Uuid().v4();
    await into(taskItems).insert(
      TaskItemsCompanion.insert(
        id: id,
        kind: Kind.inbox,
        title: title,
        note: Value(note),
        status: Status.inbox,
        hlc: hlcClock.tick().value,
        updatedAt: _nowMillis(),
      ),
    );
    return (await taskItemById(id))!;
  }

  Future<TaskItem?> taskItemById(String id) {
    return (select(taskItems)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// 收件箱列表：kind = inbox 且 status = inbox，新收集在前。
  Stream<List<TaskItem>> watchInbox() {
    final q = select(taskItems)
      ..where((t) => t.kind.equalsValue(Kind.inbox) & t.status.equalsValue(Status.inbox))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.id),
      ]);
    return q.watch();
  }

  Future<String?> metaGet(String key) async {
    await ensureReady();
    final row = await (select(localMeta)
          ..where((m) => m.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> metaSet(String key, String value) async {
    await ensureReady();
    await into(localMeta).insert(
      LocalMetaCompanion.insert(key: key, value: value),
      mode: InsertMode.insertOrReplace,
    );
  }
}
