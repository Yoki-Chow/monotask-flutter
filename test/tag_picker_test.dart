import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/shared/tag_picker.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadDialog;

/// 标签选择弹窗取证（audit B3）：长标签名单行省略，滚动到底后
/// 最后一行完整显示（不被切一半）。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> settleOverlay(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
  }

  testWidgets('B3：长标签名单行省略，滚动到底后最后一行完整显示', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final tagSvc = TagService(db);
    // 12 个填充标签 + 1 个长名标签（最后一行）：总高超出 240 视口，必须滚动。
    for (var i = 0; i < 12; i++) {
      await tagSvc.createTag(name: '填充标签 $i');
    }
    final long = await tagSvc.createTag(name: '这是一个很长很长的标签名称用来测试对话框省略号是否正常工作');
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);

    // 对话框 Future 不 await（没人 pop 会永挂，测试尾部显式 pop 完成它）。
    final dialogFuture = showTagPicker(
      tester.element(find.byKey(const Key('route-collect'))),
      db: db,
    );
    await settleOverlay(tester);
    expect(tester.takeException(), isNull, reason: 'B3 长名不溢出对话框');

    // 滚到列表底部：scrollUntilVisible 只保证最后一行进入缓存区，再拖一把
    // 推到 maxScrollExtent，之后用几何断言最后一行完整落在视口内。
    final listView = find.byType(ListView).last;
    final scrollable = find
        .descendant(of: listView, matching: find.byType(Scrollable))
        .first;
    final lastRow = find.byKey(Key('tagOption-${long.id}'));
    await tester.scrollUntilVisible(lastRow, 100, scrollable: scrollable);
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    final lastRect = tester.getRect(lastRow);
    final listRect = tester.getRect(listView);
    expect(
      lastRect.bottom <= listRect.bottom + 0.5,
      isTrue,
      reason: 'B3 滚动到底后最后一行完整可见（不被切一半）',
    );
    final longText = tester.widget<Text>(
      find.descendant(of: lastRow, matching: find.byType(Text)),
    );
    expect(longText.maxLines, 1, reason: 'B3 长名单行');
    expect(longText.overflow, TextOverflow.ellipsis);

    // pop 对话框（完成 route Future）→ 卸载 → 推过 drift 关闭计时器 → await 关库。
    // 漏掉任何一步测试体都会永挂（FakeAsync 下未完成的 Future 永不返回）。
    Navigator.of(tester.element(find.byType(ShadDialog).first)).pop();
    await settleOverlay(tester);
    await dialogFuture;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    try {
      await db.close();
    } catch (_) {}
  });

  testWidgets('UI-TAG-1：已选 badge 点按移除，确认只落剩余集合', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final tagSvc = TagService(db);
    final home = await tagSvc.createTag(name: '在家中');
    final energy = await tagSvc.createTag(name: '精力充沛时');
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);

    final dialogFuture = showTagPicker(
      tester.element(find.byKey(const Key('route-collect'))),
      db: db,
      initiallySelected: {home.id, energy.id},
    );
    await settleOverlay(tester);

    // 两个已选 badge 都在；点「在家中」badge 即移除。
    expect(find.byKey(Key('pickedTag-${home.id}')), findsOneWidget);
    expect(find.byKey(Key('pickedTag-${energy.id}')), findsOneWidget);
    await tester.tap(find.byKey(Key('pickedTag-${home.id}')));
    await settle(tester);
    expect(
      find.byKey(Key('pickedTag-${home.id}')),
      findsNothing,
      reason: 'UI-TAG-1 badge 点按移除',
    );
    expect(find.byKey(Key('pickedTag-${energy.id}')), findsOneWidget);

    // 确认（tagPickerConfirm pop 出剩余集合）：只落剩余集合（精力充沛时）。
    await tester.tap(find.byKey(const Key('tagPickerConfirm')));
    await settleOverlay(tester);
    final picked = await dialogFuture;
    expect(picked, {energy.id}, reason: '移除后的集合不包含被点掉的标签');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    try {
      await db.close();
    } catch (_) {}
  });
}
