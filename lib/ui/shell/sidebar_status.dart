import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';

/// sidebar.dart 拆出的状态与计数组件：同步状态按钮、折叠开关、标签计数、导航计数。

/// 同步状态按钮（UI-SHELL-9）：绿点 +「仅本地」；折叠态只剩绿点，居中到
/// x=32（rail 内）。悬停手型；同步通道实现之前点击无动作（2026-12-07 已确认），
/// 不弹提示。
class SidebarSyncStatus extends StatelessWidget {
  final bool collapsedOnly;

  const SidebarSyncStatus({super.key, this.collapsedOnly = false});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final dot = Container(
      key: const Key('sync-dot'),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        // 绿点读主题色板 token（UI-SHELL-9 / UI-SHELL-12），
        // 深色用 AppColorsDark.success，不写死浅色值。
        color: colors.custom['success'],
        shape: BoxShape.circle,
      ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 同步通道未实现：点击无动作，不弹提示。
        onTap: () {},
        child: collapsedOnly
            ? SizedBox(
                key: const Key('sync-status'),
                height: 24,
                child: Center(child: dot),
              )
            : Row(
                key: const Key('sync-status'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  dot,
                  const SizedBox(width: 10),
                  // Flexible：侧栏宽度过渡的中帧给到不足宽时文字截断，不溢出。
                  Flexible(
                    child: Text(
                      '仅本地',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.custom['textFaint'],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// 折叠开关（侧栏左下角 / Ctrl+B）。
class SidebarCollapseToggle extends StatelessWidget {
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  const SidebarCollapseToggle({
    super.key,
    required this.collapsed,
    required this.onToggleCollapsed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Tooltip(
      message: collapsed ? '展开边栏' : '折叠边栏',
      waitDuration: const Duration(milliseconds: 300),
      child: ShadIconButton.ghost(
        key: const Key('sidebar-collapse'),
        width: 32,
        height: 32,
        padding: EdgeInsets.zero,
        icon: Icon(
          collapsed ? LucideIcons.panelLeftOpen : LucideIcons.panelLeftClose,
          size: 16,
          color: colors.mutedForeground,
        ),
        onPressed: onToggleCollapsed,
      ),
    );
  }

}

/// 标签计数：按 tags.md filtering 解析组 = 挂组 ∪ 子标签，取行动数。
class SidebarTagCount extends StatelessWidget {
  final AppDatabase db;
  final String tagID;
  const SidebarTagCount({super.key, required this.db, required this.tagID});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final style = theme.textTheme.custom['caption']!.copyWith(
      color: theme.colorScheme.custom['textFaint'],
    );
    return FutureBuilder<Set<String>>(
      future: TagService(db).filterTagIDs(tagID),
      builder: (context, resolved) {
        final ids = resolved.data;
        if (ids == null) return Text('', style: style);
        return StreamBuilder<List<TaskItem>>(
          stream: db.watchActionsTagged(ids),
          builder: (context, snapshot) =>
              Text('${snapshot.data?.length ?? 0}', style: style),
        );
      },
    );
  }
}

/// 一级导航计数（行动 / 项目 / 收件箱）与「沉淀」分区计数（未来可能会 /
/// 参考资料 / 归档 / 回收站）：展开 = 12 号 textFaint（选中 accent）；
/// 折叠 = 22x16 药丸（选中蓝底白字，否则 surfaceHigh 底 + border 描边 + muted 字）。
class SidebarCountText extends StatelessWidget {
  final Stream<List<TaskItem>> stream;
  final bool accent;
  final bool pill;
  const SidebarCountText({super.key, required this.stream, required this.accent, this.pill = false});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return StreamBuilder<List<TaskItem>>(
      stream: stream,
      builder: (context, snapshot) {
        final count = snapshot.data?.length;
        if (count == null) return const SizedBox.shrink();
        if (!pill) {
          return Text(
            '$count',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: accent ? colors.primary : colors.custom['textFaint'],
            ),
          );
        }
        return Container(
          key: const Key('nav-count-pill'),
          width: 22,
          height: 16,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent ? colors.primary : colors.custom['surfaceHigh'],
            border: accent ? null : Border.all(color: colors.border),
            borderRadius: const BorderRadius.all(Radius.circular(8)),
          ),
          child: Text(
            '$count',
            maxLines: 1,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: accent ? colors.background : colors.mutedForeground,
            ),
          ),
        );
      },
    );
  }
}
