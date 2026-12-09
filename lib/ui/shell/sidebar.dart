import 'package:flutter/material.dart' show Scrollbar, Tooltip;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../tokens.dart';
import 'app_router.dart';
import 'saved_views.dart';

/// 侧栏（UI-SHELL-2，2026-12-07 改版）：一级项 行动 / 项目 / 收集（带计数）
/// → 「清单视图」分区 → 「沉淀」分区（未来可能会 / 参考资料 / 归档 / 回收站，
/// 各带计数；回顾）→ 「标签 · 两级分组」分区 → 底部两行（设置；同步状态按钮
/// 与折叠开关同一行）。折叠态 64px：一级项与「沉淀」五项成 44x44 图标块，
/// 清单视图与标签分区隐藏（UI-SHELL-4）。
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

  /// 「沉淀」分区五项（UI-SHELL-2）：前四项带计数，回顾不带；都是带返回的
  /// 页面（push / back，UI-SHELL-10）。
  static const _boxesItems = [
    (route: AppRoute.someday, label: '未来可能会', icon: LucideIcons.calendarClock),
    (route: AppRoute.reference, label: '参考资料', icon: LucideIcons.bookMarked),
    (route: AppRoute.archive, label: '归档', icon: LucideIcons.archive),
    (route: AppRoute.trash, label: '回收站', icon: LucideIcons.trash),
    (route: AppRoute.review, label: '回顾', icon: LucideIcons.refreshCw),
  ];

  /// 沉淀分区的计数流（前四项；回顾无计数）。
  Stream<List<TaskItem>> _boxesCountStream(AppRoute route) => switch (route) {
    AppRoute.someday => db.watchSomeday(),
    AppRoute.reference => db.watchReference(),
    AppRoute.archive => db.watchArchived(),
    _ => db.watchTrashed(),
  };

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
                    for (final (i, dest) in [
                      (
                        route: AppRoute.actions,
                        label: '行动',
                        icon: LucideIcons.circleCheck,
                      ),
                      (
                        route: AppRoute.projects,
                        label: '项目',
                        icon: LucideIcons.folder,
                      ),
                      (
                        route: AppRoute.collect,
                        label: '收集',
                        icon: LucideIcons.inbox,
                      ),
                    ].indexed)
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
                          count: _CountText(
                            stream: switch (dest.route) {
                              AppRoute.actions => db.watchActions(),
                              AppRoute.projects => db.watchProjects(),
                              _ => db.watchInbox(),
                            },
                            accent: highlight == dest.route,
                            pill: !wide,
                          ),
                          onTap: () => router.enter(dest.route),
                        ),
                      ),
                    // 清单视图分区（UI-FLT-2 / UI-SHELL-2 / UI-FLT-7）：内置
                    // 「等待中」固定在滚动区外（UI-SHELL-18），用户保存的视图
                    // 在分区滚动区内排在其后；分区不随保存视图数隐藏。折叠态
                    // 整个分区隐藏（UI-SHELL-4）。
                    AnimatedBuilder(
                      animation: savedViews,
                      builder: (context, _) => _Section(
                        railCollapsed: !wide,
                        caption: '清单视图',
                        titleKey: const Key('sidebar-section-savedViews'),
                        scrollKey: const Key('sidebar-scroll-savedViews'),
                        pinned: [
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
                        ],
                        children: [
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
                    // 「沉淀」分区（UI-SHELL-2）：展开 = 标题 + 五项；侧栏折叠 =
                    // 五项 44x44 图标块，标题不渲染（UI-SHELL-4）。固定五行，
                    // 不超内容区上限，无滚动区（UI-SHELL-18）。
                    _Section(
                      railCollapsed: !wide,
                      caption: '沉淀',
                      titleKey: const Key('sidebar-section-boxes'),
                      keepChildrenWhenRailCollapsed: true,
                      children: [
                        for (final dest in _boxesItems)
                          _SidebarItem(
                            key: Key('nav-${dest.route.name}'),
                            icon: dest.icon,
                            label: dest.label,
                            sub: wide,
                            selected: highlight == dest.route,
                            collapsed: !wide,
                            count: dest.route == AppRoute.review
                                ? null
                                : _CountText(
                                    stream: _boxesCountStream(dest.route),
                                    accent: highlight == dest.route,
                                    pill: !wide,
                                  ),
                            onTap: () => router.push(dest.route),
                          ),
                      ],
                    ),
                    _TagSection(
                      railCollapsed: !wide,
                      db: db,
                      router: router,
                    ),
                  ],
                ),
              ),
              // 底部两行（UI-SHELL-2）：设置一行；同步状态按钮（左）与折叠
              // 开关（右）同一行。折叠态只剩绿点（居中 x=32），开关独占一行。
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
                      key: const Key('nav-item-3'),
                      icon: LucideIcons.settings,
                      label: '设置',
                      selected: router.current == AppRoute.settings,
                      collapsed: !wide,
                      // push 而不是 enter：栈里留住进入前的页面，
                      // 设置页「返回」（UI-SET-13 / UX-SET-1）回的就是它。
                      onTap: () => router.push(AppRoute.settings),
                    ),
                    if (wide) ...[
                      const SizedBox(height: AppTokens.space2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Expanded 托底：244↔64 的 200ms 宽度过渡中帧宽 < 110
                          // 时，固定宽的同步行 + 开关会横向溢出（基线 drive 的
                          // UI-SHELL-4 偶发 RenderFlex overflowed by 12px）。
                          const Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _SyncStatus(),
                            ),
                          ),
                          _CollapseToggle(
                            collapsed: collapsed,
                            onToggleCollapsed: onToggleCollapsed,
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: AppTokens.space2),
                      const _SyncStatus(collapsedOnly: true),
                      const SizedBox(height: AppTokens.space2),
                      Align(
                        alignment: Alignment.center,
                        child: _CollapseToggle(
                          collapsed: collapsed,
                          onToggleCollapsed: onToggleCollapsed,
                        ),
                      ),
                    ],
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
}

/// 同步状态按钮（UI-SHELL-9）：绿点 +「仅本地」；折叠态只剩绿点，居中到
/// x=32（rail 内）。悬停手型；同步通道实现之前点击无动作（2026-12-07 已确认），
/// 不弹提示。
class _SyncStatus extends StatelessWidget {
  final bool collapsedOnly;

  const _SyncStatus({this.collapsedOnly = false});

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
class _CollapseToggle extends StatelessWidget {
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  const _CollapseToggle({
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

/// 分区（UI-SHELL-2 / UI-SHELL-18）：标题是折叠按钮（[titleKey] =
/// `sidebar-section-<名>`），点标题展开或收起该分区，收起时只剩标题；折叠状态
/// 只在本次运行内保持（组件内存态，不写库、不跨重启）。内容区在滚动区
///（[scrollKey] = `sidebar-scroll-<名>`）内最高 5 行，高度按内容行高算足 5 行
///（AppTokens.sidebarSectionMaxHeight：38 号行 206、二级 32 号行 168），超出在
/// 分区内上下滚动；[pinned] 是滚动区外的固定项（「等待中」）。[scrollKey] 为
/// null 或内容不足五行时滚动区收缩到内容高度，不出滚动条（「沉淀」固定五行，
/// 永不超出）。[keepChildrenWhenRailCollapsed] = true 的分区（「沉淀」）在侧栏
/// 折叠态保留子项（44x44 图标块），只隐藏标题（UI-SHELL-4）；其余分区侧栏折叠
/// 态整体隐藏。
class _Section extends StatefulWidget {
  final bool railCollapsed;
  final String caption;
  final Key? titleKey;
  final Key? scrollKey;
  final List<Widget> children;
  final List<Widget> pinned;
  final bool keepChildrenWhenRailCollapsed;

  const _Section({
    required this.railCollapsed,
    required this.caption,
    this.titleKey,
    this.scrollKey,
    this.children = const [],
    this.pinned = const [],
    this.keepChildrenWhenRailCollapsed = false,
  });

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  /// 分区展开态（UI-SHELL-18）：默认展开，只在本次运行内保持。
  bool _open = true;
  ScrollController? _scrollController;

  @override
  void dispose() {
    _scrollController?.dispose();
    super.dispose();
  }

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    if (widget.railCollapsed) {
      if (!widget.keepChildrenWhenRailCollapsed) {
        // 侧栏折叠态不显示分区与二级项（行动-折叠边栏 页只有主项 + 沉淀五项 + 设置）。
        return const SizedBox.shrink();
      }
      // 「沉淀」分区：只剩五项图标块，每项节距 54（块 44 + 间 10）。
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in widget.children)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: child,
            ),
        ],
      );
    }
    if (widget.scrollKey != null && _scrollController == null) {
      _scrollController = ScrollController();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            key: widget.titleKey,
            caption: widget.caption,
            onTap: _toggle,
          ),
          if (_open) ...[
            const SizedBox(height: 6),
            // 固定项在滚动区外（UI-SHELL-18：「等待中」不随分区内滚动移动）。
            for (final child in widget.pinned)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: child,
              ),
            if (widget.scrollKey != null)
              ConstrainedBox(
                // 上限按内容行高算足 5 行（UI-SHELL-18）。现有滚动分区
                // （清单视图、标签）的行都是二级 32 号行；38 号行的上限由
                // 同一公式给出（4*42+38=206），出现 38 号行滚动分区时用它。
                constraints: BoxConstraints(
                  maxHeight: AppTokens.sidebarSectionMaxHeight(
                    AppTokens.sidebarSubItemHeight,
                    AppTokens.sidebarSubItemPitch,
                  ),
                ),
                child: Scrollbar(
                  controller: _scrollController,
                  // 分区内容（保存的视图、标签）随用户数据增长：ListView.builder，
                  // itemBuilder 只为布局到的行包节距。shrinkWrap 保持：内容不足
                  // 五行时滚动区仍收缩到内容高度（UI-SHELL-18）。
                  child: ListView.builder(
                    key: widget.scrollKey,
                    controller: _scrollController,
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: widget.children.length,
                    // 二级项节距 34 = 行高 32 + 2。
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: widget.children[index],
                    ),
                  ),
                ),
              )
            else
              for (final child in widget.children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: child,
                ),
          ],
        ],
      ),
    );
  }
}

/// 分区标题折叠按钮（UI-SHELL-18）：fs=12 粗体 textFaint，20 高，悬停底
/// surfaceHigh（_HoverTile 语义为 button）。
class _SectionHeader extends StatelessWidget {
  final String caption;
  final VoidCallback onTap;

  const _SectionHeader({super.key, required this.caption, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      height: 20,
      child: _HoverTile(
        selected: false,
        onTap: onTap,
        semanticsLabel: caption,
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
    );
  }
}

/// 标签分区（UI-FLT-3 / UI-SHELL-18）：分组标题是折叠按钮；内容区滚动上限同
/// 其他分区；组可单独折叠收起子标签（组行尾箭头，组行本身仍是筛选入口
/// UX-FLT-2）。折叠状态只在本次运行内保持。
class _TagSection extends StatefulWidget {
  final bool railCollapsed;
  final AppDatabase db;
  final AppRouter router;

  const _TagSection({
    required this.railCollapsed,
    required this.db,
    required this.router,
  });

  @override
  State<_TagSection> createState() => _TagSectionState();
}

class _TagSectionState extends State<_TagSection> {
  /// 收起的组 id 集合（组行箭头切换，UI-SHELL-18）。
  final Set<String> _collapsedGroups = {};

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Tag>>(
      stream: widget.db.watchTags(),
      builder: (context, snapshot) {
        final tags = (snapshot.data ?? const <Tag>[])
            .where((t) => !t.deleted)
            .toList();
        final children = tags.where((t) => t.parentID != null).toList();
        final roots = tags.where((t) => t.parentID == null).toList();
        final router = widget.router;
        return _Section(
          railCollapsed: widget.railCollapsed,
          caption: '标签 · 两级分组',
          titleKey: const Key('sidebar-section-tags'),
          scrollKey: const Key('sidebar-scroll-tags'),
          children: [
            for (final root in roots) ...[
              _TagItem(
                db: widget.db,
                tag: root,
                group: root.isGroup,
                selected:
                    router.current == AppRoute.actions &&
                    router.arg is TagFilterArg &&
                    (router.arg as TagFilterArg).tagID == root.id,
                collapsed: widget.railCollapsed,
                groupCollapsed: _collapsedGroups.contains(root.id),
                onToggleGroup: root.isGroup
                    ? () => setState(() {
                          if (_collapsedGroups.contains(root.id)) {
                            _collapsedGroups.remove(root.id);
                          } else {
                            _collapsedGroups.add(root.id);
                          }
                        })
                    : null,
                onTap: () => router.enter(
                  AppRoute.actions,
                  arg: TagFilterArg(root.id),
                ),
              ),
              if (root.isGroup && !_collapsedGroups.contains(root.id))
                for (final child in children)
                  if (child.parentID == root.id)
                    _TagItem(
                      db: widget.db,
                      tag: child,
                      group: false,
                      child: true,
                      selected:
                          router.current == AppRoute.actions &&
                          router.arg is TagFilterArg &&
                          (router.arg as TagFilterArg).tagID == child.id,
                      collapsed: widget.railCollapsed,
                      onTap: () => router.enter(
                        AppRoute.actions,
                        arg: TagFilterArg(child.id),
                      ),
                    ),
            ],
          ],
        );
      },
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
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
/// 组行带折叠箭头（[onToggleGroup] 非空）：点箭头收起 / 展开该组的子标签
/// （UI-SHELL-18），点行其余部分仍是筛选入口（UX-FLT-2）。
class _TagItem extends StatelessWidget {
  final AppDatabase db;
  final Tag tag;
  final bool group;
  final bool child;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final bool groupCollapsed;
  final VoidCallback? onToggleGroup;

  const _TagItem({
    required this.db,
    required this.tag,
    required this.group,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.child = false,
    this.groupCollapsed = false,
    this.onToggleGroup,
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
                    fontWeight: group ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (onToggleGroup != null)
                // 组折叠箭头：命中区拉大到整行高，内层 GestureDetector 截获
                // 箭头区域的点按，不触发组行的筛选。
                GestureDetector(
                  key: Key('sidebar-tag-toggle-${tag.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleGroup,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      groupCollapsed
                          ? LucideIcons.chevronRight
                          : LucideIcons.chevronDown,
                      size: 14,
                      color: colors.custom['textFaint'],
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

/// 一级导航计数（行动 / 项目 / 收件箱）与「沉淀」分区计数（未来可能会 /
/// 参考资料 / 归档 / 回收站）：展开 = 12 号 textFaint（选中 accent）；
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
