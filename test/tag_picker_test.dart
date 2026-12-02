import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/shared/tag_picker.dart';

/// 标签选择弹窗取证（audit B3）：长标签名单行省略，列表底部留白让
/// 最后一行完整显示（可滚动到底）。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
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

    await showTagPicker(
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
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
