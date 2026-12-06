import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shell/app_router.dart';
import '../shell/saved_views.dart';
import '../shell/shell_scope.dart';
import '../shared/controls.dart';
import '../shared/dialogs.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../shared/tag_picker.dart';
import '../tokens.dart';
import 'action_row.dart';
import 'schedule_view.dart';

enum _View { list, schedule }

enum _Scope { actions, waiting }

/// 行动页（01-行动 13 个状态页 / actions.md）。
/// 顶栏：标题 + 页内搜索（含归档、不含垃圾箱）+ 列表/日程分段 + 新建行动；
/// 状态 tab：行动 / 等待中；筛选行：全部 / 标签下拉 / 保存为清单视图 / 多选 / 收起。
/// 列表按 今天 / 明天 / 以后 / 等待中 分组；今天清空时显示完成横幅；
/// 全部清空显示空态；首帧骨架；流报错显示重试态；写失败右下角 toast。
/// 标签筛选的唯一事实源是路由参数（[TagFilterArg] / [SavedViewArg]），
/// 侧栏标签项、清单视图与页内下拉三处入口都经 [AppRouter.enter] 落到同一个 arg。
/// 多选模式由筛选行「多选」或 Ctrl+A 进入，Esc 退出（经 [PageHotkeys] 接管壳层按键）。
class ActionsPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  /// 侧栏标签 / 清单视图带入的筛选；null = 不筛。
  final RouteArg? arg;
  final SavedViewsStore? savedViews;

  /// 加载失败态「打开日志目录」；null 隐藏按钮。
  final VoidCallback? onOpenLogs;

  /// 主列表流注入点：测试注入报错流触发加载失败态（01-行动-加载失败），
  /// 生产为 null 走 db.watchActions() / watchWaiting() / watchActionsTagged()。
  final Stream<List<TaskItem>> Function()? watchActionsOverride;

  const ActionsPage({
    super.key,
    required this.db,
    required this.onOpenDetail,
    this.arg,
    this.savedViews,
    this.onOpenLogs,
    this.watchActionsOverride,
  });

  @override
  State<ActionsPage> createState() => _ActionsPageState();
}

class _ActionsPageState extends State<ActionsPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  late final TagService _tagSvc = TagService(widget.db);

  _View _view = _View.list;
  _Scope _scope = _Scope.actions;
  bool _chromeCollapsed = false;
  String _query = '';

  // 标签筛选（由路由 arg 驱动）：_tagFilterID 非空即处于筛选，_tagIDs 是组展开后的查询集。
  String? _tagFilterID;
  String _tagFilterLabel = '';
  Set<String> _tagIDs = const {};

  /// 标签解析中（组展开是异步的）：期间列表与搜索都走骨架，不闪一帧未筛选数据。
  bool _filterResolving = false;

  /// 页内搜索 future 按（查询词, 筛选集）缓存，不随无关重建重新查库。
  String? _searchKey;
  Future<List<TaskItem>>? _searchFuture;
  int _argEpoch = 0;

  bool _multiSelect = false;
  final Set<String> _selected = {};

  ({String title, String description})? _toast;
  VoidCallback? _pendingRetry;

  // 列表数据：_items 为 null = 首帧加载中；_loadError 非空 = 加载失败。
  List<TaskItem>? _items;
  Object? _loadError;
  StreamSubscription<List<TaskItem>>? _itemsSub;
  final List<StreamSubscription<dynamic>> _subs = [];
  Map<String, List<Tag>> _tagsByItem = {};
  Map<String, String> _projectTitles = {};
  List<TaskItem> _waiting = [];
  List<TaskItem> _settledToday = [];
  int _actionsCount = 0;

  PageHotkeys? _hotkeys;
  final _tagMenu = ShadPopoverController();

  @override
  void initState() {
    super.initState();
    _applyArg(widget.arg);
    _listen(widget.db.watchTagsByItem(), (m) => _tagsByItem = m);
    _listen(
      widget.db.watchProjects(),
      (list) => _projectTitles = {for (final p in list) p.id: p.title},
    );
    _listen(widget.db.watchWaiting(), (list) => _waiting = list);
    _listen(widget.db.watchActions(), (list) => _actionsCount = list.length);
    final today = appNow();
    _listen(
      widget.db.watchActionsSettledToday(
        settledSince: _dayStart(today),
        dueBefore: _dayStart(today.add(const Duration(days: 1))),
      ),
      (list) => _settledToday = list,
    );
  }

  @override
  void didUpdateWidget(covariant ActionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.arg, oldWidget.arg)) _applyArg(widget.arg);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hotkeys = ShellScope.maybeOf(context)?.hotkeys;
    if (identical(hotkeys, _hotkeys)) return;
    _hotkeys?.onEscape = null;
    _hotkeys?.onSelectAll = null;
    _hotkeys = hotkeys;
    hotkeys?.onEscape = _handleEscape;
    hotkeys?.onSelectAll = _handleSelectAll;
  }

  @override
  void dispose() {
    final hotkeys = _hotkeys;
    if (hotkeys != null) {
      // 后页面的 didChangeDependencies 先于本页 dispose 执行，只清自己登记的。
      if (hotkeys.onEscape == _handleEscape) hotkeys.onEscape = null;
      if (hotkeys.onSelectAll == _handleSelectAll) hotkeys.onSelectAll = null;
    }
    _itemsSub?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _tagMenu.dispose();
    super.dispose();
  }

  static int _dayStart(DateTime d) =>
      DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

  void _listen<T>(Stream<T> stream, void Function(T value) assign) {
    _subs.add(
      stream.listen(
        (value) {
          if (!mounted) return;
          setState(() => assign(value));
        },
        onError: (Object e) {
          if (!mounted) return;
          setState(() => _loadError = e);
        },
      ),
    );
  }

  /// 按路由参数落筛选：TagFilterArg 直接取标签；SavedViewArg 取视图存的标签条件；
  /// null 清筛选。解析期间清空列表（骨架），避免先闪一帧未筛选数据。
  Future<void> _applyArg(RouteArg? arg) async {
    final epoch = ++_argEpoch;
    String? id;
    if (arg is TagFilterArg) id = arg.tagID;
    if (arg is SavedViewArg) {
      for (final view in widget.savedViews?.views ?? const <SavedView>[]) {
        if (view.id == arg.viewID) id = view.tagID;
      }
    }
    if (id == null) {
      _tagFilterID = null;
      _tagFilterLabel = '';
      _tagIDs = const {};
      _filterResolving = false;
      _resubscribe();
      return;
    }
    _tagFilterID = id;
    _filterResolving = true;
    _items = null;
    final tag = await widget.db.tagById(id);
    final ids = await _tagSvc.filterTagIDs(id);
    if (!mounted || epoch != _argEpoch) return;
    setState(() {
      _tagFilterLabel = tag == null ? '' : '#${tag.name}';
      _tagIDs = ids;
      _filterResolving = false;
    });
    _resubscribe();
  }

  /// 主列表按 scope × 标签筛选选流；reset = 重新走骨架（首载 / 重试）。
  void _resubscribe({bool reset = false}) {
    _itemsSub?.cancel();
    if (reset) {
      _items = null;
      _loadError = null;
    }
    try {
      final override = widget.watchActionsOverride;
      final stream = override != null
          ? override()
          : _scope == _Scope.waiting
          ? widget.db.watchWaiting()
          : _tagFilterID == null
          ? widget.db.watchActions()
          : widget.db.watchActionsTagged(_tagIDs);
      _itemsSub = stream.listen(
        (items) {
          if (!mounted) return;
          setState(() {
            _items = items;
            _loadError = null;
          });
        },
        onError: (Object e) {
          if (!mounted) return;
          setState(() {
            _loadError = e;
            _items = null;
          });
        },
      );
    } catch (e) {
      _loadError = e;
      _items = null;
    }
  }

  void _switchScope(_Scope scope) {
    if (scope == _scope) return;
    setState(() {
      _scope = scope;
      _selected.clear();
      _resubscribe();
    });
  }

  // ---- 筛选 ----

  /// 页内下拉选标签：经壳层路由落 arg，侧栏高亮随之同步；无壳层（golden）直接应用。
  void _pickTag(String? id) {
    _tagMenu.hide();
    final arg = id == null ? null : TagFilterArg(id);
    final router = ShellScope.maybeOf(context)?.router;
    if (router != null) {
      router.enter(AppRoute.actions, arg: arg);
    } else {
      _applyArg(arg);
    }
  }

  Future<void> _saveView() async {
    final store = widget.savedViews;
    if (store == null) return;
    final router = ShellScope.maybeOf(context)?.router;
    final name = await promptText(
      context,
      title: '保存为清单视图',
      confirmLabel: '保存',
      keyName: 'saveView',
    );
    if (name == null || !mounted) return;
    final view = await store.add(name, tagID: _tagFilterID);
    router?.enter(AppRoute.actions, arg: SavedViewArg(view.id));
  }

  // ---- 多选 ----

  /// 进入多选即全选当前列表（UX-ACT-9）；点行切换选中，Esc 退出。
  void _enterMultiSelect() {
    setState(() {
      _multiSelect = true;
      _selected
        ..clear()
        ..addAll(_items?.map((i) => i.id) ?? const <String>[]);
    });
    ShellScope.maybeOf(context)?.closeDetail();
  }

  void _exitMultiSelect() {
    setState(() {
      _multiSelect = false;
      _selected.clear();
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  bool _handleEscape() {
    if (!_multiSelect) return false;
    _exitMultiSelect();
    return true;
  }

  /// Ctrl+A：未在多选时先进入（按钮与 Ctrl+A 进入语义相同，进入即全选，UX-ACT-9），
  /// 然后确保全选当前列表。
  void _handleSelectAll() {
    if (!_multiSelect) {
      _enterMultiSelect();
      if (!mounted) return;
    }
    setState(() {
      _selected.addAll(_items?.map((i) => i.id) ?? const <String>[]);
    });
  }

  /// 批量操作：逐条执行，失败弹 toast（可重试同一批）；结束后退出多选。
  Future<void> _batch(Future<void> Function(String id) op) async {
    final ids = List<String>.of(_selected);
    try {
      for (final id in ids) {
        await op(id);
      }
    } catch (_) {
      _showSaveError(() => _batch(op));
    }
    if (mounted) _exitMultiSelect();
  }

  static const _detachOption = 'detach';
  static const _clearOption = 'clear';

  Future<void> _batchMove() async {
    final projects = _projectTitles.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final picked = await pickOption<String>(
      context,
      title: '移动到项目',
      keyName: 'batchMove',
      options: [
        (_detachOption, '脱离项目（独立行动）'),
        for (final e in projects) (e.key, e.value),
      ],
    );
    if (picked == null || !mounted) return;
    await _batch(
      (id) => _ts.moveToProject(id, picked == _detachOption ? null : picked),
    );
  }

  Future<void> _batchSchedule() async {
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day, 9);
    final picked = await pickOption<String>(
      context,
      title: '批量改日程',
      keyName: 'batchSchedule',
      options: [
        ('today', '今天 09:00'),
        ('tomorrow', '明天 09:00'),
        (_clearOption, '清除日程'),
      ],
    );
    if (picked == null || !mounted) return;
    final int? at = switch (picked) {
      'today' => today.millisecondsSinceEpoch,
      'tomorrow' => today.add(const Duration(days: 1)).millisecondsSinceEpoch,
      _ => null,
    };
    await _batch(
      (id) => widget.db.updateItemFields(id, scheduledAt: Value(at)),
    );
  }

  Future<void> _batchTags() async {
    final picked = await showTagPicker(context, db: widget.db);
    if (picked == null || !mounted) return;
    await _batch((id) => _tagSvc.attachTags(id, picked.toList()));
  }

  /// 「删除所选」先出确认对话框（UI-SHELL-15 / UX-ACT-10）：确认后逐条进回收站，
  /// 结束退出多选；取消不写库，多选保持。
  Future<void> _batchDelete() async {
    final ok = await confirmTrash(
      context,
      title: '删除所选',
      description: '所选 ${_selected.length} 条会进入回收站，可从沉淀的回收站恢复',
      confirmLabel: '删除所选',
      keyName: 'batchDeleteConfirm',
    );
    if (!ok || !mounted) return;
    await _batch(_ts.trash);
  }

  // ---- 写操作 ----

  /// 完成后按归档方式处理：自动归档（默认）completed 直达 archived；
  /// 循环旧实例完成即 archived 不受设置影响（actions.md 唯一例外）。
  Future<void> _completeWithArchivePolicy(String id) async {
    final done = await _ts.complete(id);
    final mode = await widget.db.metaGet('archiveMode');
    if (done.status == Status.completed && mode != 'manual') {
      await _ts.archive(id);
    }
  }

  Future<void> _complete(String id) async {
    try {
      await _completeWithArchivePolicy(id);
    } catch (_) {
      _showSaveError(() => _complete(id));
    }
  }

  /// 写失败 toast（01-行动-保存失败）：「重试」重跑同一笔写操作。
  void _showSaveError(VoidCallback retry) {
    if (!mounted) return;
    setState(() {
      _pendingRetry = retry;
      _toast = (title: '保存失败', description: '更改暂存在内存中，请重试');
    });
  }

  void _retrySave() {
    final retry = _pendingRetry;
    setState(() => _toast = null);
    retry?.call();
  }

  Future<void> _newAction() async {
    final title = await promptText(
      context,
      title: '新建行动',
      confirmLabel: '新建',
      keyName: 'newAction',
    );
    if (title == null || !mounted) return;
    await _createAction(title);
  }

  Future<void> _createAction(String title) async {
    try {
      await widget.db.createItem(kind: Kind.action, title: title);
    } catch (_) {
      _showSaveError(() => _createAction(title));
    }
  }

  // ---- 视图 ----

  @override
  Widget build(BuildContext context) {
    final layout = ShellScope.maybeOf(context)?.layout ?? ShellLayout.wide;
    final showChrome = layout == ShellLayout.wide && !_multiSelect;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.pagePaddingHorizontal,
        AppTokens.pagePaddingTop,
        AppTokens.pagePaddingHorizontal,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(layout),
          const SizedBox(height: 36),
          if (_multiSelect) _selectionBar(layout) else _tabsRow(layout),
          if (showChrome && !_chromeCollapsed) ...[
            const SizedBox(height: AppTokens.space4),
            _filterRow(),
          ],
          const SizedBox(height: 20),
          Expanded(
            // 多选时列表让出右侧 118 给批量面板（01-行动-多选模式）。
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      _body(),
                      if (_toast != null)
                        Positioned(
                          right: 0,
                          bottom: AppTokens.space6,
                          child: AppToast(
                            key: const Key('toast-save'),
                            title: _toast!.title,
                            description: _toast!.description,
                            keyName: 'save',
                            onRetry: _retrySave,
                            onClose: () => setState(() => _toast = null),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_multiSelect) ...[
                  const SizedBox(width: AppTokens.space6),
                  _batchPanel(),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(ShellLayout layout) {
    return PageHeader(
      title: '行动',
      trailing: [
        if (layout == ShellLayout.wide) ...[
          SearchBox(
            keyName: 'actions',
            placeholder: '搜索行动…',
            kbdLabel: 'Ctrl F',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(width: AppTokens.space3),
        ],
        if (layout != ShellLayout.minimal) ...[
          // 分段值用字符串，key 落在 view-list / view-schedule。
          SegmentedControl<String>(
            keyPrefix: 'view',
            segments: const [('list', '列表'), ('schedule', '日程')],
            value: _view == _View.list ? 'list' : 'schedule',
            onChanged: (v) => setState(
              () => _view = v == 'list' ? _View.list : _View.schedule,
            ),
          ),
          const SizedBox(width: AppTokens.space3),
        ],
        ShadButton(
          key: const Key('newAction'),
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: _newAction,
          child: Text(layout == ShellLayout.wide ? '新建行动' : '新建'),
        ),
      ],
    );
  }

  Widget _tabsRow(ShellLayout layout) {
    return SizedBox(
      height: AppTokens.filterRowHeight,
      child: Row(
        children: [
          StatusTab(
            label: '行动',
            count: '$_actionsCount',
            selected: _scope == _Scope.actions,
            keyName: 'actions',
            onTap: () => _switchScope(_Scope.actions),
          ),
          const SizedBox(width: AppTokens.space2),
          StatusTab(
            label: '等待中',
            count: '${_waiting.length}',
            icon: LucideIcons.hourglass,
            selected: _scope == _Scope.waiting,
            keyName: 'waiting',
            onTap: () => _switchScope(_Scope.waiting),
          ),
          if (layout == ShellLayout.wide && _chromeCollapsed) ...[
            const Spacer(),
            _collapseButton(),
          ],
        ],
      ),
    );
  }

  /// 筛选行右端 28x28 收起键（01-行动 1420,224）：收起 / 展开筛选行。
  Widget _collapseButton() {
    return IconSquareButton(
      keyName: _chromeCollapsed ? 'expand' : 'collapse',
      icon: _chromeCollapsed ? LucideIcons.chevronUp : LucideIcons.chevronDown,
      onTap: () => setState(() => _chromeCollapsed = !_chromeCollapsed),
    );
  }

  Widget _filterRow() {
    final filtered = _tagFilterID != null;
    return Row(
      children: [
        StatusTab(
          label: '全部',
          selected: !filtered,
          keyName: 'tagFilter-all',
          onTap: () => _pickTag(null),
        ),
        const SizedBox(width: AppTokens.space2),
        ShadPopover(
          controller: _tagMenu,
          popover: (_) => _tagMenuPanel(),
          child: StatusTab(
            label: filtered ? '标签 ×1' : '标签',
            selected: filtered,
            dropdown: true,
            icon: LucideIcons.tag,
            keyName: 'tagFilter',
            onTap: _tagMenu.toggle,
          ),
        ),
        const SizedBox(width: AppTokens.space2),
        OutlineAction(
          label: '保存为清单视图',
          icon: LucideIcons.list,
          keyName: 'saveView',
          onTap: _saveView,
        ),
        const SizedBox(width: AppTokens.space2),
        OutlineAction(
          label: '多选',
          icon: LucideIcons.columns2,
          keyName: 'multi',
          onTap: _enterMultiSelect,
        ),
        const Spacer(),
        _collapseButton(),
      ],
    );
  }

  /// 标签下拉（两级分组随 watchTags 展开；无设计稿，沿用 popover 默认样式）。
  Widget _tagMenuPanel() {
    final theme = ShadTheme.of(context);
    return SizedBox(
      key: const Key('tagFilterMenu'),
      width: 240,
      child: StreamBuilder<List<Tag>>(
        stream: widget.db.watchTags(),
        builder: (context, snapshot) {
          final tags = snapshot.data ?? const <Tag>[];
          if (tags.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space2,
              ),
              child: Text('暂无标签', style: theme.textTheme.muted),
            );
          }
          final children = tags.where((t) => t.parentID != null).toList();
          final rows = <Widget>[];
          for (final root in tags.where((t) => t.parentID == null)) {
            rows.add(_tagOption(root, label: '#${root.name}', bold: true));
            if (root.isGroup) {
              for (final child in children) {
                if (child.parentID == root.id) {
                  rows.add(_tagOption(child, label: child.name, indent: true));
                }
              }
            }
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        },
      ),
    );
  }

  Widget _tagOption(
    Tag tag, {
    required String label,
    bool bold = false,
    bool indent = false,
  }) {
    final theme = ShadTheme.of(context);
    return ShadButton.ghost(
      key: Key('tagFilter-${tag.id}'),
      height: 28,
      expands: true,
      mainAxisAlignment: MainAxisAlignment.start,
      padding: EdgeInsets.only(left: indent ? 28 : AppTokens.space3),
      onPressed: () => _pickTag(tag.id),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.small.copyWith(
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }

  /// 多选条（01-行动-多选模式 332,244：accent 软底，「已选择 N 项」accent 600 +
  /// 「Ctrl+A 全选 · Esc 退出多选」textSub）。
  Widget _selectionBar(ShellLayout layout) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      key: const Key('selection-bar'),
      height: 34,
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: colors.accent,
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusControl),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    '已选择 ${_selected.length} 项',
                    key: const Key('selection-count'),
                    style: theme.textTheme.small.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space6),
                  Text(
                    'Ctrl+A 全选 · Esc 退出多选',
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (layout == ShellLayout.wide) ...[
            const SizedBox(width: AppTokens.space4),
            _collapseButton(),
          ],
        ],
      ),
    );
  }

  /// 批量面板（01-行动-多选模式 1342,345 起：118 宽卡片，94x30 条目）。
  Widget _batchPanel() {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    Widget item(
      String label,
      String keyName,
      VoidCallback onTap, {
      bool accent = false,
      bool danger = false,
    }) {
      final fg = danger
          ? colors.destructiveForeground
          : accent
          ? colors.primary
          : colors.foreground;
      return ShadButton.ghost(
        key: Key('batch-$keyName'),
        height: 30,
        expands: true,
        padding: EdgeInsets.zero,
        backgroundColor: danger ? colors.destructive : colors.background,
        hoverBackgroundColor: danger
            ? colors.destructive.withValues(alpha: 0.9)
            : colors.custom['surfaceHigh'],
        foregroundColor: fg,
        hoverForegroundColor: fg,
        decoration: ShadDecoration(
          border: danger
              ? null
              : ShadBorder.all(
                  color: colors.custom['borderStrong']!,
                  width: 1,
                  radius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusControl),
                  ),
                ),
        ),
        onPressed: _selected.isEmpty ? null : onTap,
        child: Text(label, style: theme.textTheme.custom['caption']),
      );
    }

    return Container(
      key: const Key('batch-panel'),
      width: AppTokens.batchPanelWidth,
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusContainer),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          item(
            '标记完成',
            'complete',
            () => _batch(_completeWithArchivePolicy),
            accent: true,
          ),
          const SizedBox(height: AppTokens.space2),
          item('移动到项目', 'move', _batchMove),
          const SizedBox(height: AppTokens.space2),
          item('批量改日程', 'schedule', _batchSchedule),
          const SizedBox(height: AppTokens.space2),
          item('批量加标签', 'tags', _batchTags),
          const SizedBox(height: AppTokens.space2),
          item('删除所选', 'delete', _batchDelete, danger: true),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return ErrorState(
        key: const Key('state-error'),
        title: '数据加载失败',
        description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
        onRetry: () => setState(() => _resubscribe(reset: true)),
        onOpenLogs: widget.onOpenLogs,
      );
    }
    if (_filterResolving) return const SkeletonList();
    // 搜索走独立查询，不等主列表流。
    if (_query.trim().isNotEmpty) return _searchResults();
    final items = _items;
    if (items == null) return const SkeletonList();
    if (_view == _View.schedule) {
      return ScheduleView(
        actions: _scope == _Scope.actions ? items : const [],
        waiting: _scope == _Scope.actions ? _waitingFiltered : items,
        tagsByItem: _tagsByItem,
        projectTitles: _projectTitles,
        onOpenDetail: widget.onOpenDetail,
        onComplete: _complete,
      );
    }
    if (_scope == _Scope.waiting) return _listView(items, const []);
    return _listView(items, _waitingFiltered);
  }

  /// 等待中组随标签筛选一起收窄（只看直接挂载）。
  List<TaskItem> get _waitingFiltered {
    if (_tagFilterID == null) return _waiting;
    return _waiting
        .where(
          (w) => (_tagsByItem[w.id] ?? const <Tag>[]).any(
            (t) => _tagIDs.contains(t.id),
          ),
        )
        .toList();
  }

  Widget _searchResults() {
    final query = _query.trim();
    final tagIDs = _tagFilterID == null ? null : _tagIDs;
    final key = '$query|${tagIDs?.join(',') ?? ''}';
    if (key != _searchKey) {
      _searchKey = key;
      _searchFuture = widget.db.searchItems(
        query,
        kind: Kind.action,
        tagIDs: tagIDs,
      );
    }
    return FutureBuilder<List<TaskItem>>(
      future: _searchFuture,
      builder: (context, snapshot) {
        final results = snapshot.data;
        if (results == null) return const SkeletonList();
        if (results.isEmpty) {
          return EmptyState(
            key: const Key('state-search-empty'),
            icon: LucideIcons.search,
            title: '没有找到匹配的行动',
            description: '检查拼写或更换关键词；搜索范围含归档、不含垃圾箱',
          );
        }
        return ListView(
          key: const Key('searchResults'),
          children: [
            for (final item in results)
              ActionRow(
                item: item,
                tags: _tagsByItem[item.id] ?? const [],
                projectTitle: item.parentID == null
                    ? null
                    : _projectTitles[item.parentID!],
                showLeading: false,
                dimmed:
                    item.kind == Kind.waiting || item.status != Status.active,
                onTap: () => widget.onOpenDetail(item.id),
              ),
          ],
        );
      },
    );
  }

  Widget _listView(List<TaskItem> items, List<TaskItem> waiting) {
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final todayItems = <TaskItem>[];
    final tomorrowItems = <TaskItem>[];
    final laterItems = <TaskItem>[];
    for (final item in items) {
      final at = item.scheduledAt;
      if (at == null) {
        laterItems.add(item);
        continue;
      }
      final d = DateTime.fromMillisecondsSinceEpoch(at);
      final day = DateTime(d.year, d.month, d.day);
      if (!day.isAfter(today)) {
        todayItems.add(item);
      } else if (day == tomorrow) {
        tomorrowItems.add(item);
      } else {
        laterItems.add(item);
      }
    }

    final filtered = _tagFilterID != null;
    if (items.isEmpty && waiting.isEmpty) {
      if (_settledToday.isEmpty) {
        if (filtered) {
          return EmptyState(
            key: const Key('state-filter-empty'),
            icon: LucideIcons.tag,
            title: '「$_tagFilterLabel」下暂无行动',
            description: '清除筛选查看全部，或新建一条带此标签的行动',
          );
        }
        return EmptyState(
          key: const Key('state-empty'),
          icon: LucideIcons.circleCheck,
          title: '还没有任何行动',
          description: '从收件箱判断一条，或直接新建',
          action: ShadButton(
            key: const Key('emptyNewAction'),
            leading: const Icon(LucideIcons.plus, size: 14),
            onPressed: _newAction,
            child: const Text('新建行动'),
          ),
        );
      }
    }

    // 今日清空横幅（01-行动-今日清空 / 全部完成）：今天的行动全结清才出。
    String? banner;
    if (todayItems.isEmpty && _settledToday.isNotEmpty) {
      if (items.isEmpty && waiting.isEmpty) {
        banner = '全部完成，干得漂亮';
      } else if (tomorrowItems.isNotEmpty) {
        banner = '今天全部完成 · 明天还有 ${tomorrowItems.length} 条行动';
      } else {
        banner = '今天全部完成 · 以后还有 ${laterItems.length} 条行动';
      }
    }

    final children = <Widget>[];
    if (_scope == _Scope.actions) {
      if (todayItems.isNotEmpty || _settledToday.isNotEmpty) {
        children.add(
          _GroupHeader(
            key: const Key('group-today'),
            title: '今天 · ${_dateLabel(today, weekday: true)}',
          ),
        );
        for (final item in todayItems) {
          children.add(_row(item));
        }
        if (todayItems.isEmpty) {
          for (final item in _settledToday) {
            children.add(_row(item, completed: true));
          }
        }
        if (banner != null) children.add(_Banner(banner));
      }
      if (tomorrowItems.isNotEmpty) {
        children.add(
          _GroupHeader(
            key: const Key('group-tomorrow'),
            title: '明天 · ${_dateLabel(tomorrow)}',
          ),
        );
        children.addAll(tomorrowItems.map(_row));
      }
      if (laterItems.isNotEmpty) {
        children.add(const _GroupHeader(key: Key('group-later'), title: '以后'));
        for (final item in laterItems) {
          children.add(_row(item, dimmed: item.scheduledAt == null));
        }
      }
      if (waiting.isNotEmpty) {
        children.add(
          const _GroupHeader(key: Key('group-waiting'), title: '等待中'),
        );
        children.addAll(waiting.map((i) => _row(i, dimmed: true)));
      }
    } else {
      children.add(
        const _GroupHeader(key: Key('group-waiting-only'), title: '等待中'),
      );
      children.addAll(items.map((i) => _row(i, dimmed: true)));
    }

    return ListView(
      key: Key(_scope == _Scope.actions ? 'actionList' : 'waitingList'),
      children: children,
    );
  }

  Widget _row(TaskItem item, {bool dimmed = false, bool completed = false}) {
    final id = item.id;
    return ActionRow(
      item: item,
      tags: _tagsByItem[id] ?? const [],
      projectTitle: item.parentID == null
          ? null
          : _projectTitles[item.parentID!],
      dimmed: dimmed,
      completed: completed,
      selected: _multiSelect && _selected.contains(id),
      selectionMode: _multiSelect,
      checked: _selected.contains(id),
      onTap: _multiSelect
          ? () => _toggleSelect(id)
          : () => widget.onOpenDetail(id),
      onComplete: _multiSelect || completed || item.kind == Kind.waiting
          ? null
          : () => _complete(id),
      onChecked: (_) => _toggleSelect(id),
    );
  }

  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  static String _dateLabel(DateTime d, {bool weekday = false}) =>
      '${d.month}月${d.day}日${weekday ? ' 周${_weekdays[d.weekday - 1]}' : ''}';
}

/// 分组标题（01-行动 318,274 1072x26：「今天 · 11月21日 周六」14/600，高 26）。
class _GroupHeader extends StatelessWidget {
  final String title;
  const _GroupHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      height: 26,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: theme.textTheme.p.copyWith(
            color: theme.colorScheme.foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// 今日清空横幅（01-行动-今日清空 370,482 1032x36：通栏 successSoft 底，勾图标 + 12 字居中）。
class _Banner extends StatelessWidget {
  final String text;
  const _Banner(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fg = theme.colorScheme.custom['success']!;
    return Container(
      key: const Key('banner-today'),
      height: 36,
      decoration: BoxDecoration(
        color: theme.colorScheme.custom['successSoft'],
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.check, size: 14, color: fg),
          const SizedBox(width: AppTokens.space2),
          Text(
            text,
            style: theme.textTheme.custom['caption']!.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
