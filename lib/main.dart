import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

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
    return MaterialApp(
      title: 'monotask',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2F6B4F)),
      home: AppShell(db: db),
    );
  }
}
