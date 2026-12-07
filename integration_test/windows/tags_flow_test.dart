// Windows 桌面端标签取证（P12 剩余规格缺口条目 6）。
// 覆盖判据：UI-TAG-1（选择标签弹窗已选 badge 点按移除）、
// UI-TAG-3（设置「标签管理」组行加粗）、
// UI-TAG-5（行动行尾子标签 chip 与项目行元信息的 `#组名/标签名` 全路径）。
// 其余标签判据（判断中打标签、重命名、删除、导出等）的配方见地图 features/tags.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module tags
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<String> idOf(String title, Kind kind) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  Future<String> createTagViaSettings(
    WidgetTester tester, {
    String? groupName,
    String? childOf,
    required String name,
  }) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    final key = groupName != null
        ? 'newTagGroup'
        : (childOf != null ? 'addChildTag-$childOf' : 'newTag');
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settingsScroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapAndWait(tester, find.byKey(Key(key)));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('promptInput')), name);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  Future<String> attachTagViaDetail(
    WidgetTester tester, {
    required Finder row,
    required String tagId,
  }) async {
    await tester.ensureVisible(row);
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(tester, row);
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$tagId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    return tagId;
  }

  testWidgets('UI-TAG-1：选择标签弹窗已选 badge 点按移除，确认只落剩余集合', (tester) async {
    await launchApp(tester);
    final homeId = await createTagViaSettings(tester, name: '在家中');
    final energyId = await createTagViaSettings(tester, name: '精力充沛时');

    // 行动页开一条种子的详情，弹选择标签弹窗，选两个标签。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    final row = find.byKey(Key('task-row-${(await idOf('回复张老师关于家长会的事', Kind.action))}'));
    await attachTagViaDetail(tester, row: row, tagId: homeId);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$energyId')));
    await tester.pump();

    // 两个已选 badge 都在；点「在家中」badge 即移除。
    expect(find.byKey(Key('pickedTag-$homeId')), findsOneWidget);
    expect(find.byKey(Key('pickedTag-$energyId')), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('pickedTag-$homeId')));
    await settle(tester);
    expect(
      find.byKey(Key('pickedTag-$homeId')),
      findsNothing,
      reason: 'UI-TAG-1 badge 点按移除',
    );
    expect(find.byKey(Key('pickedTag-$energyId')), findsOneWidget);
    await shot(tester, 'tags-01-badge-removed');

    // 确认落库：只剩「精力充沛时」。
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    final db = await openDb();
    final itemId = (await db.searchItems(
      '回复张老师关于家长会的事',
      kind: Kind.action,
    )).single.id;
    final names = (await db.tagsForItem(itemId)).map((t) => t.name).toSet();
    await db.close();
    expect(names, {'精力充沛时'}, reason: 'UI-TAG-1 移除后的集合才落库');
  });

  testWidgets('UI-TAG-3 + UI-TAG-5：设置组行加粗；行动行尾子标签 chip 与项目行元信息写全路径', (tester) async {
    await launchApp(tester);
    final groupId = await createTagViaSettings(tester, groupName: '工作', name: '工作');
    final deepId = await createTagViaSettings(
      tester,
      childOf: groupId,
      name: '深排',
    );
    final homeId = await createTagViaSettings(tester, name: '在家中');

    // UI-TAG-3：设置「标签管理」组行加粗（600），未分组行不加粗。
    // 侧栏也渲染 `#工作`，限定在设置页的标签行（tagRow-<id>）内。
    final groupText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('tagRow-$groupId')),
        matching: find.text('#工作'),
      ),
    );
    expect(groupText.style!.fontWeight, FontWeight.w600, reason: 'UI-TAG-3 组行加粗');
    final ungroupedText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('tagRow-$homeId')),
        matching: find.text('#在家中'),
      ),
    );
    expect(ungroupedText.style!.fontWeight, isNot(FontWeight.w600));

    // UI-TAG-5：行动行尾子标签 chip 写 `#工作/深排` 全路径。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    final actionRow = find.byKey(
      Key('task-row-${(await idOf('列出候选机型与评测', Kind.action))}'),
    );
    await attachTagViaDetail(tester, row: actionRow, tagId: deepId);
    expect(
      find.descendant(of: actionRow, matching: find.text('#工作/深排')),
      findsOneWidget,
      reason: 'UI-TAG-5 行尾子标签 chip 全路径',
    );
    expect(
      find.descendant(of: find.byKey(const Key('detailTags')), matching: find.text('#工作/深排')),
      findsOneWidget,
    );
    await shot(tester, 'tags-02-row-chip-full-path');

    // UI-TAG-5：项目行元信息写全路径（「… · #工作」为根标签记法）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    final projectRow = find.byKey(
      Key('project-row-${(await idOf('换新笔记本电脑', Kind.project))}'),
    );
    await attachTagViaDetail(tester, row: projectRow, tagId: homeId);
    await settle(tester);
    expect(
      find.descendant(of: projectRow, matching: find.textContaining('· #在家中')),
      findsOneWidget,
      reason: 'UI-TAG-5 项目行元信息带标签（根标签记法不变）',
    );
    await shot(tester, 'tags-03-project-meta-tag');
  });
}
