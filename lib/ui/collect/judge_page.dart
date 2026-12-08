import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/controls.dart';
import '../shared/dialogs.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../shared/tag_picker.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';
import 'inbox_row.dart' show captureTimeLabel;
import 'judge_guide.dart';

/// 判断页（03-判断 5 个状态页 / judge.md）：路由 judge，从收集页「开始判断」push 进入。
/// 顶栏：标题 +「第 N 张 · 共 M 张」+ 进度条 + 顺序 LIFO / FIFO（持久化）+ 引导模式开关
/// + 撤回 + 减压出口（设置开启才显示）+ 关闭。卡片：标题 / 描述可内联编辑（提交或失焦写库）、
/// 标签 chip、五选归类（选中后「确认过卡」落库；未选确认 = 跳过）、引导问题链（judge_guide.dart）。
/// 队列是进入时的一次性快照（inboxSnapshot），判断中的新收集不插队；全部过卡后停在
/// 「判断完成」页，「回到收集页」退出。关闭 / 减压出口 / Esc 都只退出，已过卡的以库为准。
class JudgePage extends StatefulWidget {
  final AppDatabase db;
  final VoidCallback onExit;

  /// 加载失败态「打开日志目录」；null 隐藏按钮。
  final VoidCallback? onOpenLogs;

  /// 快照加载注入点：测试注入抛异常的假件触发加载失败态（03-判断-加载失败），
  /// 生产为 null 走 db.inboxSnapshot()。
  final Future<List<TaskItem>> Function()? inboxSnapshotOverride;

  const JudgePage({
    super.key,
    required this.db,
    required this.onExit,
    this.onOpenLogs,
    this.inboxSnapshotOverride,
  });

  @override
  State<JudgePage> createState() => _JudgePageState();
}

class _JudgePageState extends State<JudgePage> {
  late final TransitionService _ts = TransitionService(widget.db);
  late final TagService _tagSvc = TagService(widget.db);

  static const _orderKey = 'queueOrder';
  static const _reliefKey = 'reliefExit';

  /// 完成页统计单位（03-判断-收件箱已清空「3 条行动 · 1 个项目 · 2 条未来可能会」）。
  static const _units = {
    '行动': '条行动',
    '项目': '个项目',
    '等待': '条等待',
    '未来可能会': '条未来可能会',
    '参考资料': '条参考资料',
    '垃圾箱': '条垃圾箱',
  };

  // null = 首帧加载中；_loadError 非空 = 加载失败。
  List<TaskItem>? _queue;
  Object? _loadError;
  int _index = 0;
  final List<({String id, String tally})> _undo = [];
  final Map<String, int> _tally = {};
  bool _guide = false; // 引导模式：不跨会话保留（judge.md guide-mode）
  GuideStep _guideStep = GuideStep.qAction; // 引导当前问（顶栏副标题跟随）
  bool _lifo = true;
  bool _relief = false;
  ClassifyTarget? _choice; // 普通模式已选归类，确认过卡才落库
  bool _picking = false; // 「项目」行展开：新建 / 已有项目
  Set<String> _selectedTags = {}; // 仅归类到行动 / 项目时落库（tags.md）
  Map<String, String> _tagNames = {};
  List<TaskItem> _projects = [];
  StreamSubscription<List<TaskItem>>? _projectsSub;

  // 内联编辑（card-editing）：按当前卡同步控制器；提交 / 失焦写库并回写快照。
  final _editTitle = TextEditingController();
  final _editNote = TextEditingController();
  final _titleFocus = FocusNode();
  final _noteFocus = FocusNode();
  String? _syncedID;

  @override
  void initState() {
    super.initState();
    _load();
    _titleFocus.addListener(_onTitleFocus);
    _noteFocus.addListener(_onNoteFocus);
    _projectsSub = widget.db.watchProjects().listen((list) {
      if (mounted) setState(() => _projects = list);
    });
  }

  @override
  void dispose() {
    _titleFocus
      ..removeListener(_onTitleFocus)
      ..dispose();
    _noteFocus
      ..removeListener(_onNoteFocus)
      ..dispose();
    _editTitle.dispose();
    _editNote.dispose();
    _projectsSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _queue = null;
      _loadError = null;
    });
    try {
      final order = await widget.db.metaGet(_orderKey);
      final relief = await widget.db.metaGet(_reliefKey);
      final tags = await widget.db.allTags();
      final snapshot = widget.inboxSnapshotOverride;
      final items = await (snapshot?.call() ?? widget.db.inboxSnapshot());
      if (!mounted) return;
      setState(() {
        _lifo = order != 'fifo';
        _relief = relief == '1';
        _tagNames = {for (final t in tags) t.id: t.name};
        // 快照天然是新收集在前（LIFO）；FIFO = 整体反转（judge.md queue-order）。
        _queue = _lifo ? items : items.reversed.toList();
        _index = 0;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  TaskItem? get _current {
    final q = _queue;
    if (q == null || _index >= q.length) return null;
    return q[_index];
  }

  bool get _done {
    final q = _queue;
    return q != null && _index >= q.length;
  }

  // ---- 归类 ----

  static String _tallyOf(ClassifyTarget target) => switch (target) {
    ToNewProject() => '项目',
    ToWaiting() => '等待',
    ToSomeday() => '未来可能会',
    ToReference() => '参考资料',
    ToTrash() => '垃圾箱',
    _ => '行动',
  };

  /// 确认过卡：已选归类则落库（标签随行动 / 项目挂载），未选视作跳过。
  /// 归类「垃圾箱」先出确认对话框（UI-SHELL-15 / AC-JDG-7）：取消不过卡。
  Future<void> _confirm() async {
    final target = _choice;
    if (target == null || (_mutexLocked && target is! ToAction && target is! ToWaiting)) {
      await _skip();
      return;
    }
    if (target is ToTrash) {
      await _confirmTrash(target);
      return;
    }
    await _commit(target);
  }

  /// 「垃圾箱」的确认对话框（AC-JDG-7 普通模式 / AC-JDG-10 引导终点）：
  /// 确认 = 落库并过卡；取消 = 不写库，普通模式留在待判断，引导停在当前问。
  Future<void> _confirmTrash(ClassifyTarget target) async {
    final item = _current;
    if (item == null || !mounted) return;
    final ok = await confirmTrash(
      context,
      title: '移到回收站',
      description: '「${item.title}」会进入回收站，可从沉淀的回收站恢复',
      keyName: 'judgeTrashConfirm',
    );
    if (!ok || !mounted) return;
    await _commit(target);
  }

  /// 归属互斥（AC-JDG-3 / UI-JDG-11）：已挂项目的条目不提供「项目 / 未来可能会 /
  /// 垃圾箱」三项，确认时同样拒掉互斥目标（视作跳过）。
  bool get _mutexLocked => _current?.parentID != null;

  Future<void> _commit(ClassifyTarget target, {bool complete = false}) async {
    final item = _current;
    if (item == null) return;
    await _commitEdit();
    try {
      if (complete) {
        final projectID = target is ToProjectAction ? target.projectID : null;
        await _ts.classifyAndComplete(item.id, projectID: projectID);
      } else {
        await _ts.classify(item.id, target);
      }
    } catch (_) {
      return; // 落库失败不动队列，用户可重试同一选择
    }
    // 标签挂载失败不阻断过卡：kind/status 已落库即是真相源，标签可重打。
    if (target is ToAction ||
        target is ToProjectAction ||
        target is ToNewProject) {
      try {
        if (_selectedTags.isNotEmpty) {
          await _tagSvc.attachTags(item.id, _selectedTags.toList());
        }
      } catch (_) {}
    }
    final tally = _tallyOf(target);
    setState(() {
      _undo.add((id: item.id, tally: tally));
      _tally[tally] = (_tally[tally] ?? 0) + 1;
    });
    _advance();
  }

  /// 引导「立即执行 → 完成」：归类 + 完成一次过卡，标签随落库。
  Future<void> _commitAndComplete({String? projectID}) async {
    final target = projectID == null
        ? const ToAction()
        : ToProjectAction(projectID);
    await _commit(target, complete: true);
  }

  /// 跳过 = 不改任何状态，已选标签不保留，指针推进。
  Future<void> _skip() async {
    await _commitEdit();
    _advance();
  }

  void _advance() {
    setState(() {
      _choice = null;
      _picking = false;
      _selectedTags = {};
      if (_index + 1 >= _queue!.length) {
        _index = _queue!.length; // 停在完成页
      } else {
        _index++;
      }
    });
  }

  /// 撤回：上一张已过审卡片走 toInbox（已完成直达收件箱、项目回炉），回到队首。
  Future<void> _undoLast() async {
    if (_undo.isEmpty) return;
    final last = _undo.removeLast();
    try {
      await _ts.toInbox(last.id);
    } catch (_) {
      _undo.add(last);
      return;
    }
    if (!mounted) return;
    setState(() {
      _index--;
      _tally[last.tally] = (_tally[last.tally] ?? 1) - 1;
    });
  }

  /// 顺序切换（judge.md queue-order）：持久化；当前卡不动，剩余卡片按新顺序重排。
  Future<void> _toggleOrder() async {
    setState(() => _lifo = !_lifo);
    await widget.db.metaSet(_orderKey, _lifo ? 'lifo' : 'fifo');
    final q = _queue;
    if (q == null || _index >= q.length) return;
    final rest = q.sublist(_index + 1)
      ..sort(
        (a, b) => _lifo
            ? b.updatedAt.compareTo(a.updatedAt)
            : a.updatedAt.compareTo(b.updatedAt),
      );
    setState(() {
      q
        ..removeRange(_index + 1, q.length)
        ..addAll(rest);
    });
  }

  Future<void> _pickTags() async {
    final item = _current;
    if (item == null) return;
    final picked = await showTagPicker(
      context,
      db: widget.db,
      initiallySelected: _selectedTags,
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedTags = picked);
  }

  // ---- 内联编辑 ----

  void _onTitleFocus() {
    if (!_titleFocus.hasFocus) _commitEdit();
  }

  void _onNoteFocus() {
    if (!_noteFocus.hasFocus) _commitEdit();
  }

  /// 换卡时把控制器同步到当前卡（后续新建项目取的就是编辑后的标题）。
  void _syncEditors(TaskItem item) {
    if (_syncedID == item.id) return;
    _syncedID = item.id;
    _editTitle.value = TextEditingValue(
      text: item.title,
      selection: TextSelection.collapsed(offset: item.title.length),
    );
    _editNote.value = TextEditingValue(
      text: item.note ?? '',
      selection: TextSelection.collapsed(offset: (item.note ?? '').length),
    );
    _choice = null;
    _picking = false;
    _selectedTags = {};
  }

  /// 编辑写库并回写快照；无变化直接返回。空标题视为未修改。
  Future<void> _commitEdit() async {
    final item = _current;
    if (item == null) return;
    final title = _editTitle.text.trim();
    final note = _editNote.text.trim();
    if (title.isEmpty || (title == item.title && note == (item.note ?? ''))) {
      return;
    }
    try {
      final updated = await widget.db.updateItemFields(
        item.id,
        title: Value(title),
        note: Value(note.isEmpty ? null : note),
      );
      if (!mounted) return;
      final i = _queue?.indexWhere((q) => q.id == item.id) ?? -1;
      if (i >= 0) setState(() => _queue![i] = updated);
    } catch (_) {}
  }

  // ---- 视图 ----

  @override
  Widget build(BuildContext context) {
    final layout = ShellScope.maybeOf(context)?.layout ?? ShellLayout.wide;
    final queue = _queue;
    final Widget body;
    if (_loadError != null) {
      body = _stateContainer(
        ErrorState(
          key: const Key('state-error'),
          title: '数据加载失败',
          description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
          onRetry: _load,
          onOpenLogs: widget.onOpenLogs,
        ),
      );
    } else if (queue == null) {
      body = _stateContainer(
        const SingleChildScrollView(
          child: SkeletonList(key: Key('state-loading')),
        ),
      );
    } else if (_done) {
      body = _doneView();
    } else {
      final item = queue[_index];
      _syncEditors(item);
      body = _card(layout, item);
    }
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
          const SizedBox(height: 22),
          Expanded(child: body),
        ],
      ),
    );
  }

  /// 顶栏（03-判断 100..134 / 07-判断引导 318..164）：引导模式标题「判断 · 引导模式」，
  /// 副标题「第 N 问 · 共 M 问」（guide 顶栏 1200..1416,104）：撤回 / 退出引导 / 跳过 / 关闭；
  /// 普通模式右侧 顺序 / 引导模式 / 撤回 / 减压出口 / 关闭，间距 12。
  /// minimal（≤900）：副标题隐藏、按钮缩短，保证 800 宽不溢出。
  Widget _header(ShellLayout layout) {
    final total = _queue?.length ?? 0;
    final minimal = layout == ShellLayout.minimal;
    final String? subtitle;
    if (_queue == null || minimal) {
      subtitle = null;
    } else if (_done) {
      subtitle = '已全部过卡';
    } else if (_guide) {
      subtitle = _guideStep.stageLabel;
    } else {
      subtitle = '第 ${_index + 1} 张 · 共 $total 张';
    }
    final gap = const SizedBox(width: AppTokens.space3);
    final colors = ShadTheme.of(context).colorScheme;
    return PageHeader(
      title: _guide ? '判断 · 引导模式' : '判断',
      titleWidth: _guide ? 220 : 120,
      subtitle: subtitle,
      afterSubtitle: _queue == null || layout != ShellLayout.wide
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 10),
                SizedBox(
                  width: 160,
                  child: AppProgressBar(
                    key: const Key('judge-progress'),
                    value: total == 0
                        ? 1
                        : (_done ? total : _index + 1) / total,
                  ),
                ),
              ],
            ),
      trailing: [
        if (!_guide) ...[
          TopBarButton(
            keyName: 'judgeOrder',
            label: _lifo
                ? (minimal ? 'LIFO' : '顺序 LIFO')
                : (minimal ? 'FIFO' : '顺序 FIFO'),
            style: TopBarButtonStyle.soft,
            onTap: _toggleOrder,
          ),
          gap,
          TopBarButton(
            keyName: 'choice-judgeMode-guide',
            label: minimal ? '引导 · 关' : '引导模式 · 关',
            icon: LucideIcons.circleHelp,
            style: TopBarButtonStyle.outline,
            onTap: () => setState(() {
              _guide = true;
              _guideStep = GuideStep.qAction;
              _choice = null;
              _picking = false;
            }),
          ),
          gap,
        ],
        TopBarButton(
          keyName: 'judgeUndo',
          label: '撤回',
          icon: LucideIcons.undo2,
          onTap: _undo.isEmpty ? null : _undoLast,
        ),
        if (_guide) ...[
          gap,
          TopBarButton(
            keyName: 'judgeGuideExit',
            label: minimal ? '退出' : '退出引导',
            icon: LucideIcons.logOut,
            onTap: () => setState(() => _guide = false),
          ),
          gap,
          // 07 各页 1328,104/168「跳过」76x32：引导跳过放顶栏，语义同普通模式底部行。
          TopBarButton(
            keyName: 'judgeSkip',
            label: '跳过',
            onTap: _skip,
          ),
        ],
        // 减压出口（UI-JDG-4）：设置开启且宽布局才显示。
        if (!_guide && _relief && layout == ShellLayout.wide) ...[
          gap,
          TopBarButton(
            keyName: 'judgeRelief',
            label: '减压出口',
            onTap: widget.onExit,
          ),
        ],
        gap,
        ShadIconButton.ghost(
          key: const Key('judgeExit'),
          width: 32,
          height: 32,
          padding: EdgeInsets.zero,
          backgroundColor: colors.custom['surfaceHigh'],
          hoverBackgroundColor: colors.border,
          foregroundColor: colors.mutedForeground,
          icon: const Icon(LucideIcons.x, size: 13),
          onPressed: widget.onExit,
        ),
      ],
    );
  }

  /// 空态 / 错误态 / 完成页的容器卡（03-判断-加载失败 316,248 1132x720 白底 #E9EAEE 描边圆角 12，
  /// 撑满内容区剩余高度，底部留白 32）。
  Widget _stateContainer(Widget child) {
    final colors = ShadTheme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.pagePaddingHorizontal),
      child: Container(
        key: const Key('judge-state-card'),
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

  /// 完成页（03-判断-收件箱已清空）：successSoft 方块 + 勾、「判断完成」18/600、
  /// 「N 张卡片已全部归类 …」12 textSub、底部居中「回到收集页」140x36。
  Widget _doneView() {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final total = _tally.values.fold(0, (a, b) => a + b);
    final parts = [
      for (final e in _tally.entries)
        if (e.value > 0) '${e.value} ${_units[e.key]}',
    ];
    final emptyAtEntry = _queue!.isEmpty;
    return _stateContainer(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 36),
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.custom['successSoft'],
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusContainer),
                ),
              ),
              child: Center(
                child: Icon(
                  LucideIcons.check,
                  size: 28,
                  color: colors.custom['success'],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.space4),
          Text(
            key: const Key('judge-done-title'),
            emptyAtEntry ? '收件箱已清空' : '判断完成',
            textAlign: TextAlign.center,
            style: theme.textTheme.h3.copyWith(color: colors.foreground),
          ),
          if (total > 0) ...[
            const SizedBox(height: 6),
            Text(
              key: const Key('judge-done-summary'),
              '$total 张卡片已全部归类 ${parts.join(' · ')}',
              textAlign: TextAlign.center,
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ],
          const Spacer(),
          Center(
            child: TopBarButton(
              keyName: 'judgeBackToCollect',
              label: '回到收集页',
              style: TopBarButtonStyle.primary,
              height: 36,
              onTap: widget.onExit,
            ),
          ),
          const SizedBox(height: AppTokens.space4 + 4),
        ],
      ),
    );
  }

  /// 判断卡（03-判断 316,164 1132x740 白底描边圆角 12）：标题 / 采集时间、描述、标签 chip、
  /// 分隔线、归类区（五选或引导链）、底部 跳过 / 确认过卡。
  Widget _card(ShellLayout layout, TaskItem item) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final noBorder = ShadDecoration(
      border: ShadBorder.all(width: 0),
      focusedBorder: ShadBorder.all(width: 0),
      secondaryBorder: ShadBorder.all(width: 0),
      secondaryFocusedBorder: ShadBorder.all(width: 0),
      color: colors.background.withValues(alpha: 0),
      shadows: const [],
    );
    final side = const EdgeInsets.symmetric(
      horizontal: AppTokens.space4 + AppTokens.space2,
    );
    return Container(
      key: const Key('judgeCard'),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      padding: const EdgeInsets.only(top: 22, bottom: AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: side,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ShadInput(
                    key: const Key('judgeTitleField'),
                    controller: _editTitle,
                    focusNode: _titleFocus,
                    style: theme.textTheme.h2.copyWith(
                      color: colors.foreground,
                    ),
                    placeholder: Text('标题'),
                    placeholderStyle: theme.textTheme.h2.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                    padding: EdgeInsets.zero,
                    decoration: noBorder,
                    textInputAction: TextInputAction.done,
                    cursorColor: colors.primary,
                    onSubmitted: (_) => _commitEdit(),
                  ),
                ),
                const SizedBox(width: AppTokens.space4),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${captureTimeLabel(item.updatedAt)} 采集',
                    key: const Key('judge-captured-at'),
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: side,
            child: ShadInput(
              key: const Key('judgeNoteField'),
              controller: _editNote,
              focusNode: _noteFocus,
              style: theme.textTheme.p.copyWith(color: colors.mutedForeground),
              placeholder: const Text('添加描述…'),
              placeholderStyle: theme.textTheme.p.copyWith(
                color: colors.custom['textFaint'],
              ),
              padding: EdgeInsets.zero,
              decoration: noBorder,
              minLines: 1,
              maxLines: 3,
              cursorColor: colors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: side,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final id in _selectedTags)
                  SoftChip(
                    '#${_tagNames[id] ?? id}',
                    key: Key('judge-tag-$id'),
                    onTap: () => setState(
                      () => _selectedTags = {..._selectedTags}..remove(id),
                    ),
                  ),
                SoftChip(
                  '+ 添加标签',
                  key: const Key('judgeTagsToggle'),
                  dashed: true,
                  onTap: _pickTags,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.space4 + 4),
          Padding(
            padding: side,
            child: Container(height: 1, color: colors.custom['divider']),
          ),
          Expanded(
            child: _guide
                ? GuideFlow(
                    // 按卡片 id 挂载：换卡 / 撤回时重建，步骤状态与倒计时重置。
                    key: Key('guide-${item.id}'),
                    projects: _projects,
                    onClassify: (target) => target is ToTrash
                        ? _confirmTrash(target)
                        : _commit(target),
                    onClassifyAndComplete: ({projectID}) =>
                        _commitAndComplete(projectID: projectID),
                    onStageChanged: (step) {
                      if (_guideStep != step) setState(() => _guideStep = step);
                    },
                  )
                : _choices(),
          ),
          // 普通模式底部 跳过 / 确认过卡；引导模式跳过在顶栏，卡底行由 GuideFlow 自带。
          if (!_guide)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.pagePaddingHorizontal,
                AppTokens.space3,
                AppTokens.pagePaddingHorizontal,
                0,
              ),
              child: Row(
                children: [
                  TopBarButton(
                    keyName: 'judgeSkip',
                    label: '跳过',
                    height: 40,
                    onTap: _skip,
                  ),
                  const Spacer(),
                  TopBarButton(
                    keyName: 'judgeConfirm',
                    label: '确认过卡',
                    style: TopBarButtonStyle.primary,
                    height: 44,
                    onTap: _confirm,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 五选归类（03-判断 330..602）：首行 64 高、其余 52，图标 20 @+30，文字 14 @+64，
  /// 行尾 ›；选中 = 左缘 3px accent 竖条 + 图标文字 accent；垃圾箱文字 danger。
  /// 「项目」行展开：新建项目 / 已有项目各一行 40 高、缩进 64。
  Widget _choices() {
    String? projectLabel;
    final choice = _choice;
    if (choice is ToProjectAction) {
      for (final p in _projects) {
        if (p.id == choice.projectID) projectLabel = p.title;
      }
      projectLabel ??= '已有项目';
    } else if (choice is ToNewProject) {
      projectLabel = '新建项目';
    }
    final colors = ShadTheme.of(context).colorScheme;
    // 归属互斥（AC-JDG-3 / UI-JDG-11）：已挂项目的条目不渲染「项目 / 未来可能会 /
    // 垃圾箱」三行，等待行成为末行（不画尾部分隔线）。
    final locked = _mutexLocked;
    return ListView(
      key: const Key('judge-choices'),
      padding: EdgeInsets.zero,
      children: [
        _divider(),
        _ChoiceRow(
          keyName: 'judgeToAction',
          icon: LucideIcons.circleCheck,
          iconColor: colors.primary,
          label: '行动',
          first: true,
          selected: choice is ToAction,
          onTap: () => setState(() => _choice = const ToAction()),
        ),
        if (!locked)
          _ChoiceRow(
            keyName: 'judgePickProject',
            icon: LucideIcons.folder,
            iconColor: colors.custom['success']!,
            label: '项目',
            selected: choice is ToProjectAction || choice is ToNewProject,
            trailing: projectLabel,
            onTap: () => setState(() => _picking = !_picking),
          ),
        if (!locked && _picking) ...[
          _ChoiceRow(
            keyName: 'judgeNewProject',
            label: '新建项目（以卡片标题命名）',
            indent: true,
            selected: choice is ToNewProject,
            onTap: () => setState(() {
              _choice = const ToNewProject();
              _picking = false;
            }),
          ),
          for (final p in _projects)
            _ChoiceRow(
              keyName: 'judgeProjectOption-${p.id}',
              label: p.title,
              indent: true,
              selected: choice is ToProjectAction && choice.projectID == p.id,
              onTap: () => setState(() {
                _choice = ToProjectAction(p.id);
                _picking = false;
              }),
            ),
        ],
        _ChoiceRow(
          keyName: 'judgeToWaiting',
          icon: LucideIcons.hourglass,
          iconColor: colors.custom['warning']!,
          label: '等待',
          selected: choice is ToWaiting,
          last: locked,
          onTap: () => setState(() => _choice = const ToWaiting()),
        ),
        if (!locked)
          _ChoiceRow(
            keyName: 'judgeToSomeday',
            icon: LucideIcons.sparkles,
            iconColor: colors.custom['someday']!,
            label: '未来可能会',
            selected: choice is ToSomeday,
            onTap: () => setState(() => _choice = const ToSomeday()),
          ),
        if (!locked)
          _ChoiceRow(
            keyName: 'judgeToTrash',
            icon: LucideIcons.trash,
            iconColor: colors.destructive,
            label: '垃圾箱',
            danger: true,
            selected: choice is ToTrash,
            last: true,
            onTap: () => setState(() => _choice = const ToTrash()),
          ),
      ],
    );
  }

  Widget _divider() => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppTokens.pagePaddingHorizontal,
    ),
    child: Container(
      height: 1,
      color: ShadTheme.of(context).colorScheme.custom['divider'],
    ),
  );
}

/// 归类行：Hover 底 surfaceLow；选中左缘 3px accent 竖条、图标与文字 accent（danger 行除外）。
class _ChoiceRow extends StatefulWidget {
  final String keyName;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool selected;
  final bool danger;
  final bool first;
  final bool last;
  final bool indent;
  final String? trailing;
  final VoidCallback onTap;

  const _ChoiceRow({
    required this.keyName,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.iconColor,
    this.danger = false,
    this.first = false,
    this.last = false,
    this.indent = false,
    this.trailing,
  });

  @override
  State<_ChoiceRow> createState() => _ChoiceRowState();
}

class _ChoiceRowState extends State<_ChoiceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final accent = widget.selected && !widget.danger;
    final fg = widget.danger
        ? colors.destructive
        : accent
        ? colors.primary
        : colors.foreground;
    final iconColor = accent
        ? colors.primary
        : (widget.iconColor ?? colors.mutedForeground);
    return Column(
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              key: Key(widget.keyName),
              height: widget.first ? 64 : (widget.indent ? 40 : 52),
              padding: EdgeInsets.only(
                left: widget.indent ? 64 : 30,
                right: 24,
              ),
              decoration: BoxDecoration(
                color: _hovered && !widget.selected
                    ? colors.custom['surfaceLow']
                    : null,
                border: widget.selected
                    ? Border(left: BorderSide(color: colors.primary, width: 3))
                    : null,
              ),
              child: Row(
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 20, color: iconColor),
                    const SizedBox(width: 14),
                  ],
                  Text(
                    widget.label,
                    style: theme.textTheme.p.copyWith(color: fg),
                  ),
                  if (widget.trailing != null) ...[
                    const SizedBox(width: AppTokens.space3),
                    Text(
                      widget.trailing!,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 14,
                    color: colors.custom['textFaint'],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!widget.last)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.pagePaddingHorizontal,
            ),
            child: Container(height: 1, color: colors.custom['divider']),
          ),
      ],
    );
  }
}
