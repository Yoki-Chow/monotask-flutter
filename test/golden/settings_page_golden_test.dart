import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/ui/settings/settings_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 设置页浅色 golden，对照 design/pages/06-设置 方案 B（内容区 1196x860）：
/// 分区（外观 / 收集 / 回顾与归档 / 数据与导出 / 通用）+ 行（标签左、控件右）。
/// 标签管理区随 PR12 复核补齐。
void main() {
  testWidgets('设置页 · 浅色', (tester) async {
    final db = AppDatabase.memory();
    await db.metaSet('exportDir', 'D:\\Notes\\monotask');
    await db.metaSet('deviceId', 'mt-dev-001');
    await db.metaSet('trashCycleDays', '30');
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
            child: SettingsPage(
              db: db,
              themeMode: ValueNotifier(ThemeMode.light),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await expectGolden(tester, 'goldens/settings_page.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
