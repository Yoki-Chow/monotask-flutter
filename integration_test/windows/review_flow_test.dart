// Windows 桌面端回顾页取证（verify-monotask-windows 的主驱动面）。
// 判据来源：docs/features/review.md（AC-REV-n）、docs/ux/review.md（UX-REV-n）、
// docs/ui/windows/review.md（UI-REV-n）、docs/ui/windows/boxes.md（UI-BOX-5）、
// docs/features/settings.md（AC-SET-3 / AC-SET-9 经到期提醒覆盖）。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module review
// 通知中心的真实呈现（横幅、操作中心、点通知进回顾）集成测试驱动不了：
// 这里断言提交给通知通道的标题与正文，Release 人工点通知补全 UX-REV-8。
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/review_cycle.dart';
import 'package:monotask/notifications/review_notification_channels.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton;

import 'harness.dart';

void main() {
  windowsBinding();

  /// 短枚举下拉的选项流：先点开 `select-<key>` 触发器再点 ShadOption。
  Future<void> pickOption(WidgetTester tester, String key, String value) async {
    await tapAndWait(tester, find.byKey(Key('select-$key')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('choice-$key-$value')));
    await settle(tester);
  }

  Future<void> openReview(WidgetTester tester) async {
    // 2026-12-07 侧栏改版：回顾入口是侧栏「沉淀」分区的「回顾」（nav-review）。
    await tapAndWait(tester, find.byKey(const Key('nav-review')));
    await settle(tester);
    expect(find.byKey(const Key('route-review')), findsOneWidget);
  }

  /// 直写 someday 之后的稳健前置：二开库直写不触发 drift 的表更新通知，
  /// 侧栏「沉淀」分区计数又常驻订阅 watchSomeday（挂载时的取数会一直留在
  /// 活跃缓存里，后挂的页面只会拿到旧快照）。这里经收集面板做一次 App 侧
  /// 写入，task_items 表更新让 drift 重取所有活跃流，直写条目才进得了回顾。
  Future<void> captureItemToRefreshStreams(WidgetTester tester, String title) async {
    if (find.byKey(const Key('capturePanelCollapsed')).evaluate().isNotEmpty) {
      await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    }
    await tester.enterText(find.byKey(const Key('titleField')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, inList('inboxList', title), reason: 'App 侧写入刷新 drift 流');
  }

  Future<void> openSettingsCategory(WidgetTester tester, String id) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('settings-category-$id')));
    await settle(tester);
  }

  testWidgets('UX-REV-1 + UI-REV-1 + UI-REV-2 + UI-REV-3：进入回顾：页头、范围分段、周期行（从未回顾）、四节与进度', (
    tester,
  ) async {
    await launchApp(tester);
    await openReview(tester);

    expect(inRoute('review', find.text('回顾')), findsOneWidget);
    expect(inRoute('review', find.text('全部盒子')), findsOneWidget);
    expect(inRoute('review', find.text('自定义')), findsOneWidget);
    expect(find.byKey(const Key('reviewScope-all')), findsOneWidget);
    expect(find.byKey(const Key('reviewScope-custom')), findsOneWidget);
    expect(
      tester
          .widget<ShadButton>(find.byKey(const Key('finishReview')))
          .onPressed,
      isNotNull,
      reason: '四节非空时完成回顾可用',
    );
    expect(
      inRoute('review', find.text('每周五 09:00 · 从未回顾')),
      findsOneWidget,
      reason: 'UI-REV-2 默认每周，meta 未写时从未回顾',
    );
    expect(
      inRoute('review', find.text('本次已翻阅 0 / 4 节')),
      findsOneWidget,
    );
    for (final section in ['今日行动', '等待中', '项目进度', '未来可能会 · 一键升级']) {
      expect(inRoute('review', find.text(section)), findsOneWidget);
    }
    // UI-REV-9 someday 行内操作文案。
    expect(inRoute('review', find.text('升级为行动')), findsWidgets);
    expect(inRoute('review', find.text('升级为项目')), findsWidgets);
    expect(inRoute('review', find.text('回炉')), findsWidgets);
    expect(
      inRoute('review', find.text('回复张老师关于家长会的事')),
      findsOneWidget,
    );
    expect(inRoute('review', find.text('等装修队回报价单')), findsOneWidget);
    expect(inRoute('review', find.text('学吉他')), findsOneWidget);
    expect(inRoute('review', find.text('把阳台改造成小花园')), findsOneWidget);
    expect(inRoute('review', find.textContaining('换新笔记本电脑')), findsOneWidget);
    await shot(tester, 'review-01-enter');
  });

  testWidgets('UX-REV-2 + UI-REV-3：标记四节已翻阅，可取消（进度计数 4/4 → 3/4）', (tester) async {
    await launchApp(tester);
    await openReview(tester);
    for (final section in ['今日行动', '等待中', '项目进度', '未来可能会 · 一键升级']) {
      await tester.tap(inRoute('review', find.text(section)));
      await tester.pump();
    }
    expect(
      inRoute('review', find.text('本次已翻阅 4 / 4 节')),
      findsOneWidget,
    );
    await tester.tap(inRoute('review', find.text('等待中')));
    await tester.pump();
    expect(
      inRoute('review', find.text('本次已翻阅 3 / 4 节')),
      findsOneWidget,
      reason: 'UX-REV-2 点节头可取消',
    );
  });

  testWidgets('AC-REV-2 + UX-REV-4 + UI-REV-4：升级一条未来可能会为行动：进行动列表、离开 someday 盒', (
    tester,
  ) async {
    await launchApp(tester);
    await openReview(tester);
    final db = await openDb();
    final sid = (await db.searchItems('学吉他')).single.id;
    await db.close();

    await tapAndWait(tester, find.byKey(Key('review-upgrade-action-$sid')));
    await waitUntilGone(
      tester,
      find.descendant(
        of: find.byKey(const Key('review-card')),
        matching: find.text('学吉他'),
      ),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('review-card')),
        matching: find.text('把阳台改造成小花园'),
      ),
      findsOneWidget,
      reason: '其余条目不受影响',
    );

    final db2 = await openDb();
    final upgraded = await db2.taskItemById(sid);
    await db2.close();
    expect(upgraded!.kind.name, 'action');
    expect(upgraded.status.name, 'active');

    // 界面佐证：page-back 回到进入回顾前的页面（本配方从收集页进，UX-REV-5），
    // 再进「未来可能会」确认升级后的条目已离开盒子、出现在行动列表「以后」组。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('nav-someday')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('somedayList')),
        matching: find.text('学吉他'),
      ),
      findsNothing,
    );
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('actionList')),
        matching: find.text('学吉他'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('UX-REV-4 + UX-BOX-4：升级为项目与恢复到收集：各自落库与界面佐证', (tester) async {
    await launchApp(tester);
    // 前置直写（非用户路径）：种子只有两条未来可能会，为「回炉」补一条。
    final seedDb = await openDb();
    await seedDb.createItem(kind: Kind.someday, title: '整理车库工具墙');
    await seedDb.close();
    await captureItemToRefreshStreams(tester, '回顾流刷新探针甲');

    await openReview(tester);
    final db = await openDb();
    final pid = (await db.searchItems('把阳台改造成小花园')).single.id;
    final rid = (await db.searchItems('整理车库工具墙')).single.id;
    await db.close();

    await tapAndWait(tester, find.byKey(Key('review-upgrade-project-$pid')));
    // 升级写库分两步（toInbox → classify）：等行离开 someday 节再读库，
    // 否则会读到 toInbox 已落、classify 未落的中间态。
    await waitUntilGone(tester, find.byKey(Key('review-upgrade-project-$pid')));
    final db2 = await openDb();
    final asProject = await db2.taskItemById(pid);
    await db2.close();
    expect(asProject!.kind.name, 'project');

    await tapAndWait(tester, find.byKey(Key('review-recycle-$rid')));
    await waitUntilGone(tester, find.byKey(Key('review-recycle-$rid')));
    final db3 = await openDb();
    final recycled = await db3.taskItemById(rid);
    await db3.close();
    expect(recycled!.kind.name, 'inbox');
    expect(recycled.status.name, 'inbox');

    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('projectList')),
        matching: find.text('把阳台改造成小花园'),
      ),
      findsOneWidget,
    );
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('inboxList')),
        matching: find.text('整理车库工具墙'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('UX-REV-3 + UI-REV-4 + UI-REV-8：完成一条今日行动：行消失、节空灰字、默认归档落库', (
    tester,
  ) async {
    await launchApp(tester);
    await openReview(tester);
    final db = await openDb();
    final tid = (await db.searchItems('回复张老师关于家长会的事')).single.id;
    await db.close();

    await tapAndWait(tester, find.byKey(Key('review-complete-$tid')));
    await waitUntilGone(
      tester,
      find.descendant(
        of: find.byKey(const Key('review-card')),
        matching: find.text('回复张老师关于家长会的事'),
      ),
    );
    expect(
      inRoute('review', find.text('今天没有安排行动')),
      findsOneWidget,
      reason: 'UI-REV-8 节空灰字',
    );

    final db2 = await openDb();
    final done = await db2.taskItemById(tid);
    await db2.close();
    expect(done!.status.name, 'archived', reason: '默认完成即自动归档');
  });

  testWidgets('UX-REV-5 + UI-REV-5 + UI-REV-2：完成回顾出摘要、落回顾时间与下次回顾；同一天显示「上次 0 天前」', (
    tester,
  ) async {
    await launchApp(tester);
    // 前置直写（非用户路径）：给本会话补一条未来可能会，摘要的升级数才有非零值。
    // 必须写在本页打开之前：二开库的写入不进已打开页面的流（见地图 Gotchas）。
    final seedDb = await openDb();
    await seedDb.createItem(kind: Kind.someday, title: '学用快捷指令整理照片');
    await seedDb.close();
    await captureItemToRefreshStreams(tester, '回顾流刷新探针乙');
    await openReview(tester);
    await waitFor(
      tester,
      inRoute('review', find.text('学用快捷指令整理照片')),
      reason: '直写的新 someday 在页面打开时的流快照里',
    );

    final db0 = await openDb();
    final sid = (await db0.searchItems('学用快捷指令整理照片')).single.id;
    await db0.close();
    await tapAndWait(tester, find.byKey(Key('review-upgrade-action-$sid')));

    await tapAndWait(tester, find.byKey(const Key('finishReview')));
    expect(find.byKey(const Key('review-done-card')), findsOneWidget);
    expect(inRoute('review', find.text('本次回顾完成')), findsOneWidget);
    expect(
      inRoute(
        'review',
        find.textContaining('升级 1 条未来可能会 · 完成 0 条今日行动 · 下次回顾 '),
      ),
      findsOneWidget,
      reason: 'UI-REV-5 摘要三段（N 为本会话升级数）',
    );
    expect(inRoute('review', find.text('所有盒子都已翻阅')), findsOneWidget);
    expect(inRoute('review', find.text('回顾周期到点后会再次提醒')), findsOneWidget);
    expect(inRoute('review', find.text('关闭')), findsOneWidget);
    expect(find.byKey(const Key('closeReview')), findsOneWidget);
    expect(
      inRoute('review', find.text('已完成回顾')),
      findsOneWidget,
      reason: 'UI-REV-1 完成过按钮置灰换文案',
    );
    await shot(tester, 'review-02-done');

    final db = await openDb();
    final last = int.parse((await db.metaGet('reviewLastAt'))!);
    expect(
      await db.metaGet('reviewNextAt'),
      '${nextReviewAt(last, 7)!.millisecondsSinceEpoch}',
      reason: '下次回顾时间物化进 local_meta，与显示的「下次回顾」同一个值',
    );
    await db.close();

    await tapAndWait(tester, find.byKey(const Key('closeReview')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget,
        reason: 'UX-REV-5 关闭回到进入回顾前的页面');

    // 再进回顾：同一天回顾后按文档字面显示「上次 0 天前」（UI-REV-2）。
    await openReview(tester);
    expect(
      inRoute('review', find.text('每周五 09:00 · 上次 0 天前')),
      findsOneWidget,
      reason: 'UI-REV-2 「上次 N 天前」按文档字面，同一天是 0 天前',
    );
    expect(
      inRoute('review', find.text('完成回顾')),
      findsOneWidget,
      reason: '新会话完成按钮恢复可用文案',
    );
    await shot(tester, 'review-03-cycle-0days');
  });

  testWidgets('UX-REV-7 + UI-REV-7 + UI-REV-1：切换范围分段：自定义占位说明行，切回消失', (
    tester,
  ) async {
    await launchApp(tester);
    await openReview(tester);
    await tapAndWait(tester, find.byKey(const Key('reviewScope-custom')));
    expect(find.textContaining('自定义回顾范围为占位'), findsOneWidget);
    // 四节内容不随范围变化（等待中仍在；someday 已被前面步骤升级 / 回炉空了）。
    expect(inRoute('review', find.text('等装修队回报价单')), findsOneWidget);
    expect(inRoute('review', find.text('未来可能会是空的')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('reviewScope-all')));
    expect(find.textContaining('自定义回顾范围为占位'), findsNothing);
  });

  testWidgets('UX-REV-6 + UX-SET-5 + UI-REV-2：改回顾周期周期行跟随（下拉）；打开到期提醒开关', (
    tester,
  ) async {
    await launchApp(tester);
    await openSettingsCategory(tester, 'reviewArchive');
    final scrollable = find.descendant(
      of: find.byKey(const Key('settingsScroll')),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('select-reviewCycleDays')),
      250,
      scrollable: scrollable,
    );
    await pickOption(tester, 'reviewCycleDays', '1');
    final db = await openDb();
    expect(await db.metaGet('reviewCycleDays'), '1');
    await db.close();

    // 周期行只在进入页面时读取：进回顾页看「每天 09:00」。
    await openReview(tester);
    expect(
      inRoute('review', find.text('每天 09:00 · 上次 0 天前')),
      findsOneWidget,
      reason: 'UI-REV-2 周期行跟随设置',
    );
    await shot(tester, 'review-04-cycle-daily');

    // 打开到期提醒通知（后续到期提醒步骤的前置，走真实开关）。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    await openSettingsCategory(tester, 'reviewArchive');
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-reviewNotify')),
      250,
      scrollable: scrollable,
    );
    await tapAndWait(tester, find.byKey(const Key('settings-reviewNotify')));
    final db2 = await openDb();
    expect(await db2.metaGet('reviewNotify'), '1');
    await db2.close();

    // 切回每周，给后续步骤留默认周期。
    await tester.scrollUntilVisible(
      find.byKey(const Key('select-reviewCycleDays')),
      250,
      scrollable: scrollable,
    );
    await pickOption(tester, 'reviewCycleDays', '7');
    final db3 = await openDb();
    expect(await db3.metaGet('reviewCycleDays'), '7');
    await db3.close();
  });

  // 旧「UI-BOX-5：沉淀页入口条周期文案跟随设置」测试已随 2026-12-07 文档改版
  // 删除（UI-BOX-5 底部入口条与沉淀汇总页一并取消，编号从 docs 移除）。

  testWidgets('AC-REV-1 + AC-REV-3 + AC-SET-3 + AC-SET-9 + UI-REV-10 + UX-REV-8：到期提醒：启动送达、内容、同天不重复、关闭不发、从未回顾不发', (
    tester,
  ) async {
    // 前置直写（非用户路径）：把上次回顾拨到 8 天前（下次回顾 = 昨天 09:00，已到期）。
    Future<void> setMeta(String key, String value) async {
      final db = await openDb();
      await db.metaSet(key, value);
      await db.close();
    }

    await setMeta('reviewLastAt', atDaysAgo(8));
    await setMeta('reviewNotify', '1');
    await setMeta('reviewNotifyLastSentAt', '');
    LocalNotifierChannel.resetDebugRecord();

    // 1) 到期启动：一条系统通知，标题与正文按 UI-REV-10。
    await launchApp(tester);
    expect(LocalNotifierChannel.debugLastTitle, '该回顾了');
    expect(
      LocalNotifierChannel.debugLastBody,
      '上次回顾 8 天前 · 点击开始回顾',
      reason: 'UI-REV-10 N 的算法同 UI-REV-2「上次 N 天前」',
    );
    final db = await openDb();
    expect(await db.metaGet('reviewNotifyLastSentAt'), isNotNull);
    final last = int.parse((await db.metaGet('reviewLastAt'))!);
    expect(
      await db.metaGet('reviewNextAt'),
      '${nextReviewAt(last, 7)!.millisecondsSinceEpoch}',
    );
    await db.close();

    // 2) 同一天再次启动：不重复。
    LocalNotifierChannel.resetDebugRecord();
    await launchApp(tester);
    expect(
      LocalNotifierChannel.debugLastTitle,
      isNull,
      reason: 'AC-REV-3 同一天再次启动不重复',
    );

    // 3) 提醒关闭：没有通知。
    await setMeta('reviewNotify', '0');
    LocalNotifierChannel.resetDebugRecord();
    await launchApp(tester);
    expect(LocalNotifierChannel.debugLastTitle, isNull, reason: '提醒关闭时不发');

    // 4) 从未回顾（reviewLastAt 清空）：没有通知。
    await setMeta('reviewNotify', '1');
    final db2 = await openDb();
    await (db2.delete(db2.localMeta)..where((m) => m.key.equals('reviewLastAt')))
        .go();
    await db2.close();
    LocalNotifierChannel.resetDebugRecord();
    await launchApp(tester);
    expect(
      LocalNotifierChannel.debugLastTitle,
      isNull,
      reason: '从未回顾时下次回顾时间始终在今天之后，不提醒',
    );

    // 收尾：清发送标记，恢复「开启 + 未回顾过」的干净状态。
    await setMeta('reviewNotifyLastSentAt', '');
    await shot(tester, 'review-06-after-notify');
  });
}

/// 以今天为基准的 N 天前（毫秒），供到期提醒步骤拨上次回顾时间。
String atDaysAgo(int days) {
  final now = DateTime.now();
  final d = DateTime(now.year, now.month, now.day - days, 12);
  return '${d.millisecondsSinceEpoch}';
}
