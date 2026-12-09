import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../db/app_database.dart';
import '../../platform/app_log.dart';
import '../shared/controls.dart';
import '../shared/page_header.dart';
import '../shared/search_field.dart' show matchesQuery;
import '../shared/states.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';
import 'capture_draft.dart';
import 'inbox_row.dart';
import 'judge_page.dart';

/// 本页已处理的失败（issue #98）：只接可预期的两类——SqliteException（库锁、IO、约束）
/// 与 StateError（库已关闭）。其余类型不接，上抛给全局钩子（#124）记 SEVERE。
/// 用户看到加载失败态或重试 toast 的记 WARNING。
final _log = Logger('ui.collect');

/// 收集页（02-收集 5 个状态页 / collect.md）。
/// 顶栏：标题 + 页内搜索（13-交互状态「浏览管理页统一 260px 页内检索框」）+「快速入口」
/// （展开面板并聚焦标题，同 Ctrl+Alt+Space）+「开始判断 N」（收件箱为空禁用）。
/// 收集面板：surfaceLow 卡，标题必填 / 描述 / 收起 / 收进收件箱；连续收集开关在设置页。
/// 启动一律收起、展开只在本次会话内有效（UX-COL-4 / UI-COL-2），草稿跨收起保留
///（[CaptureDraft] 由壳层持有，进判断再回来也在）。
/// 收件箱：「收件箱」标题 + 行列表；收件箱空 / 搜索无结果 / 加载失败各有状态页；首帧骨架。
/// 判断走路由 judge（[onStartJudge]）；无壳层时（安卓原型）内嵌判断页。
class CollectPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;
  final CaptureDraft? draft;
  final VoidCallback? onStartJudge;

  /// 加载失败态「打开日志目录」；null 隐藏按钮。
  final VoidCallback? onOpenLogs;

  const CollectPage({
    super.key,
    required this.db,
    required this.onOpenDetail,
    this.draft,
    this.onStartJudge,
    this.onOpenLogs,
  });

  @override
  State<CollectPage> createState() => _CollectPageState();
}

class _CollectPageState extends State<CollectPage> {
  // 控制器挂在 State 上：收起面板只移除面板 widget，草稿仍在（collect.md）。
  late final TextEditingController _title = TextEditingController(
    text: widget.draft?.title ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.draft?.note ?? '',
  );
  final _titleFocus = FocusNode();
  bool _continuous = false;

  // 每次启动一律收起（UX-COL-4 / UI-COL-2）；收起状态不持久化，
  // 展开只在本次会话内有效。页面重挂载（进判断再回来）同视为一次启动。
  bool _collapsed = true;
  bool _judging = false;
  String _query = '';

  // null = 首帧加载中；_loadError 非空 = 加载失败。
  List<TaskItem>? _items;
  Object? _loadError;
  StreamSubscription<List<TaskItem>>? _sub;

  ({String title, String description})? _toast;
  VoidCallback? _pendingRetry;

  PageHotkeys? _hotkeys;

  @override
  void initState() {
    super.initState();
    _title.addListener(_syncDraft);
    _note.addListener(_syncDraft);
    _loadMeta();
    _resubscribe();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hotkeys = ShellScope.maybeOf(context)?.hotkeys;
    if (identical(hotkeys, _hotkeys)) return;
    _hotkeys?.onQuickCapture = null;
    _hotkeys = hotkeys;
    hotkeys?.onQuickCapture = _quickCapture;
  }

  @override
  void dispose() {
    final hotkeys = _hotkeys;
    if (hotkeys != null && hotkeys.onQuickCapture == _quickCapture) {
      hotkeys.onQuickCapture = null;
    }
    _title
      ..removeListener(_syncDraft)
      ..dispose();
    _note
      ..removeListener(_syncDraft)
      ..dispose();
    _titleFocus.dispose();
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    final continuous = await widget.db.metaGet('continuousCapture');
    if (!mounted) return;
    setState(() {
      _continuous = continuous == '1';
    });
  }

  /// 收件箱流；reset = 重新走骨架（首载 / 重试）。
  void _resubscribe({bool reset = false}) {
    _sub?.cancel();
    if (reset) {
      _items = null;
      _loadError = null;
    }
    try {
      _sub = widget.db.watchInbox().listen(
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
    } on SqliteException catch (e, s) {
      _loadError = e;
      _items = null;
      _log.warning('收件箱列表建流失败，显示加载失败态', e, s);
    } on StateError catch (e, s) {
      _loadError = e;
      _items = null;
      _log.warning('收件箱列表建流失败，显示加载失败态', e, s);
    }
  }

  void _syncDraft() {
    final draft = widget.draft;
    if (draft == null) return;
    draft.title = _title.text;
    draft.note = _note.text;
  }

  bool get _hasDraft =>
      _title.text.trim().isNotEmpty || _note.text.trim().isNotEmpty;

  /// 收起 / 展开只改本次会话内的内存态（UX-COL-4）。
  void _setCollapsed(bool value) {
    setState(() => _collapsed = value);
  }

  /// 快速入口：直达收集面板并聚焦标题（顶栏按钮与 Ctrl+Alt+Space 同一入口）。
  void _quickCapture() {
    if (_collapsed) _setCollapsed(false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final note = _note.text.trim();
    try {
      await widget.db.captureInboxItem(
        title: title,
        note: note.isEmpty ? null : note,
      );
    } on SqliteException catch (e, s) {
      _log.warning('收集条目写库失败，已弹重试提示', e, s);
      _showSaveError(_submit);
      return;
    } on StateError catch (e, s) {
      _log.warning('收集条目写库失败，已弹重试提示', e, s);
      _showSaveError(_submit);
      return;
    }
    _title.clear();
    _note.clear();
    // 连续收集（默认关）：关 = 提交即收起面板；开 = 清空字段继续录入（collect.md）。
    if (!_continuous) _setCollapsed(true);
  }

  /// 写失败 toast（沿 01-行动-保存失败 样式）：「重试」重跑同一笔写操作。
  void _showSaveError(VoidCallback retry) {
    if (!mounted) return;
    setState(() {
      _pendingRetry = retry;
      _toast = (title: '保存失败', description: '条目尚未写入收件箱，请重试');
    });
  }

  void _retrySave() {
    final retry = _pendingRetry;
    setState(() => _toast = null);
    retry?.call();
  }

  void _startJudge() {
    final start = widget.onStartJudge;
    if (start != null) {
      start();
    } else {
      setState(() => _judging = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_judging) {
      return JudgePage(
        db: widget.db,
        onExit: () => setState(() => _judging = false),
        onOpenLogs: widget.onOpenLogs,
      );
    }
    final layout = ShellScope.maybeOf(context)?.layout ?? ShellLayout.wide;
    final items = _items;
    final inboxEmpty = items != null && items.isEmpty;
    final judgeEnabled = items != null && items.isNotEmpty;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.pagePaddingHorizontal,
            AppTokens.pagePaddingTop,
            AppTokens.pagePaddingHorizontal,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // UI-SHELL-6 面板可拖到 600：1440 窗口下页面区最窄 596，页头
              // 搜索框（260）+ 完整快捷键标签放不下。沿用本页按 layout 降级的
              // 模式，按内容宽降级：不足时藏搜索框、快捷键标签缩短。
              // 阈值与让位优先级是产品偏好，待确认。
              LayoutBuilder(
                builder: (context, constraints) {
                  final roomy = constraints.maxWidth >= 700;
                  return PageHeader(
                    title: '收集',
                    trailing: [
                      if (layout == ShellLayout.wide && roomy) ...[
                        SearchBox(
                          keyName: 'inboxSearch',
                          placeholder: '搜索收件箱…',
                          onChanged: (v) => setState(() => _query = v),
                        ),
                        const SizedBox(width: AppTokens.space3),
                      ],
                      TopBarButton(
                        keyName: 'quickEntry',
                        label: layout == ShellLayout.minimal || !roomy
                            ? '快速入口'
                            : '快速入口 Ctrl+Alt+Space',
                        icon: LucideIcons.keyboard,
                        onTap: _quickCapture,
                      ),
                      const SizedBox(width: 14),
                      TopBarButton(
                        keyName: 'openJudge',
                        label: items == null ? '开始判断' : '开始判断 ${items.length}',
                        icon: judgeEnabled ? LucideIcons.circleCheck : null,
                        style: TopBarButtonStyle.primary,
                        onTap: judgeEnabled ? _startJudge : null,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 42),
              if (_loadError != null)
                Expanded(
                  child: _stateContainer(
                    ErrorState(
                      key: const Key('state-error'),
                      title: '数据加载失败',
                      description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
                      onRetry: () => setState(() => _resubscribe(reset: true)),
                      onOpenLogs: widget.onOpenLogs,
                    ),
                  ),
                )
              else ...[
                if (_collapsed) _collapsedBar() else _captureCard(inboxEmpty),
                ..._body(items, inboxEmpty),
              ],
            ],
          ),
        ),
        if (_toast != null)
          Positioned(
            right: AppTokens.pagePaddingHorizontal,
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
    );
  }

  /// 面板下方：骨架 / 搜索结果 / 空态卡 / 「收件箱」标题 + 列表。
  List<Widget> _body(List<TaskItem>? items, bool inboxEmpty) {
    if (items == null) {
      return const [
        SizedBox(height: 22),
        // 骨架可滚动：560 高窗口下 6 行骨架比剩余高度高，不包会溢出。
        Expanded(
          child: SingleChildScrollView(
            child: SkeletonList(key: Key('state-loading')),
          ),
        ),
      ];
    }
    final query = _query.trim();
    if (query.isNotEmpty) {
      return [
        const SizedBox(height: 22),
        Expanded(child: _searchResults(items, query)),
      ];
    }
    if (inboxEmpty) {
      // 02-收集-收件箱空：面板下 40 起一张撑满剩余高度的状态卡。
      return [
        const SizedBox(height: 40),
        Expanded(
          child: _stateContainer(
            EmptyState(
              key: const Key('state-empty'),
              icon: LucideIcons.inbox,
              title: '收件箱已清空',
              description: '随手记录的想法会先落在这里，判断后再进入各分区',
            ),
          ),
        ),
      ];
    }
    return [
      SizedBox(height: _collapsed ? 24 : 22),
      _sectionHeader('收件箱'),
      const SizedBox(height: AppTokens.space1),
      Expanded(child: _inboxList(items)),
    ];
  }

  Widget _searchResults(List<TaskItem> items, String query) {
    final hits = items.where((i) => matchesQuery(i, query)).toList();
    if (hits.isEmpty) {
      return const EmptyState(
        key: Key('state-search-empty'),
        icon: LucideIcons.search,
        title: '没有找到匹配的收集条目',
        description: '换个关键词；搜索范围是收件箱条目的标题与描述',
      );
    }
    return ListView.builder(
      key: const Key('searchResults'),
      padding: EdgeInsets.zero,
      itemCount: hits.length,
      itemBuilder: (context, i) {
        final item = hits[i];
        return InboxRow(
          item: item,
          showSeparator: i < hits.length - 1,
          onTap: () => widget.onOpenDetail(item.id),
        );
      },
    );
  }

  Widget _inboxList(List<TaskItem> items) {
    return ListView.builder(
      key: const Key('inboxList'),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return InboxRow(
          item: item,
          showSeparator: i < items.length - 1,
          onTap: () => widget.onOpenDetail(item.id),
        );
      },
    );
  }

  /// 分组标题（02-收集 320,354 360x26：「收件箱」14/600 foreground，比内容左缘内缩 4）。
  Widget _sectionHeader(String title) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      key: const Key('inbox-header'),
      height: 26,
      child: Padding(
        padding: const EdgeInsets.only(left: AppTokens.space1),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: theme.textTheme.p.copyWith(
              color: theme.colorScheme.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  /// 空态 / 错误态容器卡（02-收集-收件箱空 316,436 1132x532：白底 #E9EAEE 描边圆角 12，
  /// 撑满内容区剩余高度，底部留白 32；13-交互状态 的主列表不描边，状态页按页面稿画卡）。
  Widget _stateContainer(Widget child) {
    final colors = ShadTheme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.pagePaddingHorizontal),
      child: Container(
        key: const Key('state-card'),
        decoration: BoxDecoration(
          color: colors.background,
          border: Border.all(color: colors.border),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusOverlay),
          ),
        ),
        child: child,
      ),
    );
  }

  /// 收集面板（02-收集 316,184 1132x148：surfaceLow 底 + accentBorder 描边圆角 12；
  /// 标题框 40 高、描述框 48 高 fill surfaceHigh stroke input；底部麦克风提示 +
  /// 收起（收件箱非空才有）+ 收进收件箱）。占位文字按 02-收集-收件箱空。
  Widget _captureCard(bool inboxEmpty) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final caption = theme.textTheme.custom['caption']!;
    final canSubmit = _title.text.trim().isNotEmpty;
    return Container(
      key: const Key('capturePanel'),
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        border: Border.all(color: colors.custom['accentBorder']!),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space4,
        14,
        AppTokens.space4,
        6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelField(
            inputKey: const Key('titleField'),
            controller: _title,
            focusNode: _titleFocus,
            height: 40,
            placeholder: '标题 *',
            placeholderStyle: caption.copyWith(
              color: colors.custom['textFaint'],
            ),
            style: theme.textTheme.p,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 6),
          _PanelField(
            inputKey: const Key('noteField'),
            controller: _note,
            height: 48,
            placeholder: '描述（可选）',
            placeholderStyle: caption.copyWith(
              color: colors.custom['textFaint'],
            ),
            style: theme.textTheme.p.copyWith(color: colors.mutedForeground),
            minLines: 2,
            maxLines: 2,
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              // 语音跟随系统输入法听写（collect.md voice-dictation），这里只是提示图标。
              Icon(LucideIcons.mic, size: 14, color: colors.mutedForeground),
              const Spacer(),
              if (!inboxEmpty) ...[
                TopBarButton(
                  keyName: 'collapseCapture',
                  label: '收起',
                  onTap: () => _setCollapsed(true),
                ),
                const SizedBox(width: AppTokens.space2),
              ],
              TopBarButton(
                keyName: 'submitCapture',
                label: '收进收件箱',
                icon: LucideIcons.circleArrowDown,
                style: TopBarButtonStyle.primary,
                onTap: canSubmit ? _submit : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 面板收起条（02-收集-面板收起 316,248 1132x44）：键盘图标 +「收集面板已收起 · 草稿已保留」
  /// 12 textSub + 右端「展开面板」112x30 accent 软底。
  Widget _collapsedBar() {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const Key('capturePanelCollapsed'),
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        border: Border.all(color: colors.custom['accentBorder']!),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.keyboard, size: 15, color: colors.mutedForeground),
          const SizedBox(width: 9),
          Text(
            _hasDraft ? '收集面板已收起 · 草稿已保留' : '收集面板已收起',
            key: const Key('capture-collapsed-hint'),
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const Spacer(),
          TopBarButton(
            keyName: 'expandCapture',
            label: '展开面板',
            icon: LucideIcons.chevronDown,
            style: TopBarButtonStyle.soft,
            height: 30,
            onTap: () => _setCollapsed(false),
          ),
        ],
      ),
    );
  }
}

/// 面板输入框（02-收集 332,198 1100x40 / 332,244 1100x48：fill surfaceHigh、stroke input、
/// 圆角 8，文字内缩 14；外框由容器画，ShadInput 自身去边框去底色）。
class _PanelField extends StatelessWidget {
  final Key inputKey;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final double height;
  final String placeholder;
  final TextStyle placeholderStyle;
  final TextStyle style;
  final int? minLines;
  final int? maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const _PanelField({
    required this.inputKey,
    required this.controller,
    required this.height,
    required this.placeholder,
    required this.placeholderStyle,
    required this.style,
    this.focusNode,
    this.minLines,
    this.maxLines,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Container(
      height: height,
      // 竖向 3：描述框 48 - 边框 2 - 6 = 40 = 两行 20，正好不溢出。
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      decoration: BoxDecoration(
        color: colors.custom['surfaceHigh'],
        border: Border.all(color: colors.input),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusContainer),
        ),
      ),
      child: ShadInput(
        key: inputKey,
        controller: controller,
        focusNode: focusNode,
        placeholder: Text(placeholder),
        placeholderStyle: placeholderStyle,
        style: style,
        padding: EdgeInsets.zero,
        minLines: minLines,
        maxLines: maxLines,
        cursorColor: colors.primary,
        decoration: ShadDecoration(
          border: ShadBorder.all(width: 0),
          focusedBorder: ShadBorder.all(width: 0),
          secondaryBorder: ShadBorder.all(width: 0),
          secondaryFocusedBorder: ShadBorder.all(width: 0),
          color: colors.background.withValues(alpha: 0),
          shadows: const [],
        ),
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      ),
    );
  }
}
