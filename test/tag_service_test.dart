import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';

void main() {
  late AppDatabase db;
  late TagService tags;

  setUp(() {
    db = AppDatabase.memory();
    tags = TagService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('建组、建未分组标签、建组内子标签，parentID 落对边', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    final home = await tags.createTag(name: '在家中');
    final deep = await tags.createTag(name: '深排', parentID: work.id);

    expect(work.isGroup, isTrue);
    expect(work.parentID, isNull);
    expect(home.parentID, isNull);
    expect(deep.parentID, work.id, reason: '子标签指向组');
    expect(deep.isGroup, isFalse);
  });

  test('组不可入组、子标签必须挂组：两级封顶', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    expect(
      () => tags.createTag(name: '嵌套', parentID: work.id, isGroup: true),
      throwsStateError,
      reason: '组入组 = 第三级',
    );
    final plain = await tags.createTag(name: '在家中');
    expect(
      () => tags.createTag(name: '深排', parentID: plain.id),
      throwsStateError,
      reason: '父不是组，挂不上',
    );
  });

  test('挂载守卫：仅行动与项目可挂，收件/未来可能会/参考资料拒绝', () async {
    final tag = await tags.createTag(name: '在家中');
    final action = await db.createItem(kind: Kind.action, title: 'a');
    final project = await db.createItem(kind: Kind.project, title: 'p');
    final inbox = await db.captureInboxItem(title: 'i');
    final someday = await db.createItem(kind: Kind.someday, title: 's');
    final reference = await db.createItem(kind: Kind.reference, title: 'r');

    await tags.attachTags(action.id, [tag.id]);
    await tags.attachTags(project.id, [tag.id]);
    for (final item in [inbox, someday, reference]) {
      expect(
        () => tags.attachTags(item.id, [tag.id]),
        throwsStateError,
        reason: '${item.kind} 不可挂标签',
      );
    }
  });

  test('attach 幂等：重复挂同一标签不产生重复行', () async {
    final tag = await tags.createTag(name: '在家中');
    final action = await db.createItem(kind: Kind.action, title: 'a');
    await tags.attachTags(action.id, [tag.id]);
    await tags.attachTags(action.id, [tag.id]);

    final attached = await db.tagsForItem(action.id);
    expect(attached.length, 1);
  });

  test('watchTagsForItem 随删除标签自动消失', () async {
    final keep = await tags.createTag(name: '在家中');
    final gone = await tags.createTag(name: '精力充沛时');
    final action = await db.createItem(kind: Kind.action, title: 'a');
    await tags.attachTags(action.id, [keep.id, gone.id]);
    expect((await db.tagsForItem(action.id)).length, 2);

    await tags.deleteTag(gone.id);
    final visible = await db.tagsForItem(action.id);
    expect(visible.map((t) => t.id), [keep.id], reason: 'tombstone 后不可见');
  });

  test('重命名标签只动自身行；组重命名不碰子标签', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    final deep = await tags.createTag(name: '深排', parentID: work.id);

    await tags.renameTag(deep.id, '深排专注');
    expect((await db.tagById(deep.id))!.name, '深排专注');

    final before = await db.tagById(deep.id);
    await tags.renameTag(work.id, '主业');
    final after = await db.tagById(deep.id);
    expect(after!.name, '深排专注', reason: '子标签名不随组变');
    expect(after.hlc, before!.hlc, reason: '组重命名不给子标签打 hlc');
  });

  test('筛选解析：组 = 挂组 ∪ 挂子标签；普通标签只含自身；排除已删子标签', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    final deep = await tags.createTag(name: '深排', parentID: work.id);
    final dead = await tags.createTag(name: '会议', parentID: work.id);
    final home = await tags.createTag(name: '在家中');
    await tags.deleteTag(dead.id);

    final byGroup = await tags.filterTagIDs(work.id);
    expect(byGroup, {work.id, deep.id}, reason: '组含自身与存活子标签');

    final byTag = await tags.filterTagIDs(home.id);
    expect(byTag, {home.id});
  });

  test('displayPath：组内子标签 #组/标签，未分组与孤儿只写名', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    final deep = await tags.createTag(name: '深排', parentID: work.id);
    final home = await tags.createTag(name: '在家中');

    expect(await tags.displayPath(deep.id), '#工作/深排');
    expect(await tags.displayPath(home.id), '#在家中');

    await tags.deleteTag(work.id);
    expect(await tags.displayPath(deep.id), '#深排', reason: '组被删后按未分组显示');
  });

  test('按标签筛选投影：直接挂载 ∪ 父项目挂载；项目投影直接挂载（tags.md filtering）', () async {
    final work = await tags.createTag(name: '工作', isGroup: true);
    final deep = await tags.createTag(name: '深排', parentID: work.id);

    final a1 = await db.createItem(kind: Kind.action, title: '挂组');
    await tags.attachTags(a1.id, [work.id]);
    final a2 = await db.createItem(kind: Kind.action, title: '挂子');
    await tags.attachTags(a2.id, [deep.id]);
    await db.createItem(kind: Kind.action, title: '无关');
    final project = await db.createItem(kind: Kind.project, title: '项目');
    await tags.attachTags(project.id, [work.id]);
    await db.createItem(kind: Kind.action, title: '子行动', parentID: project.id);

    final direct = await db.watchActionsTagged({work.id}).first;
    expect(direct.map((i) => i.title), containsAll(['挂组', '子行动']));
    expect(direct.map((i) => i.title), isNot(contains('无关')));

    final byGroup =
        await db.watchActionsTagged(await tags.filterTagIDs(work.id)).first;
    expect(byGroup.map((i) => i.title), containsAll(['挂组', '挂子', '子行动']));

    final projects = await db.watchProjectsTagged({work.id}).first;
    expect(projects.map((i) => i.title), ['项目']);
  });
}
