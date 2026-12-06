import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';
import 'app_clock.dart';
import 'enums.dart';

/// 标签单点写入口（tags.md）：建组 / 建标签 / 重命名 / tombstone 删除 / 挂载守卫。
/// 与 TransitionService 平级：kind/status 迁移走那边，标签数据变更走这边。
/// 每次写都打 hlc + updatedAt（schema.md 改数据必打标）。
class TagService {
  final AppDatabase db;

  TagService(this.db);

  int _now() => appNow().millisecondsSinceEpoch;

  /// 建标签；isGroup = true 建组。parentID 非空时必须指向存活的组（两级封顶）。
  Future<Tag> createTag({
    required String name,
    String? parentID,
    bool isGroup = false,
  }) async {
    await db.ensureReady();
    if (isGroup && parentID != null) {
      throw StateError('组不可入组：两级封顶');
    }
    if (parentID != null) {
      final parent = await db.tagById(parentID);
      if (parent == null || !parent.isGroup || parent.deleted) {
        throw StateError('parentID 必须指向存活的组: $parentID');
      }
    }
    final id = const Uuid().v4();
    await db.into(db.tags).insert(
      TagsCompanion.insert(
        id: id,
        name: name,
        parentID: Value(parentID),
        isGroup: isGroup,
        hlc: db.hlcClock.tick().value,
        updatedAt: _now(),
      ),
    );
    return (await db.tagById(id))!;
  }

  Future<Tag> renameTag(String id, String name) async {
    await db.ensureReady();
    await (db.update(db.tags)..where((t) => t.id.equals(id))).write(
      TagsCompanion(
        name: Value(name),
        hlc: Value(db.hlcClock.tick().value),
        updatedAt: Value(_now()),
      ),
    );
    return (await db.tagById(id))!;
  }

  /// 删除 = tombstone（deleted 置位随同步报文传播），不动物理行、不动挂载。
  Future<void> deleteTag(String id) async {
    await db.ensureReady();
    await (db.update(db.tags)..where((t) => t.id.equals(id))).write(
      TagsCompanion(
        deleted: const Value(true),
        hlc: Value(db.hlcClock.tick().value),
        updatedAt: Value(_now()),
      ),
    );
  }

  /// 挂载：仅行动与项目可挂（tags.md 适用范围），标签须存活，幂等。
  Future<void> attachTags(String itemID, List<String> tagIDs) async {
    await db.ensureReady();
    if (tagIDs.isEmpty) return;
    final item = await db.taskItemById(itemID);
    if (item == null) throw StateError('task_item 不存在: $itemID');
    if (item.kind != Kind.action && item.kind != Kind.project) {
      throw StateError('仅行动与项目可挂标签，got ${item.kind}');
    }
    for (final tagID in tagIDs) {
      final tag = await db.tagById(tagID);
      if (tag == null || tag.deleted) {
        throw StateError('标签不存在或已删除: $tagID');
      }
    }
    final now = _now();
    for (final tagID in tagIDs.toSet()) {
      await db.into(db.itemTags).insert(
        ItemTagsCompanion.insert(
          itemID: itemID,
          tagID: tagID,
          hlc: db.hlcClock.tick().value,
          updatedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> detachTag(String itemID, String tagID) async {
    await db.ensureReady();
    await (db.delete(db.itemTags)
          ..where((it) => it.itemID.equals(itemID) & it.tagID.equals(tagID)))
        .go();
  }

  /// 筛选语义解析（tags.md filtering）：
  /// 组 = {自身} ∪ 存活子标签；普通标签 = {自身}；已删除标签 = 空（筛选无结果）。
  Future<Set<String>> filterTagIDs(String tagID) async {
    await db.ensureReady();
    final tag = await db.tagById(tagID);
    if (tag == null || tag.deleted) return {};
    if (!tag.isGroup) return {tag.id};
    final children = await (db.select(db.tags)
          ..where((t) => t.parentID.equals(tag.id) & t.deleted.equals(false)))
        .get();
    return {tag.id, for (final c in children) c.id};
  }

  /// 展示记法：组内子标签 #组/标签，未分组与孤儿（组已删）只写名（tags.md）。
  Future<String> displayPath(String tagID) async {
    await db.ensureReady();
    final tag = await db.tagById(tagID);
    if (tag == null) throw StateError('标签不存在: $tagID');
    final parent = tag.parentID == null ? null : await db.tagById(tag.parentID!);
    if (parent == null || parent.deleted) return '#${tag.name}';
    return '#${parent.name}/${tag.name}';
  }
}
