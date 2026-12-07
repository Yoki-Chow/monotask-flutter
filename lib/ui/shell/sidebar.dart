import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../tokens.dart';
import 'app_router.dart';
import 'saved_views.dart';

/// 侧栏（01-行动 页：40,76 244x860 #F7F7F9，右缘 1px #E9EAEE 分隔线）。
/// 自上而下：行动 / 项目 / 收集 / 沉淀（带计数）→ 清单视图 → 标签·两级分组（带计数）
/// → 底部 设置 / 同步状态 / 折叠开关。折叠态 64px 纯图标 + 计数（行动-折叠边栏 页）。
class Sidebar extends StatelessWidget {
  final AppDatabase db;
  final SavedViewsStore savedViews;
  final AppRouter router;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  const Sidebar({
    super.key,
    required this.db,
    required this.savedViews,
    required this.router,
    required this.collapsed,
    required this.onToggleCollapsed,
  });

  static const _destinations = [
    (route: AppRoute.actions, label: '行动', icon: LucideIcons.circleCheck),
    (route: AppRoute.projects, label: '项目', icon: LucideIcons.folder),
    (route: AppRoute.collect, label: '收集', icon: LucideIcons.inbox),
    (route: AppRoute.boxes, label: '沉淀', icon: LucideIcons.archive),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    // 高亮跟随路由：侧栏不在壳层 _content 的 ListenableBuilder 子树里，
    // 自己监听 router，否则跨分区导航后高亮停在旧分区（PR7 golden 发现）。
    return AnimatedBuilder(
      animation: router,
      builder: (context, _) {
        final highlight = router.current.section;
        return AnimatedContainer(
      key: const Key('nav-rail'),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: collapsed
          ? AppTokens.sidebarCollapsedWidth
          : AppTokens.sidebarWidth,
      color: colors.custom['surfaceLow'],
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 内容变体按当前宽度阈值切换（而非目标状态），
          // 64↔244 的 200ms 宽度动画过程中不会出现文字溢出。
          final wide = constraints.maxWidth >= 96;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  // 折叠态内缩 10（01-行动-p01：块 44 在 rail 内 x 10..54），
                  // 展开 12（elements.tsv 基础页块 40 内缩 12）。
                  padding: EdgeInsets.fromLTRB(
                    wide ? AppTokens.sidebarInset : 10,
                    AppTokens.pagePaddingTop,
                    wide ? AppTokens.sidebarInset : 10,
                    AppTokens.space2,
                  ),
                  children: [
                    for (final (i, dest) in _destinations.indexed)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: wide ? AppTokens.space1 : 10,
                        ),
                        child: _SidebarItem(
                          key: Key('nav-item-$i'),
                          icon: dest.icon,
                          label: dest.label,
                          selected: highlight == dest.route,
                          collapsed: !wide,
                          count: switch (dest.route) {
                            AppRoute.actions => _CountText(
                              stream: db.watchActions(),
                              accent: highlight == dest.route,
                              pill: !wide,
                            ),
                            AppRoute.projects => _CountText(
                              stream: db.watchProjects(),
                              accent: highlight == dest.route,
                              pill: !wide,
                            ),
                            AppRoute.collect => _CountText(
                              stream: db.watchInbox(),
                              accent: highlight == dest.route,
                              pill: !wide,
                            ),
                            _ => null,
                          },
                          onTap: () => router.enter(dest.route),
                        ),
                      ),
                    // 清单视图分区（UI-FLT-2 / UI-SHELL-2 / UI-FLT-7）：内置
                    // 「等待中」常显（计数 = 等待中条数，清空后仍在计数 0），
                    // 用户保存的视图排在其后；分区不随保存视图数隐藏。
                    AnimatedBuilder(
                      animation: savedViews,
                      builder: (context, _) => _Section(
                        collapsed: !wide,
                        caption: '清单视图',
                        children: [
                          _SidebarItem(
                            key: const Key('saved-view-waiting'),
                            icon: LucideIcons.hourglass,
                            label: '等待中',
                            sub: true,
                            selected:
                                router.current == AppRoute.actions &&
                                router.arg is WaitingViewArg,
                            collapsed: !wide,
                            count: _CountText(
                              stream: db.watchWaiting(),
                              accent:
                                  router.current == AppRoute.actions &&
                                  router.arg is WaitingViewArg,
                              pill: !wide,
                            ),
                            onTap: () => router.enter(
                              AppRoute.actions,
                              arg: const WaitingViewArg(),
                            ),
                          ),
                          for (final view in savedViews.views)
                            _SidebarItem(
                              key: Key('saved-view-${view.id}'),
                              icon: LucideIcons.list,
                              label: view.name,
                              sub: true,
                              selected:
                                  router.current == AppRoute.actions &&
                                  router.arg is SavedViewArg &&
                                  (router.arg as SavedViewArg).viewID ==
                                      view.id,
                              collapsed: !wide,
                              onTap: () => router.enter(
                                AppRoute.actions,
                                arg: SavedViewArg(view.id),
                              ),
                            ),
                        ],
                      ),
                    ),
                    StreamBuilder<List<Tag>>(
                      stream: db.watchTags(),
                      builder: (context, snapshot) {
                        final tags = (snapshot.data ?? const <Tag>[])
                            .where((t) => !t.deleted)
                            .toList();
                        final children = tags
                            .where((t) => t.parentID != null)
                            .toList();
                        final roots = tags
                            .where((t) => t.parentID == null)
                            .toList();
                        return _Section(
                          collapsed: !wide,
                          caption: '标签 · 两级分组',
                          children: [
                            for (final root in roots) ...[
                              _TagItem(
                                db: db,
                                tag: root,
                                group: root.isGroup,
                                selected:
                                    router.current == AppRoute.actions &&
                                    router.arg is TagFilterArg &&
                                    (router.arg as TagFilterArg).tagID ==
                                        root.id,
                                collapsed: !wide,
                                onTap: () => router.enter(
                                  AppRoute.actions,
                                  arg: TagFilterArg(root.id),
                                ),
                              ),
                              if (root.isGroup)
                                for (final child in children)
                                  if (child.parentID == root.id)
                                    _TagItem(
                                      db: db,
                                      tag: child,
                                      group: false,
                                      child: true,
                                      selected:
                                          router.current == AppRoute.actions &&
                                          router.arg is TagFilterArg &&
                                          (router.arg as TagFilterArg).tagID ==
                                              child.id,
                                      collapsed: !wide,
                                      onTap: () => router.enter(
                                        AppRoute.actions,
                                        arg: TagFilterArg(child.id),
                                      ),
                                    ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppTokens.sidebarInset,
                  0,
                  AppTokens.sidebarInset,
                  AppTokens.space4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SidebarItem(
                      key: const Key('nav-item-4'),
                      icon: LucideIcons.settings,
                      label: '设置',
                      selected: router.current == AppRoute.settings,
                      collapsed: !wide,
                      // push 而不是 enter：栈里留住进入前的页面，
                      // 设置页「返回」（UI-SET-13 / UX-SET-1）回的就是它。
                      onTap: () => router.push(AppRoute.settings),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Row(
                      key: const Key('sync-status'),
                      // 折叠态点居中到 x=32（页稿画在 x=24，看是画图偏移，居中更合理）。
                      mainAxisAlignment: wide
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.center,
                      children: [
                        if (wide) ...[
                          Container(
                            key: const Key('sync-dot'),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              // 绿点读主题色板 token（UI-SHELL-9 / UI-SHELL-12），
                              // 深色用 AppColorsDark.success，不写死浅色值。
                              color: colors.custom['success'],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('仅本地', style: _captionStyle(theme, colors)),
                        ] else
                          Container(
                            key: const Key('sync-dot'),
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(top: 8),
                            decoration: BoxDecoration(
                              color: colors.custom['success'],
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppTokens.space2),
                    Align(
                      alignment: wide ? Alignment.centerLeft : Alignment.center,
                      child: Tooltip(
                        message: collapsed ? '展开边栏' : '折叠边栏',
                        waitDuration: const Duration(milliseconds: 300),
                        child: ShadIconButton.ghost(
                          key: const Key('sidebar-collapse'),
                          width: 32,
                          height: 32,
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            collapsed
                                ? LucideIcons.panelLeftOpen
                                : LucideIcons.panelLeftClose,
                            size: 16,
                            color: colors.mutedForeground,
                          ),
                          onPressed: onToggleCollapsed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
        );
      },
    );
  }

  static TextStyle _captionStyle(ShadThemeData theme, ShadColorScheme colors) =>
      theme.textTheme.custom['caption']!.copyWith(
        color: colors.custom['textFaint'],
      );
}

/// 分区说明（「清单视图」「标签 · 两级分组」：fs=12 粗体 #8A8D96，20 高）。
class _Section extends StatelessWidget {
  final bool collapsed;
  final String caption;
  final List<Widget> children;
  const _Section({
    required this.collapsed,
    required this.caption,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    if (collapsed) {
      // 折叠态不显示分区与二级项（行动-折叠边栏 页只有 4 个主项 + 设置）。
      return const SizedBox.shrink();
    }
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 20,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: AppTokens.space3),
                child: Text(
                  caption,
                  style: theme.textTheme.custom['captionStrong']!.copyWith(
                    color: theme.colorScheme.custom['textFaint'],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 二级项节距 34 = 行高 32 + 2。
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 2), child: child),
        ],
      ),
    );
  }
}

/// 侧栏项：一级 38 高（节距 42），二级 32 高（节距 34）；选中底 accentSoft、
/// 文字与图标 accent；计数 12 号 textFaint（选中时 accent）。
class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final bool sub;
  final Widget? count;
  final VoidCallback onTap;

  const _SidebarItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.sub = false,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = selected ? colors.primary : colors.foreground;
    final iconColor = selected ? colors.primary : colors.mutedForeground;
    if (collapsed) {
      // 01-行动-p01：块 44x44、圆角 12；计数药丸贴块右上并外扩 4（rail 内 x 36..58）。
      return SizedBox(
        height: 44,
        child: Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 300),
          child: _HoverTile(
            selected: selected,
            radius: 12,
            onTap: onTap,
            semanticsLabel: label,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 20, color: iconColor),
                if (count != null) Positioned(top: 2, right: -4, child: count!),
              ],
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: sub
          ? AppTokens.sidebarSubItemHeight
          : AppTokens.sidebarItemHeight,
      child: _HoverTile(
        selected: selected,
        onTap: onTap,
        semanticsLabel: label,
        child: Padding(
          padding: EdgeInsets.only(
            left: sub ? 12 : AppTokens.space3,
            right: AppTokens.space3,
          ),
          child: Row(
            children: [
              Icon(icon, size: sub ? 14 : 16, color: iconColor),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.p.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              ?count,
            ],
          ),
        ),
      ),
    );
  }
}

/// 标签项：组 / 独立标签显示 `#名`（14/600 text），组内子标签缩进 22 显示名（14/400 textSub）。
class _TagItem extends StatelessWidget {
  final AppDatabase db;
  final Tag tag;
  final bool group;
  final bool child;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  const _TagItem({
    required this.db,
    required this.tag,
    required this.group,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.child = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final iconColor = selected
        ? colors.primary
        : (child ? colors.custom['textFaint'] : colors.primary);
    final label = child ? tag.name : '#${tag.name}';
    return SizedBox(
      height: AppTokens.sidebarSubItemHeight,
      child: _HoverTile(
        key: Key('sidebar-tag-${tag.id}'),
        selected: selected,
        onTap: onTap,
        semanticsLabel: label,
        child: Padding(
          padding: EdgeInsets.only(
            left: child ? 34 : 12,
            right: AppTokens.space3,
          ),
          child: Row(
            children: [
              Icon(LucideIcons.tag, size: 13, color: iconColor),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.p.copyWith(
                    color: selected
                        ? colors.primary
                        : (child ? colors.mutedForeground : colors.foreground),
                    fontWeight: group ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              _TagCount(db: db, tagID: tag.id),
            ],
          ),
        ),
      ),
    );
  }
}

/// 侧栏可点击行：选中底 accentSoft，悬停底 surfaceHigh，圆角 4（折叠态 12）。
/// 语义为 button + selected + 名称（audit C2：UIA 树里原是裸 text 节点）。
/// 不用 InkWell：壳层树里没有 Material 祖先。
class _HoverTile extends StatefulWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double? radius;
  final String? semanticsLabel;

  const _HoverTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.radius,
    this.semanticsLabel,
  });

  @override
  State<_HoverTile> createState() => _HoverTileState();
}

class _HoverTileState extends State<_HoverTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final bg = widget.selected
        ? colors.accent
        : (_hovered
              ? colors.custom['surfaceHigh']
              : colors.background.withValues(alpha: 0));
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticsLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.all(
                Radius.circular(widget.radius ?? AppTokens.radiusControl),
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// 标签计数：按 tags.md filtering 解析组 = 挂组 ∪ 子标签，取行动数。
class _TagCount extends StatelessWidget {
  final AppDatabase db;
  final String tagID;
  const _TagCount({required this.db, required this.tagID});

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

/// 一级导航计数（行动 / 项目 / 收件箱）：展开 = 12 号 textFaint（选中 accent）；
/// 折叠 = 22x16 药丸（选中蓝底白字，否则 surfaceHigh 底 + border 描边 + muted 字）。
class _CountText extends StatelessWidget {
  final Stream<List<TaskItem>> stream;
  final bool accent;
  final bool pill;
  const _CountText({required this.stream, required this.accent, this.pill = false});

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
