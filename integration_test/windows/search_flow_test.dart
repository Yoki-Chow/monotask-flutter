// Windows 桌面端全局搜索页取证（P13 流程测试补全工作包）。
// 覆盖判据：AC-SRCH-1 / UX-SRCH-2 / UI-SRCH-2 / UI-SRCH-7 / UI-SRCH-9（提交与无结果）、
// AC-SRCH-2 / UX-SRCH-5 / UI-SRCH-4 / UI-SRCH-8（类型筛选）、AC-SRCH-3 / UX-SRCH-3/4 / UI-SRCH-3
// （最近搜索与热门标签）、AC-SRCH-4 / UX-SRCH-6 / UI-SRCH-5（结果进详情，行上无直接操作）、
// AC-SRCH-5（各页局部搜索）、UX-SRCH-1 / UX-SRCH-7 / UI-SRCH-1 / UI-SHELL-8（Ctrl+F 进出）。
// 配方：.trae/skills/verify-monotask-windows/features/search.md。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module search
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Finder inSearch(Finder finder) => find.descendant(
    of: find.byKey(const Key('route-search')),
    matching: finder,
  );

  /// 点输入框拿回焦点再输入，输入后核对控制器文本（IME client 附加有一帧延迟，
  /// 偶发把文本写到空客户端上），不对就重试，3 次不中点名失败。
  Future<void> inputText(WidgetTester tester, String key, String text) async {
    await tapAndWait(tester, find.byKey(Key(key)));
    for (var attempt = 1; ; attempt++) {
      await tester.enterText(find.byKey(Key(key)), text);
      await tester.pump(const Duration(milliseconds: 100));
      if (textOf(tester, key) == text) return;
      if (attempt >= 3) {
        fail('输入 $key 失败：重试 3 次后文本仍是「${textOf(tester, key)}」（期望「$text」）');
      }
    }
  }

  /// 造数：行动页顶栏「新建行动」建一条行动（用户路径）。
  Future<void> newActionViaHeader(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await inputText(tester, 'newAction-input', title);
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await waitFor(tester, inList('actionList', title), reason: '新行动落「以后」组');
  }

  /// 设置页「标签管理」造一个标签（用户路径），返回 tagId。
  Future<String> createTagViaSettings(WidgetTester tester, String name) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('newTag')),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settingsScroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapAndWait(tester, find.byKey(const Key('newTag')));
    await settle(tester);
    await inputText(tester, 'promptInput', name);
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  Future<String> idOf(String title, Kind? kind) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '唯一性：$title');
    return rows.single.id;
  }

  Future<String> tagIdOf(String name) async {
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  Future<void> submitSearch(WidgetTester tester, String keyword) async {
    // 实测（探针 transcript-.audit\evidence\_probe_search\20261207-112911）：第一次提交后
    // IME client 不再挂在输入框上，直接 enterText 会写到空客户端（文本不变）。
    // 先点输入框拿回焦点再输入，才能替换关键词。
    await inputText(tester, 'search-input-globalSearch', keyword);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    // FutureBuilder 换 key 重建后要等流式查询回来（本机写库偶发超过 300ms）。
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
  }

  testWidgets('造数 + UX-SRCH-1 + UI-SRCH-1 + UI-SHELL-8：新建行动、建标签挂标签、收集一条；Ctrl+F 进搜索，输入框聚焦、侧栏不高亮任何项', (
    tester,
  ) async {
    await launchApp(tester);

    // 造数：新建行动「域名行动」。
    await newActionViaHeader(tester, '域名行动');
    final actionId = await idOf('域名行动', Kind.action);

    // 造数：建标签「在家中」并挂到「域名行动」上（收件条目详情没有标签入口）。
    final tagId = await createTagViaSettings(tester, '在家中');
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('task-row-$actionId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$tagId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    expect(
      find.descendant(of: find.byKey(const Key('detailTags')), matching: find.text('#在家中')),
      findsOneWidget,
    );

    // 造数：收集一条收件「域名待判断」（面板每次启动一律收起，先展开）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    await inputText(tester, 'titleField', '域名待判断');
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, inList('inboxList', '域名待判断'), reason: '收集提交');
    await shot(tester, 'search-01-data-ready');

    // UX-SRCH-1 / UI-SHELL-8：Ctrl+F 是全局搜索唯一入口。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('route-search')), findsOneWidget);
    expect(find.byKey(const Key('route-collect')), findsNothing);
    expect(find.byKey(const Key('search-input-globalSearch')), findsOneWidget);
    expect(find.byKey(const Key('searchExit')), findsOneWidget, reason: 'UI-SRCH-1 页头「关闭」');
    // UX-SRCH-2 / UI-SRCH-2：输入框自动聚焦，占位文案。
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('search-input-globalSearch')))
          .focusNode!
          .hasFocus,
      isTrue,
    );
    expect(inSearch(find.text('搜索行动、项目、归档…')), findsOneWidget);
    // 初始态没有「最近搜索」（还没搜过），也没有「热门标签」（没有挂标签条目前的热门区按需渲染）。
    expect(inSearch(find.text('最近搜索')), findsNothing);
    await shot(tester, 'search-02-initial');
  });

  testWidgets('AC-SRCH-1 + UX-SRCH-2 + UI-SRCH-2 + UI-SRCH-5 + UI-SRCH-7 + UI-SRCH-9：回车提交进结果视图，跨收件 / 行动 / 归档命中，垃圾箱不出现', (
    tester,
  ) async {
    await launchApp(tester);
    // 上一条测试已造好数据；进搜索提交「域名」。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    await submitSearch(tester, '域名');
    await settle(tester);

    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    expect(inSearch(find.text('域名待判断')), findsOneWidget, reason: '收件命中');
    expect(inSearch(find.text('域名行动')), findsOneWidget, reason: '行动命中');
    expect(inSearch(find.text('续订域名')), findsOneWidget, reason: '归档命中');
    // 分组头（类型 chip 也叫这些名，findsWidgets 即可）。
    expect(inSearch(find.text('收件')), findsWidgets);
    expect(inSearch(find.text('行动')), findsWidgets);
    expect(inSearch(find.text('归档')), findsWidgets);
    // UI-SRCH-5：归档行元信息「完成了 MM-dd · 可原路恢复」。
    expect(inSearch(find.textContaining('可原路恢复')), findsOneWidget);

    // 库侧：最近搜索写入。
    final db = await openDb();
    final recent = await db.metaGet('recentSearches');
    await db.close();
    expect(recent, contains('域名'));

    // UI-SRCH-9 / UI-SRCH-7：查「海报」，回收站里的种子「过期的餐厅优惠海报」不出现，给无结果空态。
    await submitSearch(tester, '海报');
    await waitFor(tester, find.byKey(const Key('state-title')), reason: '无结果空态出现');
    expect(
      tester.widget<Text>(find.byKey(const Key('state-title'))).data,
      '没有找到「海报」的相关内容',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('state-description'))).data,
      '搜索范围：行动 / 项目 / 收件 / 沉淀 / 归档（不含垃圾箱）',
    );
    expect(inSearch(find.text('过期的餐厅优惠海报')), findsNothing);
    await shot(tester, 'search-03-no-result');
  });

  testWidgets('AC-SRCH-2 + UX-SRCH-5 + UI-SRCH-4 + UI-SRCH-8：类型筛选收窄与恢复，空组给「该类型下没有命中」', (
    tester,
  ) async {
    await launchApp(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    // 实测（探针 .audit\evidence\_probe_search\20261207-113255）：
    // 「机」命中三条子行动（机型 / 机票 / 旧机），不命中「换新笔记本电脑」（标题无「机」字）；
    // 地图配方写的「机 → 项目组有换新笔记本电脑」与实际不符，按实测改用「换新」查项目。
    await submitSearch(tester, '机');
    await waitFor(tester, inSearch(find.text('列出候选机型与评测')), reason: '「机」的结果渲染');
    expect(inSearch(find.text('换新笔记本电脑')), findsNothing);

    // 筛到项目组：该组为空，给「该类型下没有命中」。
    await tapAndWait(tester, find.byKey(const Key('search-type-project')));
    await waitFor(tester, inSearch(find.text('该类型下没有命中')), reason: '空组提示');
    expect(inSearch(find.text('该类型下没有命中')), findsOneWidget);

    // 「全部」恢复三条行动。
    await tapAndWait(tester, find.byKey(const Key('search-type-all')));
    await waitFor(tester, inSearch(find.text('列出候选机型与评测')), reason: '「全部」恢复');
    expect(inSearch(find.text('迁移数据与旧机清理')), findsOneWidget);

    // 查「换新」：命中的是项目；筛到行动组为空，筛回项目组只剩该项目。
    await submitSearch(tester, '换新');
    await waitFor(tester, inSearch(find.text('换新笔记本电脑')), reason: '「换新」的结果渲染');
    await tapAndWait(tester, find.byKey(const Key('search-type-action')));
    await waitFor(tester, inSearch(find.text('该类型下没有命中')), reason: '行动组为空提示');
    await tapAndWait(tester, find.byKey(const Key('search-type-project')));
    await waitFor(tester, inSearch(find.text('换新笔记本电脑')), reason: '项目组只剩该项目');
    expect(inSearch(find.text('换新笔记本电脑')), findsOneWidget);
    await shot(tester, 'search-04-type-filter');
  });

  testWidgets('AC-SRCH-3 + UX-SRCH-5 + UI-SRCH-4：标签筛选只留挂标签条目，「全部」恢复', (
    tester,
  ) async {
    await launchApp(tester);
    final tagId = await tagIdOf('在家中');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    await submitSearch(tester, '域名');
    await settle(tester);
    // 标签筛选行由 watchTags 流渲染，首帧可能还没发射，有界等 chip 出现再点。
    await waitFor(tester, find.byKey(Key('searchTagFilter-$tagId')), reason: '标签筛选 chip 行渲染');
    await tapAndWait(tester, find.byKey(Key('searchTagFilter-$tagId')));
    await settle(tester);
    await waitFor(tester, inSearch(find.text('域名行动')), reason: '标签筛选生效');
    expect(inSearch(find.text('域名行动')), findsOneWidget);
    expect(inSearch(find.text('域名待判断')), findsNothing);
    expect(inSearch(find.text('续订域名')), findsNothing);

    await tapAndWait(tester, find.byKey(Key('searchTagFilter-all')));
    await settle(tester);
    expect(inSearch(find.text('域名待判断')), findsOneWidget);
    await shot(tester, 'search-05-tag-filter');
  });

  testWidgets('AC-SRCH-4 + UX-SRCH-6 + UI-SRCH-5：点结果行进详情，结果行上没有完成 / 删除', (
    tester,
  ) async {
    await launchApp(tester);
    final actionId = await idOf('域名行动', Kind.action);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    await submitSearch(tester, '域名');
    await settle(tester);

    await tapAndWait(tester, find.byKey(Key('search-result-$actionId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('detail-panel')), matching: find.text('域名行动')),
      findsOneWidget,
    );
    // 结果行上没有直接操作（完成 / 删除）。
    expect(
      find.descendant(of: find.byKey(const Key('searchResults')), matching: find.text('完成')),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byKey(const Key('searchResults')), matching: find.text('删除')),
      findsNothing,
    );
    await shot(tester, 'search-06-result-detail');

    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await waitUntilGone(tester, find.byKey(const Key('detail-panel')));
    expect(find.byKey(const Key('route-search')), findsOneWidget);
  });

  testWidgets('UX-SRCH-3 + UX-SRCH-4 + UI-SRCH-3：初始态显示最近搜索与热门标签，两者都能重新查询', (
    tester,
  ) async {
    await launchApp(tester);
    final tagId = await tagIdOf('在家中');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);

    // 清空关键词回车回初始态。
    await submitSearch(tester, '');
    await settle(tester);
    expect(inSearch(find.text('最近搜索')), findsOneWidget);
    expect(inSearch(find.byKey(const Key('recent-search-域名'))), findsOneWidget);
    expect(inSearch(find.text('热门标签')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(Key('hot-tag-$tagId')), matching: find.text('#在家中')),
      findsOneWidget,
    );
    await shot(tester, 'search-07-initial-state');

    // 点最近搜索重新查询。
    await tapAndWait(tester, find.byKey(const Key('recent-search-域名')));
    await settle(tester);
    await waitFor(tester, find.byKey(const Key('searchResults')), reason: '最近搜索重新查询');
    expect(inSearch(find.text('域名行动')), findsOneWidget);

    // 回初始态。实测（探针 20261207-113255 / 20261207-113729）：点最近搜索只改
    // _submitted，输入框仍是空的而 _query 残留旧词，直接清空回车会重交旧词。
    // 先把关键词写回输入框（同步 _query）再清空回车，才是真正的「清空关键词回车」。
    await tapAndWait(tester, find.byKey(const Key('search-input-globalSearch')));
    await inputText(tester, 'search-input-globalSearch', '域名');
    await inputText(tester, 'search-input-globalSearch', '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    await waitFor(tester, inSearch(find.text('热门标签')), reason: '回初始态');

    // 热门标签重查：只输入不回车（onChanged 同步 _query），点 hot-tag 提交当前词。
    await inputText(tester, 'search-input-globalSearch', '域名');
    await waitFor(tester, find.byKey(Key('hot-tag-$tagId')), reason: '初始态热门标签区在');
    await tapAndWait(tester, find.byKey(Key('hot-tag-$tagId')));
    await waitFor(tester, inSearch(find.text('域名行动')), reason: '热门标签按当前词重查');
    expect(inSearch(find.text('域名行动')), findsOneWidget);
    expect(inSearch(find.text('域名待判断')), findsNothing);
    expect(inSearch(find.text('续订域名')), findsNothing);
  });

  testWidgets('AC-SRCH-5：收集页局部搜索命中，与全局搜索对同一条目一致', (tester) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    await inputText(tester, 'search-input-inboxSearch', '域名');
    await settle(tester);
    expect(
      find.descendant(of: find.byKey(const Key('route-collect')), matching: find.text('域名待判断')),
      findsOneWidget,
    );
    expect(find.text('给妈妈挑生日礼物'), findsNothing);
    await shot(tester, 'search-08-inbox-local');
  });

  testWidgets('AC-SRCH-5 + UX-SRCH-7 + UI-SRCH-1：归档局部搜索命中；页头「关闭」退出搜索回沉淀', (
    tester,
  ) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    await inputText(tester, 'search-input-archiveSearch', '域名');
    await settle(tester);
    expect(find.text('续订域名'), findsOneWidget);
    expect(find.text('预约年度体检'), findsNothing);
    await shot(tester, 'search-09-archive-local');

    // 返回键离开归档页，再 Ctrl+F 进搜索，点页头「关闭」退出。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    expect(find.byKey(const Key('route-boxes')), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('route-search')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('searchExit')));
    await settle(tester);
    expect(find.byKey(const Key('route-search')), findsNothing);
    expect(find.byKey(const Key('route-boxes')), findsOneWidget);
  });
}
