import 'dart:io' show Directory, Platform;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../db/app_database.dart';
import 'actions/actions_page.dart';
import 'boxes/boxes_page.dart';
import 'collect/collect_page.dart';
import 'detail/detail_pane.dart';
import 'projects/projects_page.dart';
import 'settings/settings_page.dart';

/// 是否运行在有窗口概念的平台（Windows 桌面）。
/// window_manager 相关操作与自绘标题栏仅在此为 true 时生效。
final bool isWindowPlatform = Platform.isWindows;

/// 侧栏工作台壳（DECISIONS.md 2026-11-09 决策，2026-11-13 UI 打磨 + 无边框窗口）：
/// 顶部自绘标题栏占满全窗口宽（左折叠开关+「monotask」拖动区，右窗口控制三键），
/// 其下为 左导航（可折叠）｜ 中列表 ｜ 详情走右侧 ShadSheet（不再常驻 300px）。
/// 判断 / 回顾等沉浸流程占用中列；底栏五 Tab 契约在侧栏形态下保持同序：
/// 行动 / 项目 / 收集 / 沉淀 / 设置。
class AppShell extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 导出目录选择注入点（透传给设置页；测试用，生产走 file_picker）。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点（透传给设置页；测试用）。
  final Future<int> Function(Directory dir)? runExport;

  const AppShell({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// 默认落在「收集」：GTD 的第一站（index 对应 _destinations 顺序）。
  int _selected = 2;
  bool _collapsed = false;
  final _selectedItemId = ValueNotifier<String?>(null);

  /// 折叠态宽度：纯图标导航（12 留白 + 40 图标 + 12 留白）。
  /// 窗口控制按钮在顶部全宽标题栏，不占侧栏宽度。
  static const _collapsedWidth = 64.0;

  static const _destinations = [
    (label: '行动', icon: LucideIcons.circleCheck),
    (label: '项目', icon: LucideIcons.folder),
    (label: '收集', icon: LucideIcons.inbox),
    (label: '沉淀', icon: LucideIcons.archive),
    (label: '设置', icon: LucideIcons.settings),
  ];

  @override
  void dispose() {
    _selectedItemId.dispose();
    super.dispose();
  }

  void _openDetail(String id) {
    _selectedItemId.value = id;
    _openRightSheet(id);
  }

  void _openRightSheet(String id) {
    showShadSheet(
      context: context,
      side: ShadSheetSide.right,
      builder: (sheetContext) => ShadSheet(
        // 空标题不可省：shadcn sheet 无标题时不渲染关闭按钮（测试依赖其 key）。
        title: const SizedBox.shrink(),
        constraints: const BoxConstraints(maxWidth: 340),
        // 0.58.0 默认 close icon 无 key，测试无法定位；显式传入并挂 key。
        closeIcon: ShadIconButton.ghost(
          key: const Key('shad_sheet_close_icon'),
          icon: const Icon(LucideIcons.x, size: 16),
          width: 20,
          height: 20,
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(sheetContext).pop(),
        ),
        // side 由 showShadSheet(side: right) 注入（0.58.0 构造函数不收 side）。
        child: DetailPane(db: widget.db, itemId: _selectedItemId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: theme.colorScheme.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 全窗口宽自绘标题栏：左折叠开关 +「monotask」拖动区，右窗口控制三键。
          // 隐藏了 Windows 原生标题栏，拖动/最大化/关闭需自绘。
          ColoredBox(
            color: theme.colorScheme.card,
            child: _TitleBar(
              key: const Key('titlebar'),
              onToggleCollapsed: () => setState(() => _collapsed = !_collapsed),
            ),
          ),
          ShadSeparator.horizontal(
            margin: EdgeInsets.zero,
            color: theme.colorScheme.border,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: _collapsed ? _collapsedWidth : 220,
                  child: _navRail(key: const Key('nav-rail')),
                ),
                ShadSeparator.vertical(
                  margin: EdgeInsets.zero,
                  color: theme.colorScheme.border,
                ),
                Expanded(child: _middleColumn()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navRail({Key? key}) {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      key: key,
      color: theme.colorScheme.card,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final (i, dest) in _destinations.indexed)
            _NavItem(
              key: Key('nav-item-$i'),
              icon: dest.icon,
              label: dest.label,
              selected: i == _selected,
              onTap: () => setState(() => _selected = i),
              trailing: dest.label == '收集' ? _inboxBadge() : null,
            ),
        ],
      ),
    );
  }

  Widget _inboxBadge() {
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchInbox(),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return ShadBadge.secondary(child: Text('$count'));
      },
    );
  }

  Widget _middleColumn() {
    return switch (_selected) {
      0 => ActionsPage(db: widget.db, onOpenDetail: _openDetail),
      1 => ProjectsPage(db: widget.db, onOpenDetail: _openDetail),
      2 => CollectPage(db: widget.db, onOpenDetail: _openDetail),
      3 => BoxesPage(db: widget.db, onOpenDetail: _openDetail),
      _ => SettingsPage(
          db: widget.db,
          themeMode: widget.themeMode,
          pickDirectory: widget.pickDirectory,
          runExport: widget.runExport,
        ),
    };
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  // 宽度阈值：≥96px 显示文字态，<96px 纯图标态。跟随 AnimatedContainer 的
  // 逐帧宽度切换变体（折叠 64 / 展开 220），过渡帧不产生溢出。
  static const _labelThreshold = 96.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= _labelThreshold;
        final selectedChild = ShadButton.secondary(
          width: wide ? double.infinity : 40,
          height: 40,
          padding: wide ? null : EdgeInsets.zero,
          mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
          leading: wide ? Icon(icon, size: 16) : null,
          trailing: wide ? trailing : null,
          onPressed: onTap,
          child: wide
              ? Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                )
              : Icon(icon, size: 18),
        );
        if (selected) return selectedChild;
        return ShadButton.ghost(
          width: wide ? double.infinity : 40,
          height: 40,
          padding: wide ? null : EdgeInsets.zero,
          mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
          leading: wide ? Icon(icon, size: 16) : null,
          trailing: wide ? trailing : null,
          onPressed: onTap,
          child: wide
              ? Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                )
              : Icon(icon, size: 18),
        );
      }),
    );
  }
}

/// 自绘标题栏：占满全窗口宽。Windows：左侧折叠开关 +「monotask」拖动区（双击
/// 最大化/还原），右侧窗口控制按钮。非 Windows：无窗口控制，只有折叠开关行。
class _TitleBar extends StatelessWidget {
  final VoidCallback? onToggleCollapsed;

  const _TitleBar({super.key, this.onToggleCollapsed});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final toggle = ShadIconButton.ghost(
      key: const Key('titlebar-collapse'),
      width: 32,
      height: 32,
      icon: Icon(LucideIcons.panelLeftClose,
          size: 18, color: theme.colorScheme.mutedForeground),
      onPressed: onToggleCollapsed,
    );
    if (!isWindowPlatform) {
      return SizedBox(height: 40, child: Align(alignment: Alignment.centerLeft, child: toggle));
    }
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          toggle,
          Expanded(
            child: GestureDetector(
              onPanStart: (_) => windowManager.startDragging(),
              onDoubleTap: () async {
                if (await windowManager.isMaximized()) {
                  windowManager.unmaximize();
                } else {
                  windowManager.maximize();
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('monotask', style: theme.textTheme.h4),
                ),
              ),
            ),
          ),
          const _WindowButton(
              key: Key('titlebar-minimize'),
              icon: LucideIcons.minus,
              action: _WindowAction.minimize),
          const _WindowButton(
              key: Key('titlebar-maximize'),
              icon: LucideIcons.square,
              action: _WindowAction.maximize),
          const _WindowButton(
              key: Key('titlebar-close'),
              icon: LucideIcons.x,
              action: _WindowAction.close),
        ],
      ),
    );
  }
}

enum _WindowAction { minimize, maximize, close }

/// 窗口控制按钮：hover 高亮，关闭按钮 hover 泛红（Windows 惯例）。
class _WindowButton extends StatelessWidget {
  final IconData icon;
  final _WindowAction action;

  const _WindowButton({super.key, required this.icon, required this.action});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      width: 40,
      height: 40,
      child: ShadIconButton.ghost(
        width: 40,
        height: 40,
        icon: Icon(icon, size: 14, color: theme.colorScheme.mutedForeground),
        hoverBackgroundColor: action == _WindowAction.close
            ? const Color(0xFFE81123)
            : theme.colorScheme.accent,
        onPressed: () => switch (action) {
          _WindowAction.minimize => windowManager.minimize(),
          _WindowAction.maximize => _toggleMaximize(),
          _WindowAction.close => windowManager.close(), // SetQuitOnClose(true)，即退出应用
        },
      ),
    );
  }

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }
}
