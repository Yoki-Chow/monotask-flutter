import 'dart:io' show Directory;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../db/app_database.dart';
import 'actions/actions_page.dart';
import 'boxes/boxes_page.dart';
import 'collect/collect_page.dart';
import 'detail/detail_pane.dart';
import 'projects/projects_page.dart';
import 'settings/settings_page.dart';

/// 侧栏工作台壳（DECISIONS.md 2026-11-09 决策）：
/// 左导航 ｜ 中列表 ｜ 右详情。判断 / 回顾等沉浸流程占用中列；
/// 底栏五 Tab 契约在侧栏形态下保持同序：行动 / 项目 / 收集 / 沉淀 / 设置。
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
  final _selectedItemId = ValueNotifier<String?>(null);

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

  void _openDetail(String id) => _selectedItemId.value = id;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: theme.colorScheme.background,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 220, child: _navRail()),
          ShadSeparator.vertical(
            margin: EdgeInsets.zero,
            color: theme.colorScheme.border,
          ),
          Expanded(child: _middleColumn()),
          ShadSeparator.vertical(
            margin: EdgeInsets.zero,
            color: theme.colorScheme.border,
          ),
          SizedBox(width: 300, child: DetailPane(db: widget.db, itemId: _selectedItemId)),
        ],
      ),
    );
  }

  Widget _navRail() {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: theme.colorScheme.card,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 16),
            child: Text('monotask', style: theme.textTheme.h4),
          ),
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: selected
          ? ShadButton.secondary(
              width: double.infinity,
              mainAxisAlignment: MainAxisAlignment.start,
              leading: Icon(icon, size: 16),
              trailing: trailing,
              onPressed: onTap,
              child: Text(label),
            )
          : ShadButton.ghost(
              width: double.infinity,
              mainAxisAlignment: MainAxisAlignment.start,
              leading: Icon(icon, size: 16),
              trailing: trailing,
              onPressed: onTap,
              child: Text(label),
            ),
    );
  }
}
