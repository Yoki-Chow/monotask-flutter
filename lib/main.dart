import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'db/app_database.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final db = AppDatabase.file(
    File('${dir.path}${Platform.pathSeparator}monotask.sqlite'),
  );
  runApp(MonotaskApp(db: db));
}

class MonotaskApp extends StatelessWidget {
  final AppDatabase db;

  const MonotaskApp({super.key, required this.db});

  @override
  Widget build(BuildContext context) {
    return ShadApp(
      theme: ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadGreenColorScheme.light(),
      ),
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadGreenColorScheme.dark(),
      ),
      home: AppShell(db: db),
    );
  }
}
