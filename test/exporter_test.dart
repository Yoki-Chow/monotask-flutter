import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/markdown_exporter.dart';
import 'package:monotask/domain/tag_service.dart';

void main() {
  late AppDatabase db;
  late Directory dir;

  setUp(() async {
    db = AppDatabase.memory();
    dir = await Directory.systemTemp.createTemp('monotask-export');
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<List<File>> mdFiles() async => (await dir.list().toList())
      .whereType<File>()
      .where((f) => f.path.endsWith('.md'))
      .toList();

  test('导出：frontmatter 全路径标签、正文为 note、垃圾箱与已删标签不导出', () async {
    final tags = TagService(db);
    final work = await tags.createTag(name: '工作', isGroup: true);
    final deep = await tags.createTag(name: '深排', parentID: work.id);
    final dead = await tags.createTag(name: '已删');

    final action = await db.createItem(
      kind: Kind.action,
      title: '写周报',
      note: '先拉数据再写结论',
    );
    await tags.attachTags(action.id, [deep.id, dead.id]);
    await tags.deleteTag(dead.id);
    await db.captureInboxItem(title: '杂念');
    final trashed = await db.createItem(kind: Kind.action, title: '扔掉我');
    await (db.update(db.taskItems)
          ..where((t) => t.id.equals(trashed.id)))
        .write(const TaskItemsCompanion(status: Value(Status.trashed)));

    final n = await MarkdownExporter(db).exportTo(dir);
    final files = await mdFiles();
    expect(n, 2);
    expect(files.length, 2, reason: '垃圾箱条目不导出');

    final actionFile = files.firstWhere(
      (f) => f.path.contains('写周报'),
    );
    final text = await actionFile.readAsString();
    expect(text, contains('title: "写周报"'));
    expect(text, contains('kind: action'));
    expect(text, contains('status: active'));
    expect(text, contains('tags: ["工作/深排"]'),
        reason: '全路径记法且 tombstone 标签不导出');
    expect(text, contains('先拉数据再写结论'), reason: '正文为 note');

    final plainFile = files.firstWhere((f) => f.path.contains('杂念'));
    final plainText = await plainFile.readAsString();
    expect(plainText, isNot(contains('tags:')),
        reason: '无标签条目不写 tags 行');
  });

  test('同名条目各成文件；exportNow 更新导出时间元数据', () async {
    await db.createItem(kind: Kind.action, title: '重复名');
    await db.createItem(kind: Kind.action, title: '重复名');

    final n = await MarkdownExporter(db).exportNow(dir);
    expect(n, 2);
    expect((await mdFiles()).length, 2, reason: 'id 后缀避免同名覆盖');
    expect(await db.metaGet('lastExportAt'), isNotNull);
    expect(await db.metaGet('lastExportDay'), isNotNull);
  });

  test('自动导出：当日只跑一次，第二次为 0 且不再产出', () async {
    await db.createItem(kind: Kind.action, title: '自动导出条目');
    await db.metaSet('exportDir', dir.path);

    final exporter = MarkdownExporter(db);
    final first = await exporter.autoExportIfDue();
    expect(first, 1);
    expect((await mdFiles()).length, 1);

    for (final f in await mdFiles()) {
      await f.delete();
    }
    final second = await exporter.autoExportIfDue();
    expect(second, 0, reason: '当日已导出不再跑');
    expect(await mdFiles(), isEmpty);

    await db.metaSet('autoExport', '0');
    await db.metaSet('lastExportDay', '2000-01-01');
    expect(await exporter.autoExportIfDue(), 0, reason: '开关关闭不跑');
  });
}
