import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';

void main() {
  late AppDatabase db;
  late TransitionService tx;
  var now = 1700000000000;

  setUp(() {
    db = AppDatabase.memory();
    now = 1700000000000;
    tx = TransitionService(db, nowMillis: () => now);
  });

  tearDown(() async {
    await db.close();
  });

  Future<TaskItem> seedItem({
    required String id,
    Kind kind = Kind.inbox,
    Status status = Status.inbox,
    String? parentID,
    int? scheduledAt,
    int? recurrenceDays,
  }) async {
    await db.ensureReady();
    await db.into(db.taskItems).insert(
      TaskItemsCompanion.insert(
        id: id,
        kind: kind,
        title: 'T-$id',
        parentID: drift.Value(parentID),
        status: status,
        scheduledAt: drift.Value(scheduledAt),
        recurrenceDays: drift.Value(recurrenceDays),
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );
    return (await db.taskItemById(id))!;
  }

  test('classify to action: independent active action, hlc advances', () async {
    final captured = await db.captureInboxItem(title: '写周报');
    final before = captured.hlc;

    final result = await tx.classify(captured.id, const ToAction());

    expect(result.kind, Kind.action);
    expect(result.status, Status.active);
    expect(result.parentID, isNull);
    expect(result.hlc.compareTo(before), greaterThan(0));

    final inbox = await db.watchInbox().first;
    expect(inbox.where((i) => i.id == captured.id), isEmpty);
  });

  test('classify to project action: mounts under project', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(id: 'inbox-1');

    final result = await tx.classify(item.id, const ToProjectAction('proj-1'));

    expect(result.kind, Kind.action);
    expect(result.parentID, 'proj-1');
    expect(result.status, Status.active);
  });

  test('classify to waiting and someday set kind', () async {
    final a = await seedItem(id: 'w-1');
    final b = await seedItem(id: 's-1');

    expect((await tx.classify(a.id, const ToWaiting())).kind, Kind.waiting);
    expect((await tx.classify(b.id, const ToSomeday())).kind, Kind.someday);
  });

  test('classify to trash: status trashed + trashedAt stamped, kind untouched', () async {
    final item = await seedItem(id: 't-1');

    final result = await tx.classify(item.id, const ToTrash());

    expect(result.status, Status.trashed);
    expect(result.trashedAt, now);
    expect(result.kind, Kind.inbox);
  });

  test('classify rejects non-inbox items', () async {
    final item = await seedItem(id: 'x-1', kind: Kind.action, status: Status.active);
    await expectLater(
      tx.classify(item.id, const ToAction()),
      throwsA(isA<StateError>()),
    );
  });

  test('toInbox clears scheduledAt and parentID (回炉 / 撤回)', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
      scheduledAt: 12345,
    );

    final result = await tx.toInbox(item.id);

    expect(result.kind, Kind.inbox);
    expect(result.status, Status.inbox);
    expect(result.parentID, isNull);
    expect(result.scheduledAt, isNull);
    expect(result.trashedAt, isNull);
  });

  test('complete keeps parentID/scheduledAt and sets completed', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
      scheduledAt: 999,
    );

    final result = await tx.complete(item.id);

    expect(result.status, Status.completed);
    expect(result.parentID, 'proj-1');
    expect(result.scheduledAt, 999);
  });

  test('complete recurring: old → archived, new instance derived +N days, tags copied', () async {
    await db.ensureReady();
    await db.into(db.tags).insert(
      TagsCompanion.insert(
        id: 'tag-1',
        name: '在家中',
        isGroup: false,
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );
    final item = await seedItem(
      id: 'r-1',
      kind: Kind.action,
      status: Status.active,
      scheduledAt: now,
      recurrenceDays: 7,
    );
    await db.into(db.itemTags).insert(
      ItemTagsCompanion.insert(
        itemID: item.id,
        tagID: 'tag-1',
        hlc: db.hlcClock.tick().value,
        updatedAt: now,
      ),
    );

    final old = await tx.complete(item.id);
    expect(old.status, Status.archived);

    final children = await db.customSelect(
      'SELECT * FROM task_items WHERE id != ? AND title = ?',
      variables: [
        drift.Variable.withString(item.id),
        drift.Variable.withString(item.title),
      ],
    ).get();
    expect(children, hasLength(1));
    final row = children.single;
    final newId = row.read<String>('id');
    expect(newId, isNot(item.id));
    expect(row.read<String>('status'), 'active');
    expect(row.read<int>('scheduledAt'), now + 7 * 24 * 60 * 60 * 1000);
    expect(row.read<int?>('recurrenceDays'), 7);

    final tagRows = await db.customSelect(
      'SELECT tagID FROM item_tags WHERE itemID = ?',
      variables: [drift.Variable.withString(newId)],
    ).get();
    expect(tagRows.map((r) => r.read<String>('tagID')), ['tag-1']);
  });

  test('classify to project action rejects non-project target', () async {
    final notAProject = await seedItem(id: 'plain-1', kind: Kind.action, status: Status.active);
    final item = await seedItem(id: 'inbox-1');

    await expectLater(
      tx.classify(item.id, ToProjectAction(notAProject.id)),
      throwsA(isA<StateError>()),
    );
    expect((await db.taskItemById(item.id))!.status, Status.inbox,
        reason: '迁移应整体失败，收件箱条目不变');
  });

  test('complete accepts projects (archive.md 归档内容含项目)', () async {
    final project = await seedItem(id: 'p-1', kind: Kind.project, status: Status.active);

    final result = await tx.complete(project.id);

    expect(result.status, Status.completed);
    expect(result.kind, Kind.project);
  });

  test('archive only from completed; restore round-trips kind and parentID', () async {
    await seedItem(id: 'proj-1', kind: Kind.project, status: Status.active);
    final item = await seedItem(
      id: 'a-1',
      kind: Kind.action,
      status: Status.active,
      parentID: 'proj-1',
    );

    await expectLater(tx.archive(item.id), throwsA(isA<StateError>()));

    await tx.complete(item.id);
    final archived = await tx.archive(item.id);
    expect(archived.status, Status.archived);

    final restored = await tx.restore(item.id);
    expect(restored.status, Status.active);
    expect(restored.kind, Kind.action);
    expect(restored.parentID, 'proj-1');
  });

  test('trash: active ok, archived rejected, repeat idempotent', () async {
    final active = await seedItem(id: 'a-1', kind: Kind.action, status: Status.active);
    final archivedItem = await seedItem(id: 'a-2', kind: Kind.action, status: Status.archived);

    final trashed = await tx.trash(active.id);
    expect(trashed.status, Status.trashed);
    expect(trashed.trashedAt, now);

    final again = await tx.trash(active.id);
    expect(again.trashedAt, trashed.trashedAt);

    await expectLater(tx.trash(archivedItem.id), throwsA(isA<StateError>()));
  });
}
