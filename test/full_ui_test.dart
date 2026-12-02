import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/detail/detail_pane.dart';
import 'package:monotask/ui/shared/search_field.dart';

/// 全 UI 主环取证：判断归类 → 盒子 → 完成 → 归档 / 恢复，删除两路径，
/// 项目新建/子行动/降级，设置主题切换，全局搜索
/// （features/judge|actions|projects|boxes|settings|search.md）。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    // 失败路径上 App 仍挂载时 close() 会永等（见 closeDb 注释），
    // tearDown 里 fire-and-forget，别拖死整个 suite。
    db.close().catchError((_) {}).ignore();
  });

  /// 测试体收尾：先卸载整棵 App（切断 drift stream 的活跃订阅，否则
  /// 写库后的再订阅会让 close() 在 fake async 下等一个永不到达的时刻），
  /// 再把假时钟推过 drift stream 缓存的 grace-period 后关库。
  /// 注意：DB 侧断言一律用一次性查询（taskItemById / searchItems），
  /// 不要 `await db.watchX().first`——first 取消订阅会让后续 pump 永久卡死。
  Future<void> closeDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    try {
      await db.close();
    } catch (_) {}
  }

  /// 连续 capture 可能落在同一毫秒，updatedAt 平局时按 id 排序（随机 UUID），
  /// 列表序不确定。按 seed.dart 先例回写 updatedAt 固定顺序（只动展示序，不动状态机）。
  Future<void> pinOrder(List<String> titlesOldestFirst) async {
    final base = DateTime.now().millisecondsSinceEpoch;
    for (final (i, title) in titlesOldestFirst.indexed) {
      await (db.update(
        db.taskItems,
      )..where((t) => t.title.equals(title))).write(
        TaskItemsCompanion(
          updatedAt: Value(base - (titlesOldestFirst.length - 1 - i) * 1000),
        ),
      );
    }
  }

  /// StreamBuilder 切流/新订阅的第一帧 snapshot.data 为 null（渲染成空态），
  /// drift 发射后的重绘需要再过一帧：流驱动的可见断言前统一 settle。
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    // 设计稿基准画布 1440x900：侧栏展开、详情面板可用（≤1200 会自动折叠并收起详情）。
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String label) async {
    final idx = switch (label) {
      '行动' => 0,
      '项目' => 1,
      '收集' => 2,
      '沉淀' => 3,
      _ => 4,
    };
    await tester.tap(find.byKey(Key('nav-item-$idx')));
    await settle(tester);
  }

  /// 侧栏也渲染标签名（#组 / 子标签），页面内按文字定位时限定在路由根节点下。
  Finder inRoute(String route, Finder finder) =>
      find.descendant(of: find.byKey(Key('route-$route')), matching: finder);

  testWidgets('判断主环：五选归类分流到对应盒子，跳过留收件箱，撤回回队首', (tester) async {
    await db.captureInboxItem(title: '去行动');
    await db.captureInboxItem(title: '去等待');
    await db.captureInboxItem(title: '去回收站');
    await pinOrder(['去行动', '去等待', '去回收站']); // 队列确定：去回收站 → 去等待 → 去行动

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await tester.pump();

    expect(find.byKey(const Key('judgeCard')), findsOneWidget);
    expect(find.text('去回收站'), findsOneWidget);

    await tester.tap(find.byKey(const Key('judgeSkip')));
    await tester.pump();
    expect(find.text('去等待'), findsOneWidget, reason: '跳过推进到下一张');

    await tester.tap(find.byKey(const Key('judgeToAction')));
    await tester.pump();
    expect(find.text('去行动'), findsOneWidget);

    await tester.tap(find.byKey(const Key('judgeUndo')));
    await tester.pump();
    expect(find.text('去等待'), findsOneWidget, reason: '撤回后卡片回队首');

    await tester.tap(find.byKey(const Key('judgeToWaiting')));
    await tester.pump();
    expect(find.text('去行动'), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeToTrash')));
    await settle(tester);

    expect(find.byKey(const Key('judgeCard')), findsNothing);
    expect(find.text('去回收站'), findsOneWidget, reason: '跳过的不归类');

    await go(tester, '行动');
    expect(find.text('行动列表是空的'), findsOneWidget, reason: '去行动进的是垃圾箱，行动页应空');
    await tester.tap(find.text('等待中'));
    await settle(tester);
    expect(find.text('去等待'), findsOneWidget);

    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(find.text('去行动'), findsOneWidget, reason: '判断选垃圾箱 = 删除路径一');

    await go(tester, '收集');
    await tester.tap(find.byKey(const Key('openJudge')));
    await tester.pump();
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeToAction')));
    await settle(tester);
    expect(
      find.byKey(const Key('judgeCard')),
      findsNothing,
      reason: '单张队列处理完自动退出',
    );
    await go(tester, '行动');
    expect(find.text('去回收站'), findsOneWidget, reason: '归类行动最终落在行动页');
    await closeDb(tester);
  });

  testWidgets('行动完成：自动归档下完成即出列并进归档，可恢复原路', (tester) async {
    final item = await db.createItem(kind: Kind.action, title: '买猫粮');

    await pumpApp(tester);
    await go(tester, '行动');
    expect(find.text('买猫粮'), findsOneWidget);

    await tester.tap(find.byKey(const Key('completeDot')).first);
    await settle(tester);
    expect(find.text('买猫粮'), findsNothing, reason: '完成即出行动列表');

    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxArchive')));
    await settle(tester);
    expect(find.text('买猫粮'), findsOneWidget, reason: '默认自动归档');

    await tester.tap(find.text('恢复'));
    await settle(tester);
    expect(find.text('买猫粮'), findsNothing, reason: '恢复回行动原盒');

    await go(tester, '行动');
    expect(find.text('买猫粮'), findsOneWidget);
    expect((await db.taskItemById(item.id))!.status, Status.active);
    await closeDb(tester);
  });

  testWidgets('详情页删除（删除路径二）+ 回收站恢复', (tester) async {
    final item = await db.createItem(kind: Kind.someday, title: '学吉他');
    Finder inList(String listKey) => find.descendant(
      of: find.byKey(Key(listKey)),
      matching: find.text('学吉他'),
    );

    await pumpApp(tester);
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxSomeday')));
    await settle(tester);
    expect(inList('somedayList'), findsOneWidget);
    await tester.tap(find.text('学吉他'));
    await settle(tester);
    // 详情改为右侧 sheet 滑入：等滑入动画走完再点删除按钮。
    await tester.pumpAndSettle();

    // 右栏详情仍显示该条，消失断言按盒子列表范围取证
    await tester.tap(find.byKey(const Key('detailDelete')));
    await tester.pumpAndSettle();
    expect(inList('somedayList'), findsNothing, reason: '详情删除进垃圾箱');

    await tester.tap(find.byKey(const Key('backToBoxes')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList'), findsOneWidget);

    await tester.tap(find.text('恢复'));
    await settle(tester);
    expect(inList('trashList'), findsNothing, reason: '恢复回收件箱');
    final restored = await db.taskItemById(item.id);
    expect(restored!.kind, Kind.inbox, reason: '恢复回收件箱（回炉）');
    expect(restored.status, Status.inbox);
    await closeDb(tester);
  });

  testWidgets('项目：新建 → 子行动挂载 → 降级回炉脱离', (tester) async {
    await pumpApp(tester);
    await go(tester, '项目');

    await tester.tap(find.byKey(const Key('newProject')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('promptInput')), '装修');
    await tester.pump();
    await tester.tap(find.byKey(const Key('promptConfirm')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('装修'), findsOneWidget);
    await tester.tap(find.text('装修'));
    await settle(tester);
    expect(find.text('还没有子行动'), findsOneWidget, reason: '新项目子行动为空态');

    await tester.enterText(find.byKey(const Key('newChildInput')), '量尺寸');
    await tester.pump();
    await tester.tap(find.byKey(const Key('addChild')));
    await settle(tester);
    expect(find.byKey(const Key('projectChildren')), findsOneWidget);
    expect(find.text('量尺寸'), findsOneWidget);
    final project = (await db.searchItems(
      '装修',
    )).singleWhere((p) => p.kind == Kind.project);
    final child = (await db.searchItems('量尺寸')).single;
    expect(child.parentID, project.id, reason: '子行动挂载指向项目');

    await tester.tap(find.byKey(const Key('demoteProject')));
    await settle(tester);
    expect(find.text('还没有项目'), findsOneWidget, reason: '唯一项目降级后回列表且为空态');

    final demotedChild = await db.taskItemById(child.id);
    expect(demotedChild!.parentID, isNull, reason: '项目回炉子行动脱离挂载');
    final demotedProject = await db.taskItemById(project.id);
    expect(demotedProject!.kind, Kind.inbox, reason: '项目回炉收件箱');
    expect(demotedProject.status, Status.inbox);
    await closeDb(tester);
  });

  testWidgets('设置：主题切换即时生效并持久化', (tester) async {
    await pumpApp(tester);
    await go(tester, '设置');

    await tester.tap(find.byKey(const Key('choice-themeMode-dark')));
    await tester.pump();
    expect(themeMode.value, ThemeMode.dark, reason: '即时生效');
    expect(await db.metaGet('themeMode'), 'dark', reason: '持久化到 local_meta');
    await closeDb(tester);
  });

  testWidgets('全局搜索：跨盒子命中、垃圾箱不出现', (tester) async {
    await db.captureInboxItem(title: '买牛奶', note: '下班顺路');
    final archived = await db.createItem(kind: Kind.action, title: '续订牛奶配送');
    final ts = TransitionService(db);
    await ts.archive((await ts.complete(archived.id)).id);
    final trashedItem = await db.createItem(kind: Kind.action, title: '牛奶盒子丢掉');
    await ts.trash(trashedItem.id);

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.enterText(find.byKey(const Key('globalSearch')), '牛奶');
    await settle(tester);

    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    expect(find.text('买牛奶'), findsOneWidget, reason: '收件命中');
    expect(find.text('续订牛奶配送'), findsOneWidget, reason: '归档命中');
    expect(find.text('牛奶盒子丢掉'), findsNothing, reason: '垃圾箱不进搜索');
    await closeDb(tester);
  });

  testWidgets('判断卡打标签：多选确认落库、模糊搜索命中、跳过与非行动目标不保留（tags.md 判据 1/2）', (
    tester,
  ) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final energy = await tagSvc.createTag(name: '精力充沛时');

    await db.captureInboxItem(title: '去跳过的');
    await db.captureInboxItem(title: '去等待的');
    await db.captureInboxItem(title: '去行动的');
    await pinOrder(['去跳过的', '去等待的', '去行动的']); // 队列：去行动的 → 去等待的 → 去跳过的

    await pumpApp(tester);
    await go(tester, '收集');
    await tester.tap(find.byKey(const Key('openJudge')));
    await tester.pump();

    // 第一张（去行动的）：选择器模糊搜索「家」只命中 #在家中
    await tester.tap(find.byKey(const Key('judgeTagsToggle')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('tagPickerSearch')), '家');
    await tester.pump();
    expect(
      find.byKey(Key('tagOption-${home.id}')),
      findsOneWidget,
      reason: '模糊命中 #在家中',
    );
    expect(
      find.byKey(Key('tagOption-${energy.id}')),
      findsNothing,
      reason: '「家」过滤掉 #精力充沛时',
    );

    // 清空搜索后两个都可见，多选两个并确认
    await tester.enterText(find.byKey(const Key('tagPickerSearch')), '');
    await tester.pump();
    await tester.tap(find.byKey(Key('tagOption-${home.id}')));
    await tester.pump();
    await tester.tap(find.byKey(Key('tagOption-${energy.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(
      find.byKey(Key('tagOption-${home.id}')),
      findsNothing,
      reason: '确认关闭选择器',
    );

    await tester.tap(find.byKey(const Key('judgeToAction')));
    await settle(tester);

    // 第二张（去等待的）：上一张的选择不带到本张；选了标签但归类等待 → 不落库
    await tester.tap(find.byKey(const Key('judgeTagsToggle')));
    await settle(tester);
    expect(
      find.byKey(Key('pickedTag-${home.id}')),
      findsNothing,
      reason: '跳转下一张后选择清空',
    );
    await tester.tap(find.byKey(Key('tagOption-${home.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeToWaiting')));
    await settle(tester);

    // 第三张（去跳过的）：选标签后跳过 → 不落库且推进
    await tester.tap(find.byKey(const Key('judgeTagsToggle')));
    await settle(tester);
    await tester.tap(find.byKey(Key('tagOption-${home.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    expect(
      find.byKey(const Key('judgeCard')),
      findsNothing,
      reason: '最后一张跳过后队列结束',
    );

    final byTitle = await db.searchItems('的');
    final action = byTitle.singleWhere((i) => i.title == '去行动的');
    final waiting = byTitle.singleWhere((i) => i.title == '去等待的');
    final skipped = byTitle.singleWhere((i) => i.title == '去跳过的');
    expect(
      (await db.tagsForItem(action.id)).map((t) => t.name).toSet(),
      {'在家中', '精力充沛时'},
      reason: '判断归类行动 + 已选标签 → 落库携带 2 个标签',
    );
    expect(await db.tagsForItem(waiting.id), isEmpty, reason: '等待不可挂标签');
    expect(await db.tagsForItem(skipped.id), isEmpty, reason: '跳过不保留');
    await closeDb(tester);
  });

  testWidgets('判断标签失效不阻断过卡：归类照常落库、队列推进、失效标签不挂', (tester) async {
    final tagSvc = TagService(db);
    final fragile = await tagSvc.createTag(name: '易失标签');
    await db.captureInboxItem(title: '带失效标签的卡');

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await tester.pump();

    // 选好标签确认后、归类前，标签在库侧被删除（模拟极小窗口内失效）
    await tester.tap(find.byKey(const Key('judgeTagsToggle')));
    await settle(tester);
    await tester.tap(find.byKey(Key('tagOption-${fragile.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tagSvc.deleteTag(fragile.id);

    await tester.tap(find.byKey(const Key('judgeToAction')));
    await settle(tester);

    expect(
      find.byKey(const Key('judgeCard')),
      findsNothing,
      reason: '标签挂载抛错不阻断过卡，单张队列正常退出',
    );
    final item = (await db.searchItems('带失效标签的卡')).single;
    expect(item.kind, Kind.action, reason: '归类已成功落库');
    expect(await db.tagsForItem(item.id), isEmpty, reason: '失效标签不挂载');
    await closeDb(tester);
  });

  testWidgets('详情页标签：行动可挂可摘、显示 #组/标签；收件条目无打标签入口（tags.md 判据 5）', (tester) async {
    final tagSvc = TagService(db);
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    await tagSvc.createTag(name: '深排', parentID: work.id);
    final action = await db.createItem(kind: Kind.action, title: '浇花');
    await db.captureInboxItem(title: '想学陶艺');

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.tap(find.text('浇花'));
    // 详情改为右侧 sheet 滑入：等滑入动画走完再操作详情内控件。
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('detailTags')),
      findsOneWidget,
      reason: '行动详情有标签区',
    );

    // 挂 #工作/深排
    await tester.tap(find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    final deep = (await db.allTags()).singleWhere((t) => t.name == '深排');
    await tester.tap(find.byKey(Key('tagOption-${deep.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    expect((await db.tagsForItem(action.id)).map((t) => t.id), [deep.id]);
    expect(
      find.descendant(
        of: find.byKey(const Key('detailTags')),
        matching: find.text('#工作/深排'),
      ),
      findsOneWidget,
      reason: '组内子标签全路径显示',
    );

    // 摘掉
    await tester.tap(find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tester.tap(find.byKey(Key('tagOption-${deep.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    expect(await db.tagsForItem(action.id), isEmpty, reason: '取消选择即摘除');

    // 收件条目详情无标签入口（先点 barrier 关掉上一条目的详情 sheet：
    // sheet 从右侧 340px 滑入，barrier dismissible 默认开）
    await tester.tapAt(const Offset(10, 300));
    await tester.pumpAndSettle();
    await go(tester, '收集');
    await tester.tap(find.text('想学陶艺'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('detailTags')),
      findsNothing,
      reason: '收件不承载标签',
    );
    await closeDb(tester);
  });

  testWidgets('标签筛选：组 = 挂组 ∪ 挂子标签 ∪ 挂标签项目的子行动（tags.md 判据 3/4、actions 判据 6）', (
    tester,
  ) async {
    final tagSvc = TagService(db);
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    final deep = await tagSvc.createTag(name: '深排', parentID: work.id);
    final home = await tagSvc.createTag(name: '在家中');
    final a1 = await db.createItem(kind: Kind.action, title: '挂组的行动');
    await tagSvc.attachTags(a1.id, [work.id]);
    final a2 = await db.createItem(kind: Kind.action, title: '挂子标签的行动');
    await tagSvc.attachTags(a2.id, [deep.id]);
    await db.createItem(kind: Kind.action, title: '无关行动');
    final ah = await db.createItem(kind: Kind.action, title: '在家里的行动');
    await tagSvc.attachTags(ah.id, [home.id]);
    // 项目即标签：项目挂组，子行动本身未挂（DECISIONS.md 2026-11-09）
    final project = await db.createItem(kind: Kind.project, title: '写书项目');
    await tagSvc.attachTags(project.id, [work.id]);
    await db.createItem(
      kind: Kind.action,
      title: '写书子行动',
      parentID: project.id,
    );

    await pumpApp(tester);
    await go(tester, '行动');
    await settle(tester);
    expect(find.text('无关行动'), findsOneWidget, reason: '未筛选时全量可见');

    await tester.tap(find.byKey(Key('tagFilter-${work.id}')));
    await settle(tester);
    expect(find.text('挂组的行动'), findsOneWidget, reason: '直接挂组命中');
    expect(find.text('挂子标签的行动'), findsOneWidget, reason: '组 ∪ 子标签');
    expect(find.text('写书子行动'), findsOneWidget, reason: '父项目挂标签归集子行动');
    expect(find.text('无关行动'), findsNothing, reason: '未挂的被滤掉');
    expect(find.text('在家里的行动'), findsNothing, reason: '别组不命中');

    await tester.tap(find.byKey(const Key('tagFilter-all')));
    await settle(tester);
    expect(find.text('无关行动'), findsOneWidget, reason: '「全部」恢复全量');
    await closeDb(tester);
  });

  testWidgets('标签筛选：重命名后筛选随新名生效（tags.md 判据 6）', (tester) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final a = await db.createItem(kind: Kind.action, title: '在家做的事');
    await tagSvc.attachTags(a.id, [home.id]);

    await pumpApp(tester);
    await go(tester, '行动');
    await settle(tester);
    expect(
      inRoute('actions', find.text('#在家中')),
      findsOneWidget,
      reason: '筛选条显示旧名',
    );

    await tagSvc.renameTag(home.id, '宅家');
    await settle(tester);
    expect(
      inRoute('actions', find.text('#宅家')),
      findsOneWidget,
      reason: '重命名后筛选条显示新名',
    );

    await tester.tap(find.byKey(Key('tagFilter-${home.id}')));
    await settle(tester);
    expect(find.text('在家做的事'), findsOneWidget, reason: '新名筛选命中挂载条目');
    await closeDb(tester);
  });

  testWidgets('项目标签筛选：项目挂标签按标签筛选命中（projects.md 判据 5）', (tester) async {
    final tagSvc = TagService(db);
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    final tagged = await db.createItem(kind: Kind.project, title: '装修项目');
    await tagSvc.attachTags(tagged.id, [work.id]);
    await db.createItem(kind: Kind.project, title: '生活项目');

    await pumpApp(tester);
    await go(tester, '项目');
    await settle(tester);
    expect(find.text('装修项目'), findsOneWidget);
    expect(find.text('生活项目'), findsOneWidget);

    await tester.tap(find.byKey(Key('projTagFilter-${work.id}')));
    await settle(tester);
    expect(find.text('装修项目'), findsOneWidget, reason: '挂 #工作 的项目命中');
    expect(find.text('生活项目'), findsNothing, reason: '未挂的被滤掉');
    await closeDb(tester);
  });

  testWidgets('全局搜索：类型筛选、标签筛选、结果无直接操作、点结果进详情（search.md 判据 2/3/4）', (
    tester,
  ) async {
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    await db.captureInboxItem(title: '牛奶收件');
    final taggedAction = await db.createItem(kind: Kind.action, title: '牛奶行动');
    await tagSvc.attachTags(taggedAction.id, [home.id]);
    await db.createItem(kind: Kind.action, title: '牛奶行动乙');
    await db.createItem(kind: Kind.project, title: '牛奶项目');
    final trashedItem = await db.createItem(kind: Kind.action, title: '牛奶垃圾');
    await TransitionService(db).trash(trashedItem.id);

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.enterText(find.byKey(const Key('globalSearch')), '牛奶');
    await settle(tester);
    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    expect(find.text('牛奶收件'), findsOneWidget, reason: '未筛选含收件');
    expect(find.text('牛奶项目'), findsOneWidget, reason: '未筛选含项目');
    expect(find.text('牛奶垃圾'), findsNothing, reason: '垃圾箱不进搜索');

    // 类型筛选：只剩项目
    await tester.tap(find.byKey(const Key('searchKind-project')));
    await settle(tester);
    expect(find.text('牛奶项目'), findsOneWidget, reason: '类型筛选选项目只剩项目');
    expect(find.text('牛奶收件'), findsNothing);
    expect(find.text('牛奶行动'), findsNothing);
    expect(find.text('牛奶行动乙'), findsNothing);
    await tester.tap(find.byKey(const Key('searchKind-all')));
    await settle(tester);

    // 标签筛选：全部结果挂 #在家中
    await tester.tap(find.byKey(Key('searchTag-${home.id}')));
    await settle(tester);
    expect(find.text('牛奶行动'), findsOneWidget, reason: '挂 #在家中 的命中');
    expect(find.text('牛奶行动乙'), findsNothing, reason: '未挂的被滤掉');
    expect(find.text('牛奶收件'), findsNothing, reason: '收件不挂标签');

    // 结果无完成/删除直接操作；点结果进详情
    expect(
      find.descendant(
        of: find.byKey(const Key('searchResults')),
        matching: find.byKey(const Key('completeDot')),
      ),
      findsNothing,
      reason: '结果上无直接操作（search.md 判据 4）',
    );
    await tester.tap(find.text('牛奶行动'));
    await settle(tester);
    expect(
      find.descendant(of: find.byType(DetailPane), matching: find.text('牛奶行动')),
      findsOneWidget,
      reason: '点结果进详情页',
    );
    await closeDb(tester);
  });

  testWidgets('局部搜索：收集页与归档页复用同一搜索组件（search.md 判据 5）', (tester) async {
    final ts = TransitionService(db);
    await db.captureInboxItem(title: '买牛奶');
    await db.captureInboxItem(title: '遛狗');
    final archivedA = await db.createItem(kind: Kind.action, title: '归档牛奶盒');
    await ts.archive((await ts.complete(archivedA.id)).id);
    final archivedB = await db.createItem(kind: Kind.action, title: '归档猫砂');
    await ts.archive((await ts.complete(archivedB.id)).id);

    await pumpApp(tester);
    expect(find.byType(SearchField), findsOneWidget, reason: '收集页局部搜索用共享组件');
    await go(tester, '行动');
    expect(find.byType(SearchField), findsOneWidget, reason: '行动页全局搜索用同一组件');
    await go(tester, '收集');

    await tester.enterText(find.byKey(const Key('inboxSearch')), '牛奶');
    await settle(tester);
    expect(find.text('买牛奶'), findsOneWidget);
    expect(find.text('遛狗'), findsNothing, reason: '收集页局部搜索过滤收件箱');

    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxArchive')));
    await settle(tester);
    expect(find.text('归档牛奶盒'), findsOneWidget);
    expect(find.text('归档猫砂'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('archiveSearch')), '牛奶');
    await settle(tester);
    expect(find.text('归档牛奶盒'), findsOneWidget);
    expect(find.text('归档猫砂'), findsNothing, reason: '归档页检索同一匹配规则');
    await closeDb(tester);
  });

  testWidgets('设置：标签管理建/改/删、减压与提醒开关、立即导出含全路径标签（settings.md / tags.md）', (
    tester,
  ) async {
    // FakeAsync 下真实异步 IO 永不完成：临时目录与清理一律用同步 IO。
    final dir = Directory.systemTemp.createTempSync('monotask-settings');
    addTearDown(() => dir.deleteSync(recursive: true));
    final tagSvc = TagService(db);
    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    final item = await db.createItem(kind: Kind.action, title: '导出样例');
    await tagSvc.attachTags(item.id, [work.id]);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MonotaskApp(
        db: db,
        themeMode: themeMode,
        pickDirectory: () async => dir.path,
        // FakeAsync 下真实文件 IO 永不完成，注入同步写盘假件；
        // 真实落盘与 frontmatter 格式由 exporter_test 覆盖。
        runExport: (d) async {
          final f = File('${d.path}${Platform.pathSeparator}导出样例-00000000.md');
          f.writeAsStringSync(
            '---\ntitle: "导出样例"\nkind: action\nstatus: active\n'
            'tags: ["工作"]\n---\n',
          );
          await db.metaSet('lastExportDay', '2000-01-01');
          await db.metaSet(
            'lastExportAt',
            DateTime.now().millisecondsSinceEpoch.toString(),
          );
          return 1;
        },
      ),
    );
    await settle(tester);
    await go(tester, '设置');

    // 设置页较长：滚动到目标再交互（ListView 懒构建）。
    final settingsScrollable = find.descendant(
      of: find.byKey(const Key('settingsScroll')),
      matching: find.byType(Scrollable),
    );
    Future<void> revealAndTap(Finder f) async {
      await tester.scrollUntilVisible(f, 250, scrollable: settingsScrollable);
      await tester.tap(f);
      await settle(tester);
    }

    // 开关：减压出口、回顾提醒 → 落 local_meta
    await revealAndTap(find.byKey(const Key('settings-reliefExit')));
    expect(await db.metaGet('reliefExit'), '1');
    await revealAndTap(find.byKey(const Key('settings-reviewNotify')));
    expect(await db.metaGet('reviewNotify'), '1');

    // 标签管理：已有组 #工作；新建未分组标签「宅家」
    await tester.scrollUntilVisible(
      inRoute('settings', find.text('#工作')),
      250,
      scrollable: settingsScrollable,
    );
    expect(inRoute('settings', find.text('#工作')), findsOneWidget);
    await revealAndTap(find.byKey(const Key('newTag')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('promptInput')), '宅家');
    await tester.pump();
    await tester.tap(find.byKey(const Key('promptConfirm')));
    await settle(tester);
    expect(inRoute('settings', find.text('#宅家')), findsOneWidget);

    // 重命名 宅家 → 居家
    final zhaijia = (await db.allTags()).singleWhere((t) => t.name == '宅家');
    await revealAndTap(find.byKey(Key('renameTag-${zhaijia.id}')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('promptInput')), '居家');
    await tester.pump();
    await tester.tap(find.byKey(const Key('promptConfirm')));
    await settle(tester);
    expect(
      inRoute('settings', find.text('#居家')),
      findsOneWidget,
      reason: '重命名生效',
    );

    // 删除
    await revealAndTap(find.byKey(Key('deleteTag-${zhaijia.id}')));
    expect(
      inRoute('settings', find.text('#居家')),
      findsNothing,
      reason: '删除后列表消失',
    );

    // 立即导出：先经注入选择目录，再触发导出
    await revealAndTap(find.byKey(const Key('pickExportDir')));
    await settle(tester);
    expect(
      find.textContaining(dir.path.split(Platform.pathSeparator).last),
      findsOneWidget,
      reason: '导出目录已显示',
    );
    await revealAndTap(find.byKey(const Key('exportNow')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('exportDoneOk')), findsOneWidget);
    await tester.tap(find.byKey(const Key('exportDoneOk')));
    await tester.pump(const Duration(milliseconds: 300));

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.md'))
        .toList();
    expect(files, isNotEmpty, reason: '导出目录有 Markdown 文件');
    final exported = File(
      files.firstWhere((f) => f.path.contains('导出样例')).path,
    ).readAsStringSync();
    expect(exported, contains('title: "导出样例"'));
    expect(exported, contains('tags: ["工作"]'), reason: 'frontmatter 带标签');
    expect(find.byKey(const Key('lastExportAt')), findsOneWidget);
    expect(find.textContaining('上次导出：'), findsOneWidget, reason: '显示上次导出时间');
    await closeDb(tester);
  });
}
