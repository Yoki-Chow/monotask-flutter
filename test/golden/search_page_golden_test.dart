import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/search/search_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 搜索页浅色 golden，对照 design/pages/10-搜索 基础页（内容区 1196x860）：
/// 关键词「标高」、类型筛选行（全部选中）+ 标签筛选、分组结果
/// 行动（2）/ 项目（1）/ 归档（1）。
void main() {
  testWidgets('搜索页 · 浅色', (tester) async {
    final db = AppDatabase.memory();
    final ts = TransitionService(db);
    final tagSvc = TagService(db);
    final now = DateTime.now();
    int at(int dayOffset, int h, int m) => DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;
    final lastMonth = DateTime(now.year, now.month - 1, 18, 9);

    final work = await tagSvc.createTag(name: '工作');
    final project = await db.createItem(
      kind: Kind.project,
      title: '装修书房',
      scheduledAt: at(5, 9, 0),
      note: '布线需标高确认',
    );
    await tagSvc.attachTags(project.id, [work.id]);
    await db.createItem(
      kind: Kind.action,
      title: '回复李工的管道标高确认邮件',
      scheduledAt: at(0, 14, 0),
      parentID: project.id,
    );
    await db.createItem(
      kind: Kind.action,
      title: '把风管底图核对结果发到群里',
      scheduledAt: at(1, 9, 0),
    );
    final archived = await db.createItem(
      kind: Kind.reference,
      title: '三号楼标高复测记录',
    );
    await ts.complete(archived.id);
    await ts.archive(archived.id);
    await (db.update(db.taskItems)..where((t) => t.id.equals(archived.id)))
        .write(TaskItemsCompanion(updatedAt: Value(lastMonth.millisecondsSinceEpoch)));
    // 干扰项：不命中关键词
    await db.createItem(kind: Kind.someday, title: '学吉他');

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: false,
        size: const Size(1196, 860),
        child: Builder(
          builder: (context) => ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: SearchPage(db: db, onOpenDetail: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('search-input-globalSearch')),
      '标高',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    await expectGolden(tester, 'goldens/search_page.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
