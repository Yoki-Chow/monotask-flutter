import 'dart:io' show Directory;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../db/app_database.dart';
import '../domain/review_reminder.dart';
import '../platform/quick_entry_hotkey.dart';
import 'actions/actions_page.dart';
import 'boxes/archive_page.dart';
import 'boxes/boxes_page.dart';
import 'boxes/review_page.dart';
import 'boxes/trash_page.dart';
import 'collect/capture_draft.dart';
import 'collect/collect_page.dart';
import 'collect/judge_page.dart';
import 'projects/projects_page.dart';
import 'search/search_page.dart';
import 'settings/settings_page.dart';
import 'shell/app_router.dart';
import 'shell/detail_panel.dart';
import 'shell/saved_views.dart';
import 'shell/shell_scope.dart';
import 'shell/sidebar.dart';
import 'shell/title_bar.dart';
import 'tokens.dart';

/// 侧栏工作台壳（DECISIONS.md 2026-11-09 决策，2026-12-02 按 design/pages/ 重构）：
/// 顶部 40px 标题栏（logo + 窗口三键）｜ 左侧栏 244 / 折叠 64 ｜ 内容区 ｜ 右侧按需详情面板 240。
/// 导航走 [AppRouter]：侧栏一级项 enter，流程页 push（判断 / 引导 /
/// 沉淀分区五项 / 归档 / 搜索 / 设置，UI-SHELL-10）。
/// 快捷键：Ctrl+B 折叠侧栏、Esc 收起详情或退一级（页面可经 [PageHotkeys] 接管）、
/// Ctrl+F 全局搜索、Ctrl+A 交给当前页面（行动页：全选 / 进入多选）、
/// Ctrl+Alt+Space 交给当前页面（收集页：展开收集面板并聚焦标题）。
/// App 内快捷键在窗口有焦点即生效（UI-SHELL-8，2026-12-07 落地）：壳层根的
/// FocusScope 让持有焦点的控件销毁后焦点留在壳层子树内，按键始终途经 CallbackShortcuts。
/// 断点（14-响应式）：≤1200 侧栏自动折叠且详情面板收起；≤900 头部精简。
class AppShell extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 导出目录选择注入点（透传给设置页；测试用，生产走 file_picker）。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点（透传给设置页；测试用）。
  final Future<int> Function(Directory dir)? runExport;

  /// 「打开日志目录」注入点（行动页加载失败态；生产打开应用数据目录，测试计数）。
  final VoidCallback? openDataDir;

  /// 设置写入注入点（06 p01 保存失败态；生产走 db.metaSet）。
  final Future<void> Function(String key, String value)? writeMeta;

  /// 全局快速入口服务（UX-COL-2 / AC-COL-7）；测试注入假件，缺省走单例。
  final QuickEntryHotkey? hotkey;

  const AppShell({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    this.openDataDir,
    this.writeMeta,
    this.hotkey,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// 默认落在「收集」：GTD 的第一站（与重构前一致）。
  final _router = AppRouter();
  final _hotkeys = PageHotkeys();
  late SavedViewsStore _savedViews;

  /// 收集面板草稿：收集页进判断页再回来会重建，草稿挂在壳层上。
  final _captureDraft = CaptureDraft();

  /// 用户手动折叠 / 展开的结果；null = 跟随断点自动值。断点切换时重置。
  bool? _userCollapsed;
  ShellLayout? _lastLayout;

  final _detailItemId = ValueNotifier<String?>(null);

  /// 全局快速入口服务：壳层直接持单例（测试注入走 [MonotaskApp] → [AppShell]）。
  QuickEntryHotkey get _hotkey => widget.hotkey ?? QuickEntryHotkey.instance;

  @override
  void initState() {
    super.initState();
    _savedViews = SavedViewsStore(widget.db);
    _savedViews.load();
    // 到期提醒通知的点击落点（UX-REV-8）：窗口到前台并进入回顾整页。
    onReviewNotificationActivated = _onReviewNotificationActivated;
    _hotkey.onTriggered = _onGlobalQuickEntry;
    // 路由切换收起详情面板（UI-SHELL-6）：详情只显示当前页面点开的条目。
    // 所有导航（侧栏一级项、清单视图与标签入口、判断 / 搜索 / 设置这类页内
    // 页面的进入与返回、全局快速入口）都汇到 [AppRouter] 的 enter / push / back，
    // 在这一个监听点清空，不在各入口重复写。通知都在点击 / 快捷键回调里发出，
    // 不在构建期，直接改 ValueNotifier 安全。
    _router.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    if (_detailItemId.value != null) _closeDetail();
  }

  Future<void> _onReviewNotificationActivated() async {
    await windowManager.show();
    await windowManager.focus();
    _router.push(AppRoute.review);
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.db != widget.db) {
      _savedViews.dispose();
      _savedViews = SavedViewsStore(widget.db)..load();
    }
  }

  @override
  void dispose() {
    if (onReviewNotificationActivated == _onReviewNotificationActivated) {
      onReviewNotificationActivated = null;
    }
    if (_hotkey.onTriggered == _onGlobalQuickEntry) {
      _hotkey.onTriggered = null;
    }
    _router.removeListener(_onRouteChanged);
    _detailItemId.dispose();
    _router.dispose();
    _hotkeys.dispose();
    _savedViews.dispose();
    super.dispose();
  }

  /// 全局快速入口（UX-COL-2 / AC-COL-7）：窗口到前台（未聚焦 / 最小化 /
  /// 被遮挡都成立），进收集，展开面板并聚焦标题。
  Future<void> _onGlobalQuickEntry() async {
    await bringWindowToFront();
    _router.enter(AppRoute.collect);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 收集页在本帧重建后才登记 onQuickCapture（didChangeDependencies）。
      _hotkeys.onQuickCapture?.call();
    });
  }

  /// 折叠开关（侧栏左下角按钮 / Ctrl+B）：翻转当前有效状态；断点自动值作起点。
  void _toggleCollapsed() {
    final auto = _lastLayout != ShellLayout.wide;
    setState(() => _userCollapsed = !(_userCollapsed ?? auto));
  }

  /// 「沉淀」分区页的返回（UI-SHELL-10 push / back）：回进入前的页面；
  /// 没有上一页时回收集（同设置的兜底）。
  void _backOrCollect() {
    if (_router.canBack) {
      _router.back();
    } else {
      _router.enter(AppRoute.collect);
    }
  }

  void _openDetail(String id) {
    _detailItemId.value = id;
  }

  void _closeDetail() {
    _detailItemId.value = null;
  }

  /// Esc：先收最上层覆盖（详情面板），再问当前页面（如多选模式），最后退一级。
  void _onEscape() {
    if (_detailItemId.value != null) {
      _closeDetail();
      return;
    }
    if (_hotkeys.onEscape?.call() ?? false) return;
    _router.back();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    // CallbackShortcuts 必须是获焦节点的祖先：按键事件沿焦点链向上冒泡。
    // 内层 Focus(autofocus) 在没有控件获焦时持有焦点，空焦点态也能响应快捷键。
    // 外层 FocusScope 是壳层子树的焦点边界（UI-SHELL-8）：持有焦点的控件销毁后，
    // 框架 unfocus(previouslyFocusedChild) 把焦点还给本 scope 的上一个焦点子
    //（通常是这个 Focus 节点），焦点不再落到 Navigator 的路由 FocusScope，
    // 按键继续途经壳层的 CallbackShortcuts。
    // 内层 FocusScope 包住全部壳层内容（#69）：控件自己调 FocusScope.of(context)
    // .unfocus() 时（shadcn_ui 的开关 / 复选框 / 单选 / 下拉都是这个写法），scope
    // disposition 把 primary focus 放到「该 scope 的 enclosingScope」上。没有这一层
    // 时解析到外层 FocusScope，焦点落到 home 路由的 ModalScope，按键不再途经
    // CallbackShortcuts，Esc 失效；有这一层时落回外层 FocusScope，仍在壳层子树内。
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            _toggleCollapsed,
        const SingleActivator(LogicalKeyboardKey.escape): _onEscape,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _router.push(AppRoute.search),
        const SingleActivator(LogicalKeyboardKey.keyA, control: true): () =>
            _hotkeys.onSelectAll?.call(),
        const SingleActivator(
          LogicalKeyboardKey.space,
          control: true,
          alt: true,
        ): () =>
            _hotkeys.onQuickCapture?.call(),
      },
      child: FocusScope(
        child: Focus(
          autofocus: true,
          child: FocusScope(
            child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = shellLayoutForWidth(constraints.maxWidth);
            if (layout != _lastLayout) {
              _lastLayout = layout;
              _userCollapsed = null;
              if (layout != ShellLayout.wide && _detailItemId.value != null) {
                // 构建期不能改通知器，推到本帧之后收起详情。
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _closeDetail(),
                );
              }
            }
            final collapsed = _userCollapsed ?? (layout != ShellLayout.wide);
            return ShellScope(
              router: _router,
              layout: layout,
              sidebarCollapsed: collapsed,
              toggleSidebar: _toggleCollapsed,
              detailItemId: _detailItemId,
              openDetail: layout == ShellLayout.wide ? _openDetail : (_) {},
              closeDetail: _closeDetail,
              hotkeys: _hotkeys,
              child: ColoredBox(
                color: colors.background,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ColoredBox(
                      color: colors.custom['surfaceLow']!,
                      child: const TitleBar(),
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Sidebar(
                            db: widget.db,
                            savedViews: _savedViews,
                            router: _router,
                            collapsed: collapsed,
                            onToggleCollapsed: _toggleCollapsed,
                          ),
                          ColoredBox(
                            color: colors.border,
                            child: const SizedBox(width: 1),
                          ),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ListenableBuilder(
                                    listenable: _router,
                                    builder: (context, _) => _content(),
                                  ),
                                ),
                                if (layout == ShellLayout.wide)
                                  DetailPanel(
                                    db: widget.db,
                                    itemId: _detailItemId,
                                    onClose: _closeDetail,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          ),
        ),
      ),
      ),
    );
  }

  Widget _content() {
    final route = _router.current;
    return switch (route) {
      AppRoute.actions => _route(
        route,
        ActionsPage(
          db: widget.db,
          arg: _router.arg,
          savedViews: _savedViews,
          onOpenDetail: _openDetail,
          onOpenLogs: widget.openDataDir,
        ),
      ),
      AppRoute.projects => _route(
        route,
        ProjectsPage(
          db: widget.db,
          onOpenDetail: _openDetail,
          onOpenLogs: widget.openDataDir,
        ),
      ),
      AppRoute.collect => _route(
        route,
        CollectPage(
          db: widget.db,
          onOpenDetail: _openDetail,
          draft: _captureDraft,
          onStartJudge: () => _router.push(AppRoute.judge),
          onOpenLogs: widget.openDataDir,
        ),
      ),
      AppRoute.judge => _route(
        route,
        JudgePage(
          db: widget.db,
          onExit: _router.back,
          onOpenLogs: widget.openDataDir,
        ),
      ),
      AppRoute.someday => _route(
        route,
        SomedayPage(
          db: widget.db,
          onExit: _backOrCollect,
          onOpenDetail: _openDetail,
        ),
      ),
      AppRoute.reference => _route(
        route,
        ReferencePage(
          db: widget.db,
          onExit: _backOrCollect,
          onOpenDetail: _openDetail,
        ),
      ),
      AppRoute.trash => _route(
        route,
        TrashPage(db: widget.db, onExit: _router.back),
      ),
      AppRoute.review => _route(
        route,
        ReviewPage(db: widget.db, onExit: _router.back),
      ),
      AppRoute.archive => _route(
        route,
        ArchivePage(
          db: widget.db,
          onExit: _router.back,
          onOpenDetail: _openDetail,
        ),
      ),
      AppRoute.search => _route(
        route,
        SearchPage(db: widget.db, onOpenDetail: _openDetail),
      ),
      AppRoute.settings => _route(
        route,
        SettingsPage(
          db: widget.db,
          themeMode: widget.themeMode,
          pickDirectory: widget.pickDirectory,
          runExport: widget.runExport,
          writeMeta: widget.writeMeta,
          hotkey: _hotkey,
          onBack: () {
            // UX-SET-1：返回回到进入设置前的页面；没有上一页时回收集。
            if (_router.canBack) {
              _router.back();
            } else {
              _router.enter(AppRoute.collect);
            }
          },
        ),
      ),
      // 流程页全部转正；judgeGuide 随引导模式并入 judge。
      _ => _route(route, _RouteStub(route: route)),
    };
  }

  static Widget _route(AppRoute route, Widget child) =>
      KeyedSubtree(key: Key(routeKey(route)), child: child);
}

/// 尚未实现的流程页占位：只保证路由可达与页面标识，不承载功能。
class _RouteStub extends StatelessWidget {
  final AppRoute route;
  const _RouteStub({required this.route});

  static const _titles = {
    AppRoute.judgeGuide: '判断引导',
  };

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.pagePaddingHorizontal,
        AppTokens.pagePaddingTop,
        AppTokens.pagePaddingHorizontal,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_titles[route] ?? route.name, style: theme.textTheme.h1),
          const SizedBox(height: AppTokens.space2),
          Text('此页面在后续 MR 实现', style: theme.textTheme.muted),
        ],
      ),
    );
  }
}
