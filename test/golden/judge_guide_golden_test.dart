import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/ui/collect/judge_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 判断引导页浅色 golden，对照 design/pages/07-判断引导 第一问（内容区 1196x860）：
/// 标题「判断 · 引导模式」+「第 1 问 · 共 2 问」、步骤点 1 蓝 2 描边、
/// 面包屑「问题链 · 逐卡引导」、问题「这是什么？需要采取行动吗？」、
/// 两张大选项卡（需要行动 / 不需要行动）+ 卡底置灰「返回」。
/// 设计稿蓝色高亮卡是 hover / 选中展示态，静态实现为白底描边（DECISIONS 同日条目）。
/// 其余 6 页与深色随 PR12 复核补齐。
void main() {
  testWidgets('判断引导页 · 浅色', (tester) async {
    final db = AppDatabase.memory();
    final now = DateTime.now();
    final item = await db.captureInboxItem(
      title: '奇怪的报错：hydronic 管路冲突',
      note: 'Revit 导出 DWG 时第 3 层暖通管路报冲突，截图已贴在下面。先判断它属于哪里。',
    );
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(
        updatedAt: Value(
          DateTime(now.year, now.month, now.day, 9, 58).millisecondsSinceEpoch,
        ),
      ),
    );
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
            child: JudgePage(db: db, onExit: () {}),
          ),
        ),
      ),
    );
    // 队列快照是异步加载的：等流和 future 落地再切引导。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.byKey(const Key('choice-judgeMode-guide')));
    await tester.pump();
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget);
    await expectGolden(tester, 'goldens/judge_guide.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
