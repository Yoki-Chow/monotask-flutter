import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../tokens.dart';
import 'app_router.dart';
import 'saved_views.dart';
import 'sidebar_items.dart';
import 'sidebar_sections.dart';
import 'sidebar_status.dart';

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
                        child: SidebarItem(
                          key: Key('nav-item-$i'),
                          icon: dest.icon,
                          label: dest.label,
                          selected: highlight == dest.route,
                          collapsed: !wide,
                          count: SidebarCountText(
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
                      builder: (context, _) => SidebarSection(
                        railCollapsed: !wide,
                        caption: '清单视图',
                        titleKey: const Key('sidebar-section-savedViews'),
                        scrollKey: const Key('sidebar-scroll-savedViews'),
                        pinned: [
                          SidebarItem(
                            key: const Key('saved-view-waiting'),
                            icon: LucideIcons.hourglass,
                            label: '等待中',
                            sub: true,
                            selected:
                                router.current == AppRoute.actions &&
                                router.arg is WaitingViewArg,
                            collapsed: !wide,
                            count: SidebarCountText(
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
                            SidebarItem(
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
                    SidebarSection(
                      railCollapsed: !wide,
                      caption: '沉淀',
                      titleKey: const Key('sidebar-section-boxes'),
                      keepChildrenWhenRailCollapsed: true,
                      children: [
                        for (final dest in _boxesItems)
                          SidebarItem(
                            key: Key('nav-${dest.route.name}'),
                            icon: dest.icon,
                            label: dest.label,
                            sub: wide,
                            selected: highlight == dest.route,
                            collapsed: !wide,
                            count: dest.route == AppRoute.review
                                ? null
                                : SidebarCountText(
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
                    SidebarItem(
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
                              child: SidebarSyncStatus(),
                            ),
                          ),
                          SidebarCollapseToggle(
                            collapsed: collapsed,
                            onToggleCollapsed: onToggleCollapsed,
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: AppTokens.space2),
                      const SidebarSyncStatus(collapsedOnly: true),
                      const SizedBox(height: AppTokens.space2),
                      Align(
                        alignment: Alignment.center,
                        child: SidebarCollapseToggle(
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
        return SidebarSection(
          railCollapsed: widget.railCollapsed,
          caption: '标签 · 两级分组',
          titleKey: const Key('sidebar-section-tags'),
          scrollKey: const Key('sidebar-scroll-tags'),
          children: [
            for (final root in roots) ...[
              SidebarTagItem(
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
                    SidebarTagItem(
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
