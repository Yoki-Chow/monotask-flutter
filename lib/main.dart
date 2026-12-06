import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'db/app_database.dart';
import 'db/migration_backup.dart';
import 'db/seed.dart';
import 'domain/markdown_exporter.dart';
import 'domain/review_reminder.dart';
import 'notifications/review_notification_channels.dart';
import 'platform/quick_entry_hotkey.dart';
import 'ui/app_shell.dart';
import 'ui/prototype/android_shell_prototype.dart';
import 'ui/theme.dart';

/// PROTOTYPE 开关：--dart-define=ANDROID_SHELL_PROTO=true 时挂安卓壳层原型，
/// 否则走正式壳层（Windows 侧栏工作台）。原型代码见 ui/prototype/，选型后整体丢弃。
const _androidShellProto = bool.fromEnvironment('ANDROID_SHELL_PROTO');

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // --a11y：开启框架语义树（供未来 Windows 引擎 UIA 支持成熟后使用；
  // 当前稳定版引擎的 accessibility bridge 未激活时 UIA 树仍为空）。
  if (args.contains('--a11y')) {
    SemanticsBinding.instance.ensureSemantics();
  }
  // Windows：隐藏原生标题栏（自绘控制按钮见 ui/shell/title_bar.dart），
  // 初始 1440x900 为设计稿基准画布，最小 800x560 对应 14-响应式 的最窄档。
  // 其他平台（Android 原型）无窗口概念，跳过。
  // 注意：只设选项，不在这里 show()——窗口显示交给 runner 的首帧回调
  // （flutter_window.cpp SetNextFrameCallback），提前 show 会拿到白屏窗口。
  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(1440, 900),
        minimumSize: Size(800, 560),
        title: 'Mono Task',
        titleBarStyle: TitleBarStyle.hidden,
      ),
    );
  }
  final override = dbPathOverride(args);
  final dbFile = override != null
      ? File(override)
      : defaultDbFile(await getApplicationSupportDirectory());
  // 迁移前备份（docs/features/data-sync.md「迁移」）：库版本低于当前 schema
  // 时先复制带时间戳的备份，备份失败抛出、不迁移；无需备份返回 null。
  // AppDatabase 构造不打开库（首查询才开），备份先于 drift 的迁移执行。
  await backupBeforeMigration(
    dbFile: dbFile,
    targetVersion: AppDatabase.currentSchemaVersion,
  );
  final db = AppDatabase.file(dbFile);
  await seedIfEmpty(db);
  // 回收站自动清理（settings.md 垃圾箱自动清理）：只在启动时执行，受起算门控；
  // 周期开启却没有起算时刻（默认值、旧库）时这里只记起算时刻，不清。
  await db.startupTrashCleanup();
  // 每日首次启动自动导出（settings.md export，默认开；未选目录则跳过）。
  await MarkdownExporter(db).autoExportIfDue();

  final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
  final savedMode = await db.metaGet('themeMode');
  if (savedMode == 'light' || savedMode == 'dark') {
    themeMode.value = savedMode == 'light' ? ThemeMode.light : ThemeMode.dark;
  }

  // 到期提醒通知（review.md「到期提醒通知」）：启动补发检查先于首帧（await，
  // AC-SET-9 首次启动补发），运行中每分钟检查当天 9:00 到点。
  final reminder = ReviewReminder(
    db: db,
    channel: LocalNotifierChannel(),
  );
  await reminder.checkOnce();

  // 全局快速入口（UX-COL-2 / AC-SET-7）：按 local_meta 注册，没有就落默认组合。
  // 只在真实进程里启用；主机 widget 测试不经 main()，不会发生系统级注册。
  final hotkey = QuickEntryHotkey.instance;
  hotkey.enable();
  hotkey.apply(
    await db.metaGet(QuickEntryHotkey.metaKey) ??
        QuickEntryHotkey.defaultComboEncoded,
  );

  runApp(
    MonotaskApp(
      db: db,
      themeMode: themeMode,
      // 加载失败态的「打开日志目录」：当前没有日志文件，打开库文件所在目录（sqlite 所在处）。
      openDataDir: Platform.isWindows
          ? () => Process.run('explorer', [dbFile.parent.path])
          : null,
    ),
  );
  reminder.startPolling();
}

/// `--db=<path>`：库文件路径覆盖（审计 / 测试用，指向扩充过的测试库）；未传返回 null。
String? dbPathOverride(List<String> args) {
  for (final a in args) {
    if (a.startsWith('--db=')) return a.substring('--db='.length);
  }
  return null;
}

/// 默认库文件：应用数据目录下 monotask.sqlite。
File defaultDbFile(Directory supportDir) =>
    File('${supportDir.path}${Platform.pathSeparator}monotask.sqlite');

class MonotaskApp extends StatelessWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 导出目录选择注入点（测试用；生产为 null 走 file_picker）。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点（测试用）。
  final Future<int> Function(Directory dir)? runExport;

  /// 「打开日志目录」注入点（测试用；生产为 explorer 打开数据目录，null 隐藏按钮）。
  final VoidCallback? openDataDir;

  /// 设置写入注入点（测试用；06 p01 保存失败态），生产为 null 走 db.metaSet。
  final Future<void> Function(String key, String value)? writeMeta;

  const MonotaskApp({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    this.openDataDir,
    this.writeMeta,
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
          materialThemeBuilder: (_, theme) => applyAppFont(theme),
          home: _androidShellProto
              ? AndroidShellPrototype(
                  db: db,
                  themeMode: themeMode,
                  pickDirectory: pickDirectory,
                  runExport: runExport,
                )
              : AppShell(
                  db: db,
                  themeMode: themeMode,
                  pickDirectory: pickDirectory,
                  runExport: runExport,
                  openDataDir: openDataDir,
                  writeMeta: writeMeta,
                ),
        );
      },
    );
  }
}
