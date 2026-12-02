import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/ui/collect/judge_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 判断页 golden，对照 design/pages/03-判断（浅色）与 12-深色主题-p02（深色）：
/// 第 3 张 · 共 6 张，卡片「奇怪的报错：hydronic 管路冲突」+ 描述，「行动」行选中。
/// 队列按 updatedAt 倒序，前两张（墨盒 11:30、gh-cli 10:40）跳过后到达设计稿的第三张。
void main() {
  Future<void> seed(AppDatabase db) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int at(int dayOffset, int h, int m) => DateTime(
      today.year,
      today.month,
      today.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;
    Future<void> capture(
      String title, {
      String? note,
      required int updatedAt,
    }) async {
      final item = await db.captureInboxItem(title: title, note: note);
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(updatedAt: Value(updatedAt)),
      );
    }

    await capture('打印机墨盒型号 TN-2436', updatedAt: at(0, 11, 30));
    await capture('gh-cli 的 PR 审核技巧', updatedAt: at(0, 10, 40));
    await capture(
      '奇怪的报错：hydronic 管路冲突',
      note: 'Revit 导出 DWG 时第 3 层暖通管路报冲突，截图已贴在下面。先判断它属于哪里。',
      updatedAt: at(0, 9, 58),
    );
    await capture('周末去宜家看看书架', note: '预算 800 以内', updatedAt: at(-1, 10, 24));
    await capture('给妈挑生日礼物', note: '12 月初前寄出', updatedAt: at(-1, 9, 0));
    await capture('每周跑步 3 次可行吗？', updatedAt: at(-2, 9, 0));
  }

  Future<void> shoot(WidgetTester tester, bool dark) async {
    final db = AppDatabase.memory();
    await seed(db);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: dark,
        size: const Size(1196, 860),
        child: Builder(
          builder: (context) => ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: JudgePage(db: db, onExit: () {}),
          ),
        ),
      ),
    );
    // 队列快照是异步加载的：等流和 future 落地再交互。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeToAction')));
    await tester.pump();
    expect(find.text('第 3 张 · 共 6 张'), findsOneWidget);
    await expectGolden(
      tester,
      'goldens/judge_page.${dark ? 'dark' : 'light'}.png',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  }

  testWidgets('判断页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('判断页 · 深色（12-深色主题-p02）', (tester) => shoot(tester, true));
}
