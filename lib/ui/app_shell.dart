import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../db/app_database.dart';
import 'collect/collect_page.dart';

/// 侧栏工作台壳（DECISIONS.md 2026-11-09 决策）：
/// 左导航 ｜ 中列表 ｜ 右详情。判断 / 回顾等沉浸流程占用中列；
/// 底栏五 Tab 契约在侧栏形态下成为导航分组的展开项，入口语义不变。
class AppShell extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  const AppShell({super.key, required this.db, required this.themeMode});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selected = 0;

  static const _destinations = [
    (label: '收集', icon: LucideIcons.inbox),
    (label: '行动', icon: LucideIcons.circleCheck),
    (label: '项目', icon: LucideIcons.folder),
    (label: '沉淀', icon: LucideIcons.archive),
    (label: '设置', icon: LucideIcons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: theme.colorScheme.background,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 220, child: _navRail()),
          ShadSeparator.vertical(color: theme.colorScheme.border),
          Expanded(child: _middleColumn()),
          ShadSeparator.vertical(color: theme.colorScheme.border),
          const SizedBox(width: 300, child: _DetailPane()),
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
              trailing: i == 0 ? _inboxBadge() : null,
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
      0 => CollectPage(db: widget.db),
      _ => _PendingView(label: _destinations[_selected].label),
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

class _PendingView extends StatelessWidget {
  final String label;

  const _PendingView({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Center(
      child: Text('「$label」模块待落地', style: theme.textTheme.muted),
    );
  }
}

class _DetailPane extends StatelessWidget {
  const _DetailPane();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Center(
      child: Text('条目详情', style: theme.textTheme.muted),
    );
  }
}
