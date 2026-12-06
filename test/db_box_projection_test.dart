import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/db/seed.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';

void main() {
  late AppDatabase db;
  late TransitionService ts;

  setUp(() {
    db = AppDatabase.memory();
    ts = TransitionService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('盒子投影：各 watch 只含自己 kind × status 的条目', () async {
    final action = await db.createItem(kind: Kind.action, title: 'a');
    await db.createItem(kind: Kind.waiting, title: 'w');
    await db.createItem(kind: Kind.someday, title: 's');
    await db.createItem(kind: Kind.reference, title: 'r');
    final project = await db.createItem(kind: Kind.project, title: 'p');
    final child = await db.createItem(
      kind: Kind.action,
      title: 'child',
      parentID: project.id,
    );

    final actionIds = (await db.watchActions().first).map((i) => i.id).toSet();
    expect(actionIds, containsAll([action.id, child.id]));
    expect((await db.watchWaiting().first).map((i) => i.title), ['w']);
    expect((await db.watchSomeday().first).map((i) => i.title), ['s']);
    expect((await db.watchReference().first).map((i) => i.title), ['r']);
    expect((await db.watchProjects().first).map((i) => i.title), ['p']);
    expect(
      (await db.watchChildren(project.id).first).map((i) => i.id),
      [child.id],
    );
    expect(await db.watchArchived().first, isEmpty);
    expect(await db.watchTrashed().first, isEmpty);
  });

  test('watchActions：有日程在前，无日程在后', () async {
    await db.createItem(kind: Kind.action, title: '无日程');
    await db.createItem(kind: Kind.action, title: '晚', scheduledAt: 2000);
    await db.createItem(kind: Kind.action, title: '早', scheduledAt: 1000);

    final titles = (await db.watchActions().first).map((i) => i.title).toList();
    expect(titles, ['早', '晚', '无日程']);
  });

  test('全局搜索：命中标题与正文、大小写不敏感、含归档不含垃圾箱', () async {
    final done = await db.createItem(
      kind: Kind.action,
      title: 'Passport Renewal',
      note: 'RENEW by mail',
    );
    await ts.archive((await ts.complete(done.id)).id);
    final trashedItem = await db.createItem(kind: Kind.action, title: 'renew old sofa');
    await ts.trash(trashedItem.id);

    final hits = await db.searchItems('renew');
    expect(hits.map((i) => i.id), isNot(contains(trashedItem.id)),
        reason: '垃圾箱不进搜索结果');
    expect(hits.map((i) => i.id), contains(done.id),
        reason: '归档参与搜索、大小写不敏感');
    expect((await db.searchItems('by mail')).map((i) => i.id), [done.id],
        reason: '正文命中');
  });

  int trashDaysAgo(int days) =>
      DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;

  /// 建一条已进回收站的条目，trashedAt 直写到 days 天前（门控测试的前置状态）。
  Future<String> trashedItem(String title, int daysAgo) async {
    final item = await db.createItem(kind: Kind.someday, title: title);
    await ts.trash(item.id);
    await (db.update(db.taskItems)..where((x) => x.id.equals(item.id))).write(
      TaskItemsCompanion(trashedAt: Value(trashDaysAgo(daysAgo))),
    );
    return item.id;
  }

  test('startupTrashCleanup：开启且起算已满周期才清超期条目，未超期保留（AC-SET-2/AC-BOX-6）', () async {
    await db.metaSet('trashCycleDays', '30');
    final expired = await trashedItem('超期', 31);
    final fresh = await trashedItem('未超期', 29);
    // 起算时刻 31 天前：本次启动已满 30 天，门开。
    await db.metaSet(
      AppDatabase.trashCleanupStartedAtKey,
      '${trashDaysAgo(31)}',
    );

    expect(await db.startupTrashCleanup(), 1);
    expect(await db.taskItemById(expired), isNull, reason: '超期条目物理清除');
    expect(await db.taskItemById(fresh), isNotNull, reason: '未超期保留');
    final tomb = await db.customSelect(
      "SELECT recordID FROM tombstones WHERE recordType = 'task_item'",
    ).get();
    expect(tomb.map((r) => r.read<String>('recordID')), [expired]);
  });

  test('startupTrashCleanup：开启未满周期不清（起算门控）', () async {
    await db.metaSet('trashCycleDays', '30');
    final expired = await trashedItem('超期', 31);
    await db.metaSet(
      AppDatabase.trashCleanupStartedAtKey,
      '${trashDaysAgo(1)}',
    );

    expect(await db.startupTrashCleanup(), 0);
    expect(await db.taskItemById(expired), isNotNull);
  });

  test('startupTrashCleanup：周期开启却没有起算时刻时只记起算，不清（默认值/旧库）', () async {
    await db.metaSet('trashCycleDays', '30');
    final expired = await trashedItem('超期', 40);

    expect(await db.startupTrashCleanup(), 0);
    final startedAt = await db.metaGet(AppDatabase.trashCleanupStartedAtKey);
    expect(int.parse(startedAt!), lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch));
    expect(await db.taskItemById(expired), isNotNull, reason: '本次只记起算时刻，不清');
  });

  test('startupTrashCleanup：永不（0）不清，起算时刻残留也不清', () async {
    final item = await trashedItem('旧条目', 40);
    await db.metaSet('trashCycleDays', '0');
    await db.metaSet(
      AppDatabase.trashCleanupStartedAtKey,
      '${trashDaysAgo(90)}',
    );

    expect(await db.startupTrashCleanup(), 0);
    expect(await db.taskItemById(item), isNotNull);
  });

  test('updateItemFields：改字段并打 hlc', () async {
    final item = await db.createItem(kind: Kind.action, title: '原标题');
    final updated = await db.updateItemFields(
      item.id,
      title: const Value('新标题'),
      scheduledAt: const Value(12345),
    );
    expect(updated.title, '新标题');
    expect(updated.scheduledAt, 12345);
    expect(updated.hlc != item.hlc, isTrue, reason: 'hlc 必须前进');
  });

  test('项目回炉：kind/status 回收件箱、子行动挂载脱离且打 hlc', () async {
    final project = await db.createItem(kind: Kind.project, title: 'P');
    final child = await db.createItem(
      kind: Kind.action,
      title: 'C',
      parentID: project.id,
    );

    final back = await ts.toInbox(project.id);

    expect(back.kind, Kind.inbox);
    expect(back.status, Status.inbox);
    final reloadedChild = await db.taskItemById(child.id);
    expect(reloadedChild!.parentID, isNull, reason: '子行动脱离挂载');
    expect(reloadedChild.hlc != child.hlc, isTrue, reason: '脱离也是数据变更');
  });

  test('种子数据：空库首跑种满、重复调用幂等', () async {
    await seedIfEmpty(db);

    final inbox = await db.watchInbox().first;
    final projects = await db.watchProjects().first;
    final actions = await db.watchActions().first;

    expect(inbox.length, 3, reason: '待判断收件');
    expect(projects.map((p) => p.title),
        containsAll(['换新笔记本电脑', '五一家庭旅行']));
    expect(actions.where((a) => a.parentID == null).length, 3,
        reason: '独立行动 3 条');
    expect(actions.where((a) => a.recurrenceDays == 7).length, 1,
        reason: '循环行动 1 条');
    expect((await db.watchWaiting().first).length, 1);
    expect((await db.watchSomeday().first).length, 2);
    expect((await db.watchReference().first).length, 1);
    expect((await db.watchArchived().first).length, 2);
    expect((await db.watchTrashed().first).length, 1);

    final laptop = projects.firstWhere((p) => p.title == '换新笔记本电脑');
    expect((await db.watchChildren(laptop.id).first).length, 3);

    await db.captureInboxItem(title: '判断后再来一条');
    await seedIfEmpty(db);
    expect((await db.watchInbox().first).length, 4, reason: '幂等：不再种');
  });
}
