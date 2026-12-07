import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/shared/tag_picker.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadDialog;

/// 标签选择弹窗取证（audit B3）：长标签名单行省略，列表底部留白让
/// 最后一行完整显示（可滚动到底）。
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

  testWidgets('B3：长标签名单行省略，列表底部留白让最后一行完整显示', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final tagSvc = TagService(db);
    final long = await tagSvc.createTag(
      name: '这是一个很长很长的标签名称用来测试对话框省略号是否正常工作',
    );
    // 3 个填充标签：总数 4 行全部落在 ListView 视区内（240 高）。
    for (var i = 0; i < 3; i++) {
      await tagSvc.createTag(name: '填充标签 $i');
    }
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);

    // 对话框 Future 不 await（没人 pop 会永挂，测试尾部显式 pop 完成它）。
    final dialogFuture = showTagPicker(
      tester.element(find.byKey(const Key('route-collect'))),
      db: db,
    );
    await settleOverlay(tester);
    expect(tester.takeException(), isNull, reason: 'B3 长名不溢出对话框');

    final list = tester.widget<ListView>(find.byType(ListView).last);
    final listPadding = list.padding;
    expect(
      listPadding is EdgeInsets && listPadding.bottom == 8,
      isTrue,
      reason: 'B3 列表底部留白 8：最后一行不被切一半',
    );
    final longText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(Key('tagOption-${long.id}')),
        matching: find.byType(Text),
      ),
    );
    expect(longText.maxLines, 1, reason: 'B3 长名单行');
    expect(longText.overflow, TextOverflow.ellipsis);
    final optionRect = tester.getRect(find.byKey(Key('tagOption-${long.id}')));
    final listRect = tester.getRect(find.byType(ListView).last);
    expect(
      optionRect.bottom <= listRect.bottom + 0.5,
      isTrue,
      reason: 'B3 首屏即完整显示',
    );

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
