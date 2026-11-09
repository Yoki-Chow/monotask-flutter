import 'package:flutter/material.dart';

import '../db/app_database.dart';
import 'collect/collect_page.dart';

/// 侧栏工作台壳（DECISIONS.md 2026-11-09 决策）：
/// 左导航 ｜ 中列表 ｜ 右详情。判断 / 回顾等沉浸流程占用中列；
/// 底栏五 Tab 契约在侧栏形态下成为导航分组的展开项，入口语义不变。
class AppShell extends StatefulWidget {
  final AppDatabase db;

  const AppShell({super.key, required this.db});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selected = 0;

  static const _destinations = [
    (label: '收集', icon: Icons.inbox),
    (label: '行动', icon: Icons.check_circle_outline),
    (label: '项目', icon: Icons.folder_outlined),
    (label: '沉淀', icon: Icons.inventory_2_outlined),
    (label: '设置', icon: Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          SizedBox(width: 200, child: _navRail()),
          const VerticalDivider(width: 1),
          Expanded(child: _middleColumn()),
          const VerticalDivider(width: 1),
          const SizedBox(width: 300, child: _DetailPane()),
        ],
      ),
    );
  }

  Widget _navRail() {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 16),
            child: Text(
              'monotask',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final (i, dest) in _destinations.indexed)
            _NavItem(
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
        return Text('$count');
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
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: selected ? scheme.primary : null),
      title: Text(label),
      selected: selected,
      selectedTileColor: scheme.secondaryContainer,
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _PendingView extends StatelessWidget {
  final String label;

  const _PendingView({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(child: Text('「$label」模块待落地'));
  }
}

class _DetailPane extends StatelessWidget {
  const _DetailPane();

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('条目详情'));
  }
}
