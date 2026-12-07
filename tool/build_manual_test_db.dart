// 固定测试数据生成器（P13）：为仓库主人亲手验收生成一份全新隔离库。
// 不依赖种子：AppDatabase.file 建空 schema，全部数据由本脚本写入，
// 打开库看到的就是这份固定数据集。标题带可读的编号前缀（J/A/W/S/R/P/C/ARC/T），
// 逐条核对时按前缀找。相对日期（今天、昨天、7 天前、回收站 N 天前）按生成当天算。
// 覆盖的前置状态：收件箱（判断卡用）、行动（今天 / 明天 / 以后 / 逾期 / 循环 / 已完成）、
// 等待、未来可能会、参考资料、带子行动的项目（含已完成子行动）与空项目、
// 归档（多 kind、多存放天数）、回收站（不同存放天数覆盖「N 天后清除」文案）、
// 两级标签与挂载、已保存清单视图。
// 用法（app/flutter 下）：
//   dart run tool/build_manual_test_db.dart --to <目标库路径>
// Windows 上 sqlite3.dll 需在 PATH（如 build\windows\x64\runner\Release）。
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';

Future<void> main(List<String> args) async {
  final to = _arg(args, 'to');
  if (to == null) {
    stderr.writeln('用法: dart run tool/build_manual_test_db.dart --to <目标库路径>');
    exit(64);
  }
  final target = File(to);
  if (target.existsSync()) {
    stderr.writeln('目标库已存在，不覆盖: $to（换一个路径或先删除）');
    exit(66);
  }
  await target.parent.create(recursive: true);

  final db = AppDatabase.file(target);
  await db.ensureReady();
  await build(db);
  // seeded='1' 是 App 的「库已初始化」标记：launch-release 的就绪检查读它，
  // seedIfEmpty 见 '1' 跳过，打开库时不会覆盖写入 20 条种子。
  await db.metaSet('seeded', '1');
  await summarize(db);
  await db.close();
  stdout.writeln('固定测试数据集已生成: ${target.path}');
}

String? _arg(List<String> args, String name) {
  for (final a in args) {
    if (a.startsWith('--$name=')) return a.substring(name.length + 3);
  }
  return null;
}

Future<void> build(AppDatabase db) async {
  final ts = TransitionService(db);
  final tags = TagService(db);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  int at(int d, [int h = 9]) =>
      today.add(Duration(days: d, hours: h)).millisecondsSinceEpoch;
  int ago(Duration d) => now.subtract(d).millisecondsSinceEpoch;

  Future<void> touch(
    String id, {
    int? updatedAt,
    int? trashedAt,
  }) => (db.update(db.taskItems)..where((t) => t.id.equals(id))).write(
    TaskItemsCompanion(
      updatedAt: updatedAt == null ? const Value.absent() : Value(updatedAt),
      trashedAt: trashedAt == null ? const Value.absent() : Value(trashedAt),
    ),
  );

  Future<TaskItem> item(
    String title,
    Kind kind, {
    String? note,
    String? parentID,
    int? scheduledAt,
    int? est,
    int? rec,
  }) => db.createItem(
    kind: kind,
    title: title,
    note: note,
    parentID: parentID,
    scheduledAt: scheduledAt,
    estimatedMinutes: est,
    recurrenceDays: rec,
  );

  // ---- 收件箱：判断卡的三张过卡样本（判断 → 行动 / 项目 / 未来可能会）----
  // 收件条目走 captureInboxItem（kind=inbox 且 status=inbox；createItem 会把
  // status 写成 active，收集页不显示）。
  for (final (title, note) in [
    ('J1 整理阳台漏水报修的照片', '拍于上周末，先挑三张发给物业'),
    ('J2 预约牙医复查', null),
    ('J3 研究跨城搬家的物流方案', '对比三家报价'),
  ]) {
    await db.captureInboxItem(title: title, note: note);
  }

  // ---- 行动：今天 / 明天 / 以后 / 逾期 / 循环 / 无日程 ----
  final a1 = await item('A1 交物业费和停车费', Kind.action,
      scheduledAt: at(0, 10), est: 15);
  await item('A2 打每周网球', Kind.action, scheduledAt: at(0, 19), rec: 7);
  await item('A3 取快递（书架配件）', Kind.action, scheduledAt: at(1, 11));
  final a4 = await item('A4 写十二月月度总结', Kind.action,
      scheduledAt: at(2, 14), est: 60);
  final a5 = await item('A5 整理书柜顶层', Kind.action, est: 30);
  final a6 = await item('A6 回访老客户张先生', Kind.action,
      scheduledAt: at(-1, 9), est: 20);
  final a7 = await item('A7 晨跑 5 公里', Kind.action, scheduledAt: at(0, 7));
  await ts.complete(a7.id);

  // ---- 等待 ----
  final w1 = await item('W1 等装修队回报价单', Kind.waiting,
      note: '约了三家，最后一家周三给');
  final w2 = await item('W2 等图书馆预约到馆通知', Kind.waiting);
  await touch(w1.id, updatedAt: ago(const Duration(days: 3)));
  await touch(w2.id, updatedAt: ago(const Duration(days: 1)));

  // ---- 未来可能会 / 参考资料 ----
  await item('S1 学吉他（先练前三品）', Kind.someday);
  await item('S2 把阳台改成小花园', Kind.someday, note: '先量光照时长');
  await item('R1 家庭保险单号与客服电话', Kind.reference,
      note: '车险 PA2026-00012345，客服 400-000-0000');
  await item('R2 家庭 Wi-Fi 密码', Kind.reference, note: '2.4G / 5G 两套');

  // ---- 项目：带子行动（含已完成）与空项目 ----
  final p1 = await item('P1 翻新书房', Kind.project, note: '预算 8000，12 月内完成');
  await item('C1 量书房尺寸', Kind.action, parentID: p1.id, est: 30);
  await item('C2 选书架和桌椅', Kind.action, parentID: p1.id, est: 90);
  final c3 = await item('C3 列购书清单', Kind.action, parentID: p1.id);
  await ts.complete(c3.id);
  await item('P2 空项目（无子行动）', Kind.project);

  // ---- 标签：两级分组 + 独立，挂到行动 / 项目 ----
  final work = await tags.createTag(name: '工作', isGroup: true);
  final deep = await tags.createTag(name: '深度工作', parentID: work.id);
  final client = await tags.createTag(name: '客户', parentID: work.id);
  final home = await tags.createTag(name: '在家', isGroup: true);
  final urgent = await tags.createTag(name: '紧急');
  await tags.attachTags(a6.id, [work.id, client.id]);
  await tags.attachTags(a1.id, [home.id]);
  await tags.attachTags(a5.id, [urgent.id]);
  await tags.attachTags(a4.id, [deep.id]);
  await tags.attachTags(p1.id, [home.id]);

  // ---- 回收站：不同存放天数（30 天周期下覆盖「N 天后清除」红 / 灰文案与超期）----
  final trashed = [
    ('T1 过期的外卖会员券', 1),
    ('T2 旧版简历 v1', 8),
    ('T3 已注销的宽带账单', 29),
    ('T4 重复的照片备份说明', 31),
  ];
  for (final (title, days) in trashed) {
    final t = await item(title, Kind.reference);
    await ts.trash(t.id);
    final when = today
        .subtract(Duration(days: days))
        .add(const Duration(hours: 11));
    await touch(t.id, trashedAt: when.millisecondsSinceEpoch);
  }

  // ---- 归档：多 kind、跨存放天数（原路恢复样本）----
  final archived = [
    ('ARC1 续缴家庭域名', Kind.action, -3),
    ('ARC2 旧宽带销户回执', Kind.reference, -10),
    ('ARC3 尝试做面包（放弃）', Kind.someday, -40),
  ];
  for (final (title, kind, days) in archived) {
    final a = await item(title, kind);
    await ts.complete(a.id);
    await ts.archive(a.id);
    await touch(a.id, updatedAt: at(days, 15));
  }

  // ---- 已保存清单视图（filters）：两个按标签 + 一个全部 ----
  await db.metaSet(
    'savedViews',
    jsonEncode([
      {'id': 'sv_manual_work', 'name': 'V1 工作相关', 'tagID': work.id},
      {'id': 'sv_manual_urgent', 'name': 'V2 紧急', 'tagID': urgent.id},
      {'id': 'sv_manual_all', 'name': 'V3 全部行动', 'tagID': null},
    ]),
  );
}

Future<void> summarize(AppDatabase db) async {
  final rows = await (db.select(db.taskItems)).get();
  final counts = <String, int>{};
  for (final r in rows) {
    final key = '${r.kind.name}/${r.status.name}';
    counts[key] = (counts[key] ?? 0) + 1;
  }
  final tagCount = await (db.select(db.tags)).get();
  final itemTagCount = await (db.select(db.itemTags)).get();
  stdout.writeln('task_items: ${rows.length}');
  final keys = counts.keys.toList()..sort();
  for (final k in keys) {
    stdout.writeln('  $k: ${counts[k]}');
  }
  stdout.writeln('tags: ${tagCount.length}  item_tags: ${itemTagCount.length}');
}
