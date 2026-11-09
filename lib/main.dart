import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'db/app_database.dart';
import 'db/seed.dart';
import 'ui/app_shell.dart';
import 'ui/theme.dart';

/// 回收站清理周期默认 30 天（settings.md trash-cleanup-cycle，0 = 永不）。
const defaultTrashCycleDays = 30;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final db = AppDatabase.file(
    File('${dir.path}${Platform.pathSeparator}monotask.sqlite'),
  );
  await seedIfEmpty(db);
  final cycle =
      int.tryParse(await db.metaGet('trashCycleDays') ?? '') ??
      defaultTrashCycleDays;
  await db.purgeExpiredTrash(cycle);

  final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
  final savedMode = await db.metaGet('themeMode');
  if (savedMode == 'light' || savedMode == 'dark') {
    themeMode.value = savedMode == 'light' ? ThemeMode.light : ThemeMode.dark;
  }

  runApp(MonotaskApp(db: db, themeMode: themeMode));
}

class MonotaskApp extends StatelessWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  const MonotaskApp({
    super.key,
    required this.db,
    required this.themeMode,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: themeMode,
      builder: (context, mode, _) {
        return ShadApp(
          theme: appThemeLight,
          darkTheme: appThemeDark,
          themeMode: mode,
          home: AppShell(db: db, themeMode: themeMode),
        );
      },
    );
  }
}
