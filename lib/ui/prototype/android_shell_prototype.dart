// ============================================================================
// PROTOTYPE — 丢弃式原型，回答一个问题：安卓端全 App 壳层应该长什么样？
//
// 三个结构不同的移动壳变体，运行时用顶部浮动胶囊切换（proto-prev / proto-next）：
//   A 底栏五Tab   —— 契约直移植：底部五入口，详情整页推入。
//   B 聚焦驾驶舱  —— 无底栏：抽屉承载五入口契约，「现在做什么」聚焦卡优先，
//                    模块走整页，详情高抽屉（0.85）。
//   C 侧滑翻页    —— 底栏 + PageView 横滑 + 悬浮收集按钮，详情半屏抽屉（0.55）。
//
// 页面组件复用正式实现（ActionsPage / ProjectsPage / CollectPage / SomedayPage /
// SettingsPage / DetailPane），数据走真实 drift 库（模拟器上可随时卸载重置）。
// 启动：flutter run --dart-define=ANDROID_SHELL_PROTO=true
// 依据 prototype 技能：无测试、无错误处理、选型后整体丢弃，勿搬运进正式实现。
// ============================================================================

import 'dart:io' show Directory;

import 'package:flutter/material.dart'
    show ThemeMode, FloatingActionButton, Scaffold, Drawer, showModalBottomSheet;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../actions/actions_page.dart';
import '../boxes/boxes_page.dart';
import '../collect/collect_page.dart';
import '../detail/detail_pane.dart';
import '../projects/projects_page.dart';
import '../settings/settings_page.dart';

/// 五入口导航契约（同 Windows 壳层）：顺序固定 行动/项目/收集/沉淀/设置。
const _destinations = [
  (label: '行动', icon: LucideIcons.circleCheck),
  (label: '项目', icon: LucideIcons.folder),
  (label: '收集', icon: LucideIcons.inbox),
  (label: '沉淀', icon: LucideIcons.archive),
  (label: '设置', icon: LucideIcons.settings),
];

const _variantNames = ['A 底栏五Tab', 'B 聚焦驾驶舱', 'C 侧滑翻页'];

/// 五个模块页的统一构造（变体共享，页面本身是正式实现组件）。
Widget _modulePage(int i, AppDatabase db, ValueNotifier<ThemeMode> themeMode,
    Future<String?> Function()? pickDirectory, Future<int> Function(Directory dir)? runExport,
    void Function(String itemId) onOpenDetail) {
  return switch (i) {
    0 => ActionsPage(db: db, onOpenDetail: onOpenDetail),
    1 => ProjectsPage(db: db, onOpenDetail: onOpenDetail),
    2 => CollectPage(db: db, onOpenDetail: onOpenDetail),
    3 => SomedayPage(
        db: db,
        onExit: () {},
        onOpenDetail: onOpenDetail,
      ),
    _ => SettingsPage(
        db: db,
        themeMode: themeMode,
        pickDirectory: pickDirectory,
        runExport: runExport,
      ),
  };
}

class AndroidShellPrototype extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;
  final Future<String?> Function()? pickDirectory;
  final Future<int> Function(Directory dir)? runExport;

  const AndroidShellPrototype({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
  });

  @override
  State<AndroidShellPrototype> createState() => _AndroidShellPrototypeState();
}

class _AndroidShellPrototypeState extends State<AndroidShellPrototype> {
  // 截图自动化：ANDROID_SHELL_VARIANT 指定初始变体（运行中仍可胶囊切换）。
  int _variant = const int.fromEnvironment('ANDROID_SHELL_VARIANT', defaultValue: 0);
  final _selectedItemId = ValueNotifier<String?>(null);
  bool _detailOpen = false;

  @override
  void initState() {
    super.initState();
    _selectedItemId.addListener(_onDetailRequested);
  }

  @override
  void dispose() {
    _selectedItemId.dispose();
    super.dispose();
  }

  void _openDetail(String id) => _selectedItemId.value = id;

  /// 详情呈现按变体分派：A 整页推入 / B 高抽屉 / C 半屏抽屉。
  /// 已打开时不再叠层——DetailPane 自身监听同一 notifier，会原地切换条目。
  void _onDetailRequested() {
    final id = _selectedItemId.value;
    if (id == null || _detailOpen || !mounted) return;
    _detailOpen = true;
    switch (_variant) {
      case 0:
        Navigator.of(context)
            .push(
              _SlideRoute(
                builder: (ctx) => _DetailHost(
                  db: widget.db,
                  itemId: _selectedItemId,
                  onClosed: () => _detailOpen = false,
                ),
              ),
            )
            .whenComplete(() => _detailOpen = false);
      default:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (ctx) => SizedBox(
            height: MediaQuery.of(ctx).size.height * (_variant == 1 ? 0.85 : 0.55),
            child: _DetailHost(
              db: widget.db,
              itemId: _selectedItemId,
              onClosed: () => _detailOpen = false,
              showClose: true,
            ),
          ),
        ).whenComplete(() => _detailOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 键盘弹起时收起切换胶囊，避免遮挡输入。
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 100;
    final page = switch (_variant) {
      0 => VariantTabs(
          db: widget.db,
          themeMode: widget.themeMode,
          pickDirectory: widget.pickDirectory,
          runExport: widget.runExport,
          onOpenDetail: _openDetail,
        ),
      1 => VariantCockpit(
          db: widget.db,
          themeMode: widget.themeMode,
          pickDirectory: widget.pickDirectory,
          runExport: widget.runExport,
          onOpenDetail: _openDetail,
        ),
      _ => VariantSwipe(
          db: widget.db,
          themeMode: widget.themeMode,
          pickDirectory: widget.pickDirectory,
          runExport: widget.runExport,
          onOpenDetail: _openDetail,
        ),
    };
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: page,
          ),
        ),
        if (!keyboardOpen)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 0,
            right: 0,
            child: Center(
              child: _ProtoSwitcher(
                index: _variant,
                onCycle: (i) {
                  // 切变体前清掉选中态，避免新变体开局就弹详情。
                  _selectedItemId.value = null;
                  setState(() => _variant = i % _variantNames.length);
                },
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 浮动切换胶囊：高对比度、明显不属于被评审的设计。
// ---------------------------------------------------------------------------

class _ProtoSwitcher extends StatelessWidget {
  final int index;
  final void Function(int) onCycle;

  const _ProtoSwitcher({required this.index, required this.onCycle});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, spreadRadius: -4)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _arrow(theme, 'proto-prev', LucideIcons.chevronLeft,
              () => onCycle(index + _variantNames.length - 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '原型 ${_variantNames[index]}',
              style: theme.textTheme.small.copyWith(color: theme.colorScheme.primaryForeground),
            ),
          ),
          _arrow(theme, 'proto-next', LucideIcons.chevronRight, () => onCycle(index + 1)),
        ],
      ),
    );
  }

  Widget _arrow(ShadThemeData theme, String key, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      key: Key(key),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Icon(icon, size: 16, color: theme.colorScheme.primaryForeground),
    );
  }
}

// ---------------------------------------------------------------------------
// 变体 A：底栏五 Tab 直移植。
// ---------------------------------------------------------------------------

class VariantTabs extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;
  final Future<String?> Function()? pickDirectory;
  final Future<int> Function(Directory dir)? runExport;
  final void Function(String itemId) onOpenDetail;

  const VariantTabs({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    required this.onOpenDetail,
  });

  @override
  State<VariantTabs> createState() => _VariantTabsState();
}

class _VariantTabsState extends State<VariantTabs> {
  int _tab = 2; // 默认落在「收集」：GTD 第一站（同 Windows 壳层）。

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Column(
      children: [
        Expanded(
            child: _modulePage(_tab, widget.db, widget.themeMode,
                widget.pickDirectory, widget.runExport, widget.onOpenDetail)),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border(top: BorderSide(color: theme.colorScheme.border)),
          ),
          padding: EdgeInsets.only(bottom: bottomPad),
          child: Row(
            children: [
              for (final (i, dest) in _destinations.indexed)
                Expanded(
                  child: _BottomTabItem(
                    key: Key('tab-a-$i'),
                    icon: dest.icon,
                    label: dest.label,
                    selected: i == _tab,
                    badge: dest.label == '收集' ? _InboxBadge(db: widget.db) : null,
                    onTap: () => setState(() => _tab = i),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BottomTabItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? badge;

  const _BottomTabItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final color = selected ? theme.colorScheme.primary : theme.colorScheme.mutedForeground;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 60,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 22, color: color),
                if (badge != null) Positioned(right: -14, top: -6, child: badge!),
              ],
            ),
            const SizedBox(height: 3),
            Text(label, style: theme.textTheme.small.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _InboxBadge extends StatelessWidget {
  final AppDatabase db;

  const _InboxBadge({required this.db});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TaskItem>>(
      stream: db.watchInbox(),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        if (count == 0) return const SizedBox.shrink();
        return ShadBadge.secondary(child: Text('$count'));
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 变体 B：聚焦驾驶舱 —— 无底栏，抽屉承载五入口契约，「现在做什么」优先。
// ---------------------------------------------------------------------------

class VariantCockpit extends StatelessWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;
  final Future<String?> Function()? pickDirectory;
  final Future<int> Function(Directory dir)? runExport;
  final void Function(String itemId) onOpenDetail;

  const VariantCockpit({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      drawer: _CockpitDrawer(onNavigate: (i) => _openModule(context, i, fromDrawer: true)),
      body: Builder(
        builder: (ctx) => SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                child: Row(
                  children: [
                    ShadButton.ghost(
                      key: const Key('cockpit-drawer'),
                      leading: const Icon(LucideIcons.menu, size: 18),
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                    ),
                    Text('monotask', style: theme.textTheme.h4),
                    const Spacer(),
                    ShadButton.secondary(
                      leading: const Icon(LucideIcons.inbox, size: 16),
                      onPressed: () => _openModule(ctx, 2),
                      child: const Text('收集'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    _FocusCard(db: db, onOpenDetail: onOpenDetail),
                    const SizedBox(height: 12),
                    Text('模块', style: theme.textTheme.small),
                    const SizedBox(height: 8),
                    for (final i in [0, 1, 3, 4]) ...[
                      _ModuleCard(index: i, onTap: () => _openModule(ctx, i)),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openModule(BuildContext context, int i, {bool fromDrawer = false}) {
    if (fromDrawer) Navigator.of(context).pop(); // 先关抽屉再推模块页。
    Navigator.of(context).push(
      _SlideRoute(
        builder: (ctx) => _CockpitModulePage(
          index: i,
          db: db,
          themeMode: themeMode,
          pickDirectory: pickDirectory,
          runExport: runExport,
          onOpenDetail: onOpenDetail,
        ),
      ),
    );
  }
}

/// 驾驶舱聚焦卡：下一条可行动项（「现在做什么」）。
class _FocusCard extends StatelessWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const _FocusCard({required this.db, required this.onOpenDetail});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return StreamBuilder<List<TaskItem>>(
      stream: db.watchActions(),
      builder: (context, snapshot) {
        final next = snapshot.data?.firstOrNull;
        return ShadCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('现在做什么', style: theme.textTheme.muted),
              const SizedBox(height: 8),
              if (next == null)
                Text('没有待办行动，去收集里翻翻看', style: theme.textTheme.list)
              else
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onOpenDetail(next.id),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(next.title, style: theme.textTheme.h3),
                      const SizedBox(height: 4),
                      Text('点开详情', style: theme.textTheme.small),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ModuleCard extends StatelessWidget {
  final int index;
  final VoidCallback onTap;

  const _ModuleCard({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final dest = _destinations[index];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ShadCard(
        child: Row(
          children: [
            Icon(dest.icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Text(dest.label, style: theme.textTheme.list),
            const Spacer(),
            const Icon(LucideIcons.chevronRight, size: 16),
          ],
        ),
      ),
    );
  }
}

/// 抽屉：五入口契约的完整载体，顺序不变。
class _CockpitDrawer extends StatelessWidget {
  final void Function(int index) onNavigate;

  const _CockpitDrawer({required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Drawer(
      backgroundColor: theme.colorScheme.card,
      width: 240,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 16),
              child: Text('monotask', style: theme.textTheme.h4),
            ),
            for (final (i, dest) in _destinations.indexed)
              ShadButton.ghost(
                key: Key('drawer-item-$i'),
                width: double.infinity,
                mainAxisAlignment: MainAxisAlignment.start,
                leading: Icon(dest.icon, size: 18),
                onPressed: () => onNavigate(i),
                child: Text(dest.label),
              ),
          ],
        ),
      ),
    );
  }
}

/// 驾驶舱模块页：返回 + 模块内容（详情由壳层根组件呈现）。
class _CockpitModulePage extends StatelessWidget {
  final int index;
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;
  final Future<String?> Function()? pickDirectory;
  final Future<int> Function(Directory dir)? runExport;
  final void Function(String itemId) onOpenDetail;

  const _CockpitModulePage({
    required this.index,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final dest = _destinations[index];
    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  ShadButton.ghost(
                    leading: const Icon(LucideIcons.arrowLeft, size: 18),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Text(dest.label, style: theme.textTheme.h3),
                ],
              ),
            ),
            Expanded(
              child: _modulePage(
                index, db, themeMode, pickDirectory, runExport, onOpenDetail),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 变体 C：底栏 + 横滑翻页 + 悬浮收集按钮。
// ---------------------------------------------------------------------------

class VariantSwipe extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;
  final Future<String?> Function()? pickDirectory;
  final Future<int> Function(Directory dir)? runExport;
  final void Function(String itemId) onOpenDetail;

  const VariantSwipe({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    required this.onOpenDetail,
  });

  @override
  State<VariantSwipe> createState() => _VariantSwipeState();
}

class _VariantSwipeState extends State<VariantSwipe> {
  final _pager = PageController(initialPage: 2); // 默认「收集」。
  int _tab = 2;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _go(int i) {
    _pager.animateToPage(
      i,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            key: const Key('swipe-pager'),
            controller: _pager,
            itemCount: _destinations.length,
            onPageChanged: (i) => setState(() => _tab = i),
            itemBuilder: (context, i) => _modulePage(
              i, widget.db, widget.themeMode, widget.pickDirectory,
              widget.runExport, widget.onOpenDetail),
          ),
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                border: Border(top: BorderSide(color: theme.colorScheme.border)),
              ),
              padding: EdgeInsets.only(bottom: bottomPad),
              child: Row(
                children: [
                  for (final (i, dest) in _destinations.indexed)
                    Expanded(
                      child: _BottomTabItem(
                        key: Key('tab-c-$i'),
                        icon: dest.icon,
                        label: dest.label,
                        selected: i == _tab,
                        badge: dest.label == '收集' ? _InboxBadge(db: widget.db) : null,
                        onTap: () => _go(i),
                      ),
                    ),
                ],
              ),
            ),
            // 悬浮收集按钮：快速回到收集 Tab（GTD 第一站）。
            Positioned(
              bottom: bottomPad + 64,
              child: FloatingActionButton(
                key: const Key('swipe-fab'),
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.primaryForeground,
                onPressed: () => _go(2),
                child: const Icon(LucideIcons.plus),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 公共小件
// ---------------------------------------------------------------------------

/// 详情宿主：正式 DetailPane + 关闭回调（路由/抽屉共用）。
class _DetailHost extends StatelessWidget {
  final AppDatabase db;
  final ValueNotifier<String?> itemId;
  final VoidCallback onClosed;
  final bool showClose;

  const _DetailHost({
    required this.db,
    required this.itemId,
    required this.onClosed,
    this.showClose = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      children: [
        if (showClose)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: [
                Text('详情', style: theme.textTheme.small),
                const Spacer(),
                ShadButton.ghost(
                  key: const Key('closeDetail'),
                  leading: const Icon(LucideIcons.x, size: 16),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
        Expanded(child: DetailPane(db: db, itemId: itemId)),
      ],
    );
  }
}

/// 右滑入路由（原型用）。
class _SlideRoute extends PageRouteBuilder {
  _SlideRoute({required WidgetBuilder builder})
      : super(
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, anim, _, child) => SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
            child: child,
          ),
        );
}
