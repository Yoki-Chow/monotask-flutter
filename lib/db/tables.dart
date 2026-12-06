import 'package:drift/drift.dart';

import '../domain/enums.dart';

/// task_items：全 App 唯一业务实体，五个盒子、日程、归档、垃圾箱都是它的投影。
/// 列名用 named() 钉死 contracts/schema.md 的 camelCase 拼写，
/// 否则 drift 默认 snake_case 会把 parentID 变成 parent_i_d。
class TaskItems extends Table {
  TextColumn get id => text()();
  TextColumn get kind => textEnum<Kind>()();
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();
  TextColumn get parentID => text().nullable().named('parentID')();
  TextColumn get status => textEnum<Status>()();
  IntColumn get scheduledAt => integer().nullable().named('scheduledAt')();
  IntColumn get estimatedMinutes =>
      integer().nullable().named('estimatedMinutes')();
  IntColumn get recurrenceDays =>
      integer().nullable().named('recurrenceDays')();

  /// 循环物化的后继实例指向来源实例的 id（前驱指针）；其余条目为空（schema.md）。
  TextColumn get spawnedFromID => text().nullable().named('spawnedFromID')();
  IntColumn get trashedAt => integer().nullable().named('trashedAt')();

  /// 归档时间：月度时间线的分组与排序依据；原路恢复时清空（archive.md Gotchas）。
  IntColumn get archivedAt => integer().nullable().named('archivedAt')();

  /// 进回收站前的 status：删除时写入，回收站恢复时写回并清空（schema.md）。
  TextColumn get statusBeforeTrash =>
      text().nullable().named('statusBeforeTrash')();
  TextColumn get ekEventIdentifier =>
      text().nullable().named('ekEventIdentifier')();
  TextColumn get hlc => text()();
  IntColumn get updatedAt => integer().named('updatedAt')();

  @override
  Set<Column> get primaryKey => {id};

  // 自引用外键无法用 references() 表达（构造时表实例尚不存在），
  // 契约要求物理清除项目时子行动 ON DELETE SET NULL，不级联删除。
  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (parentID) REFERENCES task_items (id) ON DELETE SET NULL',
  ];
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// 两级分组的父子边：子标签指向所属组（tags.md two-level-groups）。
  /// 组自身与未分组标签该列为空；显示记法 #组/标签 为派生，不入名。
  TextColumn get parentID => text().nullable().named('parentID')();
  BoolColumn get isGroup => boolean().named('isGroup')();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get hlc => text()();
  IntColumn get updatedAt => integer().named('updatedAt')();

  @override
  Set<Column> get primaryKey => {id};
}

class ItemTags extends Table {
  TextColumn get itemID => text().named('itemID')();
  TextColumn get tagID => text().named('tagID')();
  TextColumn get hlc => text()();
  IntColumn get updatedAt => integer().named('updatedAt')();

  @override
  Set<Column> get primaryKey => {itemID, tagID};
}

/// 物理删除前的留痕；recordType ∈ {task_item, tag, item_tag}。
class Tombstones extends Table {
  TextColumn get recordType => text().named('recordType')();
  TextColumn get recordID => text().named('recordID')();
  TextColumn get hlc => text()();
  IntColumn get deletedAt => integer().named('deletedAt')();

  @override
  Set<Column> get primaryKey => {recordType, recordID};
}

class SyncPeers extends Table {
  TextColumn get peerID => text().named('peerID')();
  TextColumn get displayName => text().nullable().named('displayName')();
  TextColumn get platform => text().nullable()();
  TextColumn get lastSyncHLC => text().nullable().named('lastSyncHLC')();
  IntColumn get lastSyncAt => integer().nullable().named('lastSyncAt')();

  @override
  Set<Column> get primaryKey => {peerID};
}

/// 合并留痕：每次同步对每条记录的动作，绝不静默丢数据的依据。
class SyncLog extends Table {
  IntColumn get seq => integer().autoIncrement()();
  IntColumn get at => integer()();
  TextColumn get direction => text()();
  TextColumn get peerID => text().nullable().named('peerID')();
  TextColumn get recordType => text().named('recordType')();
  TextColumn get recordID => text().named('recordID')();
  TextColumn get action => text()();
  TextColumn get detail => text().nullable()();
}

class LocalMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
