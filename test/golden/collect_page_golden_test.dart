import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/ui/collect/capture_draft.dart';
import 'package:monotask/ui/collect/collect_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 收集页 golden，对照 design/pages/02-收集（浅色）与 12-深色主题-p01（深色）。
/// 数据按设计稿造同构的 6 条（含说明、采集时间 今天 / 昨天 / 周一），
/// 面板里带着未提交的草稿（标题 + 描述）。空态 / 收起变体不再单独出图。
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

    await capture(
      '周末去宜家看看书架',
      note: '预算 800 以内，顺便看看台灯',
      updatedAt: at(0, 10, 24),
    );
    await capture(
      '奇怪的报错：hydronic 管路冲突',
      note: 'Revit 导出 DWG 时第 3 层暖通管路报冲突',
      updatedAt: at(0, 9, 58),
    );
    await capture('gh-cli 的 PR 审核技巧', updatedAt: at(0, 9, 31));
    await capture('给妈挑生日礼物', note: '12 月初前寄出', updatedAt: at(-1, 14, 0));
    await capture('每周跑步 3 次可行吗？', updatedAt: at(-1, 9, 0));
    // 只用今天 / 昨天两个时间态：周几与日期文案随运行日变化，golden 不稳定。
    await capture('打印机墨盒型号 TN-2436', updatedAt: at(-1, 18, 0));
  }

  Future<void> shoot(WidgetTester tester, bool dark) async {
    final db = AppDatabase.memory();
    await seed(db);
    final draft = CaptureDraft()
      ..title = '周末去宜家看看书架'
      ..note = '预算 800 以内，顺便看看台灯';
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
            child: CollectPage(db: db, onOpenDetail: (_) {}, draft: draft),
          ),
        ),
      ),
    );
    // 启动一律收起（UX-COL-4，2026-12-07）：这里拍的是 02-收集 主页面状态
    //（面板展开带草稿），先点「展开面板」再出图。
    await tester.tap(find.byKey(const Key('expandCapture')));
    await tester.pump();
    await tester.pump();
    await expectGolden(
      tester,
      'goldens/collect_page.${dark ? 'dark' : 'light'}.png',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  }

  testWidgets('收集页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('收集页 · 深色（12-深色主题-p01）', (tester) => shoot(tester, true));
}
