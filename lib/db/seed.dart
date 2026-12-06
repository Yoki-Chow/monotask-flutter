import 'package:drift/drift.dart' show Value;

import '../domain/app_clock.dart';
import '../domain/enums.dart';
import '../domain/transition.dart';
import 'app_database.dart';

/// 首启种子数据：只在空库且从未种过的库上跑一次（local_meta.seeded 标记）。
/// 目的是让首启界面有真实内容可看，内容全部走正式写入路径
/// （createItem + TransitionService），不绕过状态机造数。
Future<void> seedIfEmpty(AppDatabase db) async {
  final marker = await db.metaGet('seeded');
  if (marker != null) return;

  final ts = TransitionService(db);
  final now = appNow();
  final today = DateTime(now.year, now.month, now.day, 9);

  int day(int d) => today.add(Duration(days: d)).millisecondsSinceEpoch;

  // 收件箱：待判断
  await db.captureInboxItem(
    title: '给妈妈挑生日礼物',
    note: '她喜欢园艺，考虑一盆好养的兰花',
  );
  await db.captureInboxItem(title: '整理旧照片硬盘');
  await db.captureInboxItem(
    title: '研究家庭保险方案',
    note: '对比三家报价，重点看门诊报销',
  );

  // 项目与子行动
  final laptop = await db.createItem(
    kind: Kind.project,
    title: '换新笔记本电脑',
    note: '预算 8k 以内，主要写代码和剪视频',
  );
  await db.createItem(kind: Kind.action, title: '列出候选机型与评测', parentID: laptop.id);
  await db.createItem(
    kind: Kind.action,
    title: '等促销下单',
    parentID: laptop.id,
    estimatedMinutes: 20,
  );
  await db.createItem(kind: Kind.action, title: '迁移数据与旧机清理', parentID: laptop.id);

  final trip = await db.createItem(
    kind: Kind.project,
    title: '五一家庭旅行',
    note: '目的地在青岛和厦门之间选',
  );
  await db.createItem(
    kind: Kind.action,
    title: '订机票',
    parentID: trip.id,
    scheduledAt: day(2),
  );
  await db.createItem(kind: Kind.action, title: '排三天行程单', parentID: trip.id);

  // 独立行动：含今天日程与循环
  await db.createItem(
    kind: Kind.action,
    title: '回复张老师关于家长会的事',
    scheduledAt: day(0),
  );
  await db.createItem(
    kind: Kind.action,
    title: '买猫粮',
    note: '上次买的是进口冻干双拼',
    scheduledAt: day(2),
    estimatedMinutes: 30,
  );
  await db.createItem(
    kind: Kind.action,
    title: '每周复盘',
    scheduledAt: day(3),
    recurrenceDays: 7,
  );

  // 等待 / 未来可能会 / 参考资料
  await db.createItem(
    kind: Kind.waiting,
    title: '等装修队回报价单',
    note: '周三前没回复就打电话催',
  );
  await db.createItem(kind: Kind.someday, title: '学吉他');
  await db.createItem(kind: Kind.someday, title: '把阳台改造成小花园');
  await db.createItem(
    kind: Kind.reference,
    title: '证件扫描件存档',
    note: '护照、身份证、房产证，备份盘 + 云端各一份',
  );

  // 归档：走真实完成→归档链路，再把展示用 updatedAt 摊到不同月份
  final domain = await db.createItem(
    kind: Kind.action,
    title: '续订域名',
    estimatedMinutes: 10,
  );
  await ts.complete(domain.id);
  await ts.archive(domain.id);
  final checkup = await db.createItem(kind: Kind.action, title: '预约年度体检');
  await ts.complete(checkup.id);
  await ts.archive(checkup.id);
  await (db.update(db.taskItems)..where((t) => t.id.equals(domain.id))).write(
    TaskItemsCompanion(updatedAt: Value(day(-35))),
  );
  await (db.update(db.taskItems)..where((t) => t.id.equals(checkup.id))).write(
    TaskItemsCompanion(updatedAt: Value(day(-2))),
  );

  // 回收站：留一条过期内容演示
  final poster = await db.createItem(
    kind: Kind.reference,
    title: '过期的餐厅优惠海报',
  );
  await ts.trash(poster.id);

  await db.metaSet('seeded', '1');
}
