import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';

import '../domain/app_clock.dart';
import '../domain/defaults.dart';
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
  /// 当前 schema 版本：迁移备份在库打开前就要拿到目标版本，
  /// 实例 getter 之上再给一个常量单点（main.dart 与测试都用它）。
  static const int currentSchemaVersion = 3;

  AppDatabase(super.e);

  AppDatabase.memory() : this(NativeDatabase.memory());

  AppDatabase.file(File file)
    : this(NativeDatabase.createInBackground(file));

  @override
  int get schemaVersion => currentSchemaVersion;

  late HlcClock hlcClock;
  late String deviceId;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // v2：tags 补 parentID（两级分组父子边），已有库 ALTER 即达。
        await m.addColumn(tags, tags.parentID);
      }
      if (from < 3) {
        // v3：task_items 补 spawnedFromID / archivedAt / statusBeforeTrash
        // （见 contracts/schema.md，2026-12-07 已确认）。旧数据三列为空；
        // 升级前备份已在 main() 落盘（migration_backup.dart），到这里才动库。
        await m.addColumn(taskItems, taskItems.spawnedFromID);
        await m.addColumn(taskItems, taskItems.archivedAt);
        await m.addColumn(taskItems, taskItems.statusBeforeTrash);
      }
    },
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
      // insertOrIgnore 会被并发首开的另一实例抢先落库忽略；重读库内值，
      // 内存身份与库内一致，HLC nodeId 不随实例漂移（issue #94）。
      final stored = await (select(localMeta)
            ..where((m) => m.key.equals('deviceId')))
          .getSingle();
      deviceId = stored.value;
    }
    hlcClock = HlcClock(deviceId.replaceAll('-', '').substring(0, 8));
  }

  // beforeOpen（含 deviceId/hlcClock 初始化）要等第一条查询才执行；
  // 写方法在构造 companion 前先等 open 完成。
  Future<void>? _ready;

  Future<void> ensureReady() =>
      _ready ??= customSelect('SELECT 1').get().then((_) {});

  int _nowMillis() => appNow().millisecondsSinceEpoch;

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

  /// 收件箱一次性快照（判断队列进入时冻结，判断中的新收集不插队）；与 watchInbox 同序。
  Future<List<TaskItem>> inboxSnapshot() {
    final q = select(taskItems)
      ..where((t) => t.kind.equalsValue(Kind.inbox) & t.status.equalsValue(Status.inbox))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.id),
      ]);
    return q.get();
  }

  // —— 盒子投影：盒子是 kind × status 的视图，不是独立容器（schema.md）——

  /// 活跃原子行动，按日程在前、无日程在后。
  Stream<List<TaskItem>> watchActions() {
    final q = select(taskItems)
      ..where((t) => t.kind.equalsValue(Kind.action) & t.status.equalsValue(Status.active))
      ..orderBy([
        (t) => OrderingTerm(
          expression: t.scheduledAt,
          mode: OrderingMode.asc,
          nulls: NullsOrder.last,
        ),
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  Stream<List<TaskItem>> watchWaiting() {
    return _watchKind(Kind.waiting);
  }

  Stream<List<TaskItem>> watchSomeday() {
    return _watchKind(Kind.someday);
  }

  Stream<List<TaskItem>> watchReference() {
    return _watchKind(Kind.reference);
  }

  Stream<List<TaskItem>> _watchKind(Kind kind) {
    final q = select(taskItems)
      ..where((t) => t.kind.equalsValue(kind) & t.status.equalsValue(Status.active))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 按标签筛选行动（tags.md filtering）：命中 = 直接挂标签 ∪ 父项目挂标签
  /// （项目即标签的归集语义，见 DECISIONS.md 2026-11-09）。
  /// tagIDs 为组筛选时由 TagService.filterTagIDs 展开为「组 ∪ 子标签」。
  Stream<List<TaskItem>> watchActionsTagged(Set<String> tagIDs) {
    final directTagged = existsQuery(
      selectOnly(itemTags)
        ..addColumns([itemTags.tagID])
        ..where(
          itemTags.itemID.equalsExp(taskItems.id) &
              itemTags.tagID.isIn(tagIDs),
        ),
    );
    final parentTagged = existsQuery(
      selectOnly(itemTags)
        ..addColumns([itemTags.tagID])
        ..where(
          itemTags.itemID.equalsExp(taskItems.parentID) &
              itemTags.tagID.isIn(tagIDs),
        ),
    );
    final q = select(taskItems)
      ..where((t) =>
          t.kind.equalsValue(Kind.action) &
          t.status.equalsValue(Status.active) &
          (directTagged | parentTagged))
      ..orderBy([
        (t) => OrderingTerm(
              expression: t.scheduledAt,
              mode: OrderingMode.asc,
              nulls: NullsOrder.last,
            ),
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 今日已结的行动（01-行动「今日清空 / 全部完成」横幅的判据）：
  /// kind = action、status ∈ {completed, archived}、updatedAt ≥ settledSince（当日零点）、
  /// 且日程在 dueBefore（明日零点）之前，即原本属于「今天」分组的条目。
  /// 自动归档下完成即 archived，手动归档下停在 completed，两者都算。
  Stream<List<TaskItem>> watchActionsSettledToday({
    required int settledSince,
    required int dueBefore,
  }) {
    final q = select(taskItems)
      ..where(
        (t) =>
            t.kind.equalsValue(Kind.action) &
            t.status.isIn(['completed', 'archived']) &
            t.updatedAt.isBiggerOrEqualValue(settledSince) &
            t.scheduledAt.isSmallerThanValue(dueBefore),
      )
      ..orderBy([
        (t) => OrderingTerm(expression: t.scheduledAt, mode: OrderingMode.asc),
      ]);
    return q.watch();
  }

  /// 行动的已结清条目（filters.md show-completed「已完成」组的数据源）：
  /// kind = action、status ∈ {completed, archived}，按完成时间倒序
  ///（完成时间 = archivedAt；手动归档下停在 completed 没有 archivedAt，
  /// 回退 updatedAt）。tagIDs 非空时按标签收窄，语义同 watchActionsTagged
  ///（直接挂载 ∪ 父项目挂载）。
  Stream<List<TaskItem>> watchActionsSettled({Set<String>? tagIDs}) {
    final directTagged = tagIDs == null
        ? null
        : existsQuery(
            selectOnly(itemTags)
              ..addColumns([itemTags.tagID])
              ..where(
                itemTags.itemID.equalsExp(taskItems.id) &
                    itemTags.tagID.isIn(tagIDs),
              ),
          );
    final parentTagged = tagIDs == null
        ? null
        : existsQuery(
            selectOnly(itemTags)
              ..addColumns([itemTags.tagID])
              ..where(
                itemTags.itemID.equalsExp(taskItems.parentID) &
                    itemTags.tagID.isIn(tagIDs),
              ),
          );
    final q = select(taskItems)
      ..where(
        (t) =>
            t.kind.equalsValue(Kind.action) &
            t.status.isIn(['completed', 'archived']) &
            (tagIDs == null
                ? const Constant(true)
                : (directTagged! | parentTagged!)),
      )
      ..orderBy([
        (t) => OrderingTerm(
          expression: coalesce([t.archivedAt, t.updatedAt]),
          mode: OrderingMode.desc,
        ),
      ]);
    return q.watch();
  }

  /// 按标签筛选项目：直接挂载（项目可挂标签，无父级展开）。
  Stream<List<TaskItem>> watchProjectsTagged(Set<String> tagIDs) {
    final tagged = existsQuery(
      selectOnly(itemTags)
        ..addColumns([itemTags.tagID])
        ..where(
          itemTags.itemID.equalsExp(taskItems.id) &
              itemTags.tagID.isIn(tagIDs),
        ),
    );
    final q = select(taskItems)
      ..where((t) =>
          t.kind.equalsValue(Kind.project) &
          t.status.isNotIn(['archived', 'trashed']) &
          tagged)
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 项目列表：kind = project 且 status 非 archived/trashed（projects.md）。
  Stream<List<TaskItem>> watchProjects() {
    final q = select(taskItems)
      ..where((t) =>
          t.kind.equalsValue(Kind.project) &
          t.status.isNotIn(['archived', 'trashed']))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 项目的活跃子行动。
  Stream<List<TaskItem>> watchChildren(String projectID) {
    final q = select(taskItems)
      ..where((t) =>
          t.parentID.equals(projectID) &
          t.kind.equalsValue(Kind.action) &
          t.status.equalsValue(Status.active))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 项目的子行动（04-项目 详情卡：活跃在前，已结清的跟在后面灰显带勾）。
  /// 已结清 = status ∈ {completed, archived}（filters.md show-completed 的口径）：
  /// 开启档连自动归档下已进归档的也列出（AC-PRJ-6），关闭档由 UI 过滤到只剩 active。
  Stream<List<TaskItem>> watchProjectChildren(String projectID) {
    final q = select(taskItems)
      ..where((t) =>
          t.parentID.equals(projectID) &
          t.kind.equalsValue(Kind.action) &
          t.status.isIn(['active', 'completed', 'archived']))
      ..orderBy([
        (t) => OrderingTerm(expression: t.status, mode: OrderingMode.asc),
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 全部项目的子行动计数（04-项目 列表行 5/9 与行内进度条）。
  /// done 数完成过的子行动：completed 与 archived 都算（projects.md 子行动计数，
  /// 归档方式不影响 done，AC-PRJ-8）；total 数全部未删除的子行动。
  Stream<Map<String, ({int done, int total})>> watchProjectChildCounts() {
    final q = select(taskItems)
      ..where((t) =>
          t.kind.equalsValue(Kind.action) &
          t.parentID.isNotNull() &
          t.status.isNotIn(['trashed']));
    return q.watch().map((rows) {
      final byProject = <String, ({int done, int total})>{};
      for (final r in rows) {
        final cur =
            byProject[r.parentID!] ?? (done: 0, total: 0);
        byProject[r.parentID!] = (
          done: cur.done +
              ((r.status == Status.completed || r.status == Status.archived)
                  ? 1
                  : 0),
          total: cur.total + 1,
        );
      }
      return byProject;
    });
  }

  /// 归档池（archive.md 按月分组在 UI 层做）。
  Stream<List<TaskItem>> watchArchived() {
    final q = select(taskItems)
      ..where((t) => t.status.equalsValue(Status.archived))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// active 后继计数（spawnedFromID → 条数）。归档序列末端判定用
  ///（AC-ARC-7 / UI-ARC-4：恰一条的循环旧实例才可恢复）。
  Stream<Map<String, int>> watchActiveSuccessorCounts() {
    return customSelect(
      'SELECT spawnedFromID, COUNT(*) AS n FROM task_items '
      "WHERE spawnedFromID IS NOT NULL AND status = 'active' "
      'GROUP BY spawnedFromID',
      readsFrom: {taskItems},
    ).watch().map(
          (rows) => {
            for (final r in rows)
              r.data['spawnedFromID']! as String: r.data['n']! as int,
          },
        );
  }

  /// 回收站（boxes.md：全局唯一入口在沉淀页）。
  Stream<List<TaskItem>> watchTrashed() {
    final q = select(taskItems)
      ..where((t) => t.status.equalsValue(Status.trashed))
      ..orderBy([
        (t) => OrderingTerm(expression: t.trashedAt, mode: OrderingMode.desc),
      ]);
    return q.watch();
  }

  /// 详情面板单条监听。
  Stream<TaskItem?> watchTaskItem(String id) {
    final q = select(taskItems)..where((t) => t.id.equals(id));
    return q.watchSingleOrNull();
  }

  /// 全局搜索（search.md）：标题+正文，大小写不敏感，含归档、不含垃圾箱。
  /// kind 过滤 + 标签过滤（直接挂载 ∪ 父项目挂载，与列表筛选语义一致）。
  Future<List<TaskItem>> searchItems(
    String query, {
    Kind? kind,
    Set<String>? tagIDs,
  }) async {
    await ensureReady();
    final like = '%${query.toLowerCase()}%';
    Expression<bool>? tagged;
    if (tagIDs != null) {
      final direct = existsQuery(
        selectOnly(itemTags)
          ..addColumns([itemTags.tagID])
          ..where(
            itemTags.itemID.equalsExp(taskItems.id) &
                itemTags.tagID.isIn(tagIDs),
          ),
      );
      final viaParent = existsQuery(
        selectOnly(itemTags)
          ..addColumns([itemTags.tagID])
          ..where(
            itemTags.itemID.equalsExp(taskItems.parentID) &
                itemTags.tagID.isIn(tagIDs),
          ),
      );
      tagged = direct | viaParent;
    }
    final q = select(taskItems)
      ..where((t) =>
          t.status.isNotIn(['trashed']) &
          (t.title.lower().like(like) | t.note.lower().like(like)) &
          (kind == null
              ? const Constant(true)
              : t.kind.equalsValue(kind)) &
          (tagged ?? const Constant(true)))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);
    return q.get();
  }

  /// 通用建条工厂：captureInboxItem 之外的落库入口（项目、子行动、等待等）。
  /// kind/status 的后续变更一律走 TransitionService，不在此处改状态。
  Future<TaskItem> createItem({
    required Kind kind,
    required String title,
    String? note,
    String? parentID,
    int? scheduledAt,
    int? estimatedMinutes,
    int? recurrenceDays,
  }) async {
    await ensureReady();
    final id = const Uuid().v4();
    await into(taskItems).insert(
      TaskItemsCompanion.insert(
        id: id,
        kind: kind,
        title: title,
        note: Value(note),
        parentID: Value(parentID),
        status: Status.active,
        scheduledAt: Value(scheduledAt),
        estimatedMinutes: Value(estimatedMinutes),
        recurrenceDays: Value(recurrenceDays),
        hlc: hlcClock.tick().value,
        updatedAt: _nowMillis(),
      ),
    );
    return (await taskItemById(id))!;
  }

  /// 编辑字段（详情页）：不碰 kind/status（迁移走 TransitionService），打 hlc。
  Future<TaskItem> updateItemFields(
    String id, {
    Value<String> title = const Value.absent(),
    Value<String?> note = const Value.absent(),
    Value<int?> scheduledAt = const Value.absent(),
    Value<int?> estimatedMinutes = const Value.absent(),
    Value<int?> recurrenceDays = const Value.absent(),
  }) async {
    await ensureReady();
    await (update(taskItems)..where((t) => t.id.equals(id))).write(
      TaskItemsCompanion(
        title: title,
        note: note,
        scheduledAt: scheduledAt,
        estimatedMinutes: estimatedMinutes,
        recurrenceDays: recurrenceDays,
        hlc: Value(hlcClock.tick().value),
        updatedAt: Value(_nowMillis()),
      ),
    );
    return (await taskItemById(id))!;
  }

  /// 回收站自动清理的起算时刻 meta key（settings.md 垃圾箱自动清理）。
  /// 空串 = 无起算时刻（关闭后再开启前的作废态）。
  static const trashCleanupStartedAtKey = 'trashCleanupStartedAt';

  /// 启动时自动清理（settings.md 垃圾箱自动清理）：清理只在启动时执行，
  /// 要同时满足自动清理开启 + 从起算时刻到本次启动已满当前周期天数；
  /// 满足后物理清除「进回收站已超过当前周期天数」的条目，未超期保留。
  /// 周期处于开启状态却没有起算时刻时（默认值、旧版本升上来的库），
  /// 本次启动只记下起算时刻，不清理。周期 0（永不）= 关闭，不清。
  /// 手动「清空回收站」不受门控（purgeAllTrashed）。返回本次物理清除的条数。
  Future<int> startupTrashCleanup() async {
    await ensureReady();
    final cycle =
        int.tryParse(await metaGet('trashCycleDays') ?? '') ??
        defaultTrashCycleDays;
    if (cycle <= 0) return 0;
    final startedAt = int.tryParse(
      await metaGet(trashCleanupStartedAtKey) ?? '',
    );
    final now = _nowMillis();
    if (startedAt == null) {
      await metaSet(trashCleanupStartedAtKey, '$now');
      return 0;
    }
    final span = cycle * 24 * 60 * 60 * 1000;
    if (now - startedAt < span) return 0;
    final cutoff = now - span;
    return _purgeWhere(
      (t) =>
          t.status.equalsValue(Status.trashed) &
          t.trashedAt.isSmallerThanValue(cutoff),
    );
  }

  /// 手动清空回收站（boxes.md trash）：不受起算门控，同样先留痕再物理删。
  Future<int> purgeAllTrashed() async {
    await ensureReady();
    return _purgeWhere((t) => t.status.equalsValue(Status.trashed));
  }

  Future<int> _purgeWhere(Expression<bool> Function($TaskItemsTable t) filter) {
    return transaction(() async {
      final expired = await (select(taskItems)..where(filter)).get();
      for (final item in expired) {
        await into(tombstones).insert(
          TombstonesCompanion.insert(
            recordType: 'task_item',
            recordID: item.id,
            hlc: hlcClock.tick().value,
            deletedAt: _nowMillis(),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      final ids = expired.map((i) => i.id).toSet();
      if (ids.isEmpty) return 0;
      await (delete(taskItems)..where((t) => t.id.isIn(ids))).go();
      return ids.length;
    });
  }

  // —— 标签查询（写入口在 TagService）——

  Future<Tag?> tagById(String id) {
    return (select(tags)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<Tag>> tagsForItem(String itemID) {
    final q = select(tags).join([
      innerJoin(
        itemTags,
        itemTags.tagID.equalsExp(tags.id),
        useColumns: false,
      ),
    ])
      ..where(
        itemTags.itemID.equals(itemID) &
        tags.deleted.equals(false),
      );
    return q.map((row) => row.readTable(tags)).get();
  }

  /// 存活标签全量（一次性查询；两级分组在 UI 层组装）。
  Future<List<Tag>> allTags() {
    final q = select(tags)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.isGroup, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.name),
      ]);
    return q.get();
  }

  Stream<List<Tag>> watchTags() {
    final q = select(tags)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.isGroup, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.name),
      ]);
    return q.watch();
  }

  Stream<List<Tag>> watchTagsForItem(String itemID) {
    final q = select(tags).join([
      innerJoin(
        itemTags,
        itemTags.tagID.equalsExp(tags.id),
        useColumns: false,
      ),
    ])
      ..where(
        itemTags.itemID.equals(itemID) &
        tags.deleted.equals(false),
      );
    return q.map((row) => row.readTable(tags)).watch();
  }

  /// 全部条目的标签挂载，按条目分组（行动页列表行的 #chip 用，一次监听全列表）。
  /// 按标签名排序：join 无 ORDER BY 时返回顺序不稳定，chip 顺序会随库实例变化（golden 比对因此失败过）。
  Stream<Map<String, List<Tag>>> watchTagsByItem() {
    final itemID = itemTags.itemID;
    final q = select(tags).join([
          innerJoin(itemTags, itemTags.tagID.equalsExp(tags.id), useColumns: false),
        ])
        ..addColumns([itemID])
        ..where(tags.deleted.equals(false))
        ..orderBy([OrderingTerm(expression: tags.name)]);
    return q.watch().map((rows) {
      final byItem = <String, List<Tag>>{};
      for (final row in rows) {
        byItem
            .putIfAbsent(row.read(itemID)!, () => [])
            .add(row.readTable(tags));
      }
      return byItem;
    });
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

  Future<void> metaDelete(String key) async {
    await ensureReady();
    await (delete(localMeta)..where((m) => m.key.equals(key))).go();
  }
}
