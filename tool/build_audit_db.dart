// 审计测试库构建器：拷贝一份现有库，按正式写入路径（createItem /
// TransitionService / TagService）扩充数据，让每个页面和状态都有内容可看。
// 源库不改动；目标库总是被源库覆盖后重建。源库本身已是扩充库（带
// auditExpanded 标记）时只拷贝不再扩充，避免叠加。
//
// 用法（app/flutter 下）：
//   dart run tool/build_audit_db.dart --from <源库> --to <目标库>
// Windows 上 sqlite3.dll 需在 PATH（如 build\windows\x64\runner\Debug）。
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';

const _marker = 'auditExpanded';

Future<void> main(List<String> args) async {
  final from = _arg(args, 'from');
  final to = _arg(args, 'to');
  if (from == null || to == null) {
    stderr.writeln(
      '用法: dart run tool/build_audit_db.dart --from <源库> --to <目标库>',
    );
    exit(64);
  }
  final source = File(from);
  if (!source.existsSync()) {
    stderr.writeln('源库不存在: $from');
    exit(66);
  }
  final target = File(to);
  await target.parent.create(recursive: true);
  await source.copy(target.path);

  final db = AppDatabase.file(target);
  await db.ensureReady();
  if (await db.metaGet(_marker) != null) {
    stderr.writeln('源库已是扩充库（$_marker），只拷贝不扩充: $from');
    await db.close();
    exit(0);
  }
  await expand(db);
  await db.metaSet(_marker, '1');
  await summarize(db);
  await db.close();
}

String? _arg(List<String> args, String name) {
  for (final a in args) {
    if (a.startsWith('--$name=')) return a.substring(name.length + 3);
  }
  return null;
}

Future<void> expand(AppDatabase db) async {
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

  Future<TaskItem> action(
    String title, {
    String? note,
    String? parentID,
    int? scheduledAt,
    int? est,
    int? rec,
    int? updatedAt,
  }) async {
    final item = await db.createItem(
      kind: Kind.action,
      title: title,
      note: note,
      parentID: parentID,
      scheduledAt: scheduledAt,
      estimatedMinutes: est,
      recurrenceDays: rec,
    );
    if (updatedAt != null) await touch(item.id, updatedAt: updatedAt);
    return item;
  }

  // ---- 收件箱：长短标题、中英混排、emoji、时间跨度 ----
  final inbox = [
    (
      '整理 2026 年家庭照片并按月份归档到 NAS，顺便清理重复的 RAW 文件',
      '大概 6000 张，先按月份分文件夹再去重；NAS 共享路径 \\\\nas\\photos',
      ago(const Duration(hours: 2)),
    ),
    (
      'Research mechanical keyboard switches: linear vs tactile, which ones fit MX boards',
      null,
      ago(const Duration(hours: 5)),
    ),
    (
      '给团队写季度回顾邮件并约下季度的 planning 🎉',
      '要点：三个发布、两次事故复盘、下季度 OKR 草稿',
      ago(const Duration(days: 1)),
    ),
    ('预约牙医', null, ago(const Duration(days: 3))),
    (
      '读《Designing Data-Intensive Applications》第 8 章并做笔记',
      null,
      ago(const Duration(days: 10)),
    ),
    ('修阳台水龙头滴水', '先关总阀再拆', ago(const Duration(days: 20))),
  ];
  for (final (title, note, updatedAt) in inbox) {
    final item = await db.captureInboxItem(title: title, note: note);
    await touch(item.id, updatedAt: updatedAt);
  }

  // ---- 行动：逾期 / 今天三段 / 明天 / 本周 / 循环 / 无日程 ----
  await action('交物业费和停车费', scheduledAt: at(-1, 10), est: 15);
  await action('晨会', scheduledAt: at(0, 9), est: 15, rec: 1);
  final weekly = await action('写本周周报', scheduledAt: at(0, 14), est: 45);
  final call = await action('给爸妈打电话', scheduledAt: at(0, 20), est: 30);
  await action(
    '和产品、设计、后端一起过一遍下个季度的路线图，确认优先级和负责人，然后写成会议纪要发给所有相关同事',
    note: '需要提前准备：上季度复盘、本季度数据、待决策清单',
    scheduledAt: at(1, 10),
    est: 120,
  );
  await action(
    'Review PR #482: migrate inbox polling to StreamBuilder and drop the timer',
    scheduledAt: at(3, 15),
    est: 60,
  );
  await action('庆祝 v0.3 发布 🎉', scheduledAt: at(6, 18));
  await action('双周 1:1 with manager', scheduledAt: at(2, 11), rec: 14);
  final fee = await action('换身份证照片（到期前 3 个月）', est: 60);
  await action('整理书桌和文件抽屉', updatedAt: ago(const Duration(days: 2)));
  await action('回复小区业主群关于电梯维修分摊的讨论', updatedAt: ago(const Duration(days: 12)));

  // 今日已结（横幅「今日清空」判据）。
  final jog = await action('晨跑 5km', scheduledAt: at(0, 7));
  await ts.complete(jog.id);
  final hr = await action('回复 HR 关于年假结算的问题', scheduledAt: at(0, 9));
  await ts.complete(hr.id);
  final expense = await action('提交上周报销单', scheduledAt: at(0, 10));
  await ts.complete(expense.id);
  await ts.archive(expense.id);

  // ---- 等待 / 未来可能会 / 参考资料 ----
  final waitClient = await db.createItem(
    kind: Kind.waiting,
    title: '等客户确认合同条款（已发第三版）',
    note: '对方说要法务看过，周五前没回复就打电话',
  );
  await touch(waitClient.id, updatedAt: ago(const Duration(days: 3)));
  final waitParcel = await db.createItem(
    kind: Kind.waiting,
    title: '等快递：显示器支架',
  );
  await touch(waitParcel.id, updatedAt: ago(const Duration(days: 1, hours: 2)));
  await db.createItem(
    kind: Kind.waiting,
    title: '等同事回 PR review comments',
    note: 'Blocker: #482',
  );

  for (final title in [
    '学 Rust 并写一个小工具',
    '去冰岛看极光',
    '做一个关于个人知识管理的播客，先录三期试试',
    'learn fingerstyle guitar',
  ]) {
    await db.createItem(kind: Kind.someday, title: title);
  }

  await db.createItem(
    kind: Kind.reference,
    title: 'Wi-Fi 密码与路由器管理地址',
    note: '2.4G / 5G 两套密码\n管理: 192.168.1.1\nDNS: 223.5.5.5',
  );
  await db.createItem(
    kind: Kind.reference,
    title: '常用正则速查',
    note:
        r'中文: [\u4e00-\u9fa5]'
        '\n'
        r'邮箱: ^[\w.+-]+@[\w-]+\.[\w.]+$'
        '\n'
        r'日期: \d{4}-\d{2}-\d{2}',
  );
  await db.createItem(
    kind: Kind.reference,
    title: '保险单号与客服电话',
    note: '车险 PA2026-00012345，客服 400-000-0000；家财险在合同夹第二页',
  );

  // ---- 项目：多子行动（含已完成）、长名称、空项目 ----
  final reno = await db.createItem(
    kind: Kind.project,
    title: '旧房翻新',
    note: '预算 15w，分三期：水电、硬装、软装',
  );
  for (final (title, est) in [
    ('水电改造报价对比', 120),
    ('选瓷砖和地板', 180),
    ('定橱柜方案', 90),
    ('买灯具', 60),
    ('预约开荒保洁', 20),
    ('搬家', 240),
  ]) {
    await action(title, parentID: reno.id, est: est);
  }
  for (final title in ['量房间尺寸', '出平面布局图']) {
    final done = await action(title, parentID: reno.id);
    await ts.complete(done.id);
  }
  final longProject = await db.createItem(
    kind: Kind.project,
    title: '跨部门数字化转型专项：从流程梳理、系统选型到全员上线的全流程推进计划',
    note: '涉及 6 个部门，里程碑按季度',
  );
  await action('访谈各部门负责人', parentID: longProject.id, est: 60);
  await action('输出流程现状图', parentID: longProject.id, est: 120);
  await db.createItem(kind: Kind.project, title: '空项目（无子行动）');

  // ---- 标签：两组各两子、三个独立标签（含超长名）----
  final work = await tags.createTag(name: '工作', isGroup: true);
  final clientA = await tags.createTag(name: '客户A', parentID: work.id);
  final clientB = await tags.createTag(name: '客户B', parentID: work.id);
  final life = await tags.createTag(name: '生活', isGroup: true);
  final home = await tags.createTag(name: '家', parentID: life.id);
  final health = await tags.createTag(name: '健康', parentID: life.id);
  final urgent = await tags.createTag(name: '紧急');
  final deep = await tags.createTag(name: 'deep-work');
  await tags.createTag(name: '这是一个很长很长的标签名称用来测试侧栏省略号是否正常工作');

  final laptop =
      await (db.select(db.taskItems)..where(
            (t) => t.title.equals('换新笔记本电脑') & t.kind.equalsValue(Kind.project),
          ))
          .getSingleOrNull();
  if (laptop != null) await tags.attachTags(laptop.id, [work.id, deep.id]);
  await tags.attachTags(weekly.id, [clientA.id, deep.id]);
  await tags.attachTags(call.id, [home.id]);
  await tags.attachTags(fee.id, [urgent.id]);
  await tags.attachTags(reno.id, [home.id]);
  await tags.attachTags(longProject.id, [work.id, clientB.id]);
  await tags.attachTags(jog.id, [health.id]);

  // ---- 回收站：不同 trashedAt，覆盖「N 天后清除」文案 ----
  final trashed = [
    ('过期的外卖优惠券', 1),
    ('旧版产品需求文档 v1', 10),
    ('已完成的临时脚本 backup_old.sh', 29),
    ('重复的照片备份说明', 31),
  ];
  for (final (title, days) in trashed) {
    final item = await db.createItem(kind: Kind.reference, title: title);
    await ts.trash(item.id);
    final t = today
        .subtract(Duration(days: days))
        .add(const Duration(hours: 11));
    await touch(item.id, trashedAt: t.millisecondsSinceEpoch);
  }

  // ---- 归档：跨 6 个月份，含多类 kind ----
  final archived = [
    ('action', '预约年度体检', -3),
    ('action', '续订域名', -10),
    ('someday', '尝试做 sourdough', -40),
    ('reference', '2025 年报税记录', -70),
    ('action', '换驾照照片', -100),
    ('waiting', '等上一任房东退押金', -130),
    ('action', '读完《Atomic Habits》', -200),
    ('reference', '旧手机备份路径说明', -400),
    ('action', '办理公积金提取', -400),
    ('someday', '组装一台 homelab', -400),
  ];
  for (final (kindName, title, days) in archived) {
    final kind = Kind.values.byName(kindName);
    final item = await db.createItem(kind: kind, title: title);
    await ts.complete(item.id);
    await ts.archive(item.id);
    await touch(item.id, updatedAt: at(days, 15));
  }

  // ---- 清单视图（savedViews 元数据）----
  await db.metaSet(
    'savedViews',
    jsonEncode([
      {'id': 'sv_audit_work', 'name': '工作相关', 'tagID': work.id},
      {'id': 'sv_audit_home', 'name': '家里的事', 'tagID': life.id},
      {'id': 'sv_audit_urgent', 'name': '紧急', 'tagID': urgent.id},
      {'id': 'sv_audit_all', 'name': '全部行动', 'tagID': null},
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
