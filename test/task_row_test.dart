import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/ui/actions/action_row.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 行尾元信息 chip 取证（audit B4）：60 字项目名截断到 200 宽内，标题区不被挤压。
void main() {
  testWidgets('B4：行尾项目名 60 字截断，Text 宽 ≤ 200', (tester) async {
    final db = AppDatabase.memory();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const projectTitle =
        '跨部门数字化转型专项：从流程梳理、系统选型到全员上线的全流程推进计划二十字补齐';
    final item = await db.createItem(
      kind: Kind.action,
      title: '正常长度的行动标题',
    );

    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        materialThemeBuilder: (_, theme) => applyAppFont(theme),
        home: ColoredBox(
          color: appThemeLight.colorScheme.background,
          child: SizedBox(
            width: 700,
            child: ActionRow(
              item: item,
              projectTitle: projectTitle,
              showLeading: false,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(
      tester.getSize(find.text(projectTitle)).width,
      lessThanOrEqualTo(200.5),
      reason: 'B4 项目名 chip 截断在 200 宽内',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await db.close().catchError((_) {});
  });
}
