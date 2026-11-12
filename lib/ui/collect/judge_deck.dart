import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/tag_picker.dart';
import 'judge_guide.dart';

/// 判断卡组（judge.md）：普通模式逐张过卡五选归类，确认即落库；
/// 引导模式为分支问题链（judge_guide.dart），终点选择即提交过卡。
/// 队列是进入判断时的快照（collect_page 传入的可变 List），判断中
/// 新收集不插队，退出后可见；跳过只移指针不改状态。
/// 默认顺序 = 收件箱列表序（新收集在前，LIFO）。
/// 每次进入默认普通模式，切换即时生效、不跨会话保留（guide-mode）。
class JudgeDeck extends StatefulWidget {
  final AppDatabase db;
  final List<TaskItem> queue;
  final VoidCallback onDone;

  const JudgeDeck({
    super.key,
    required this.db,
    required this.queue,
    required this.onDone,
  });

  @override
  State<JudgeDeck> createState() => _JudgeDeckState();
}

class _JudgeDeckState extends State<JudgeDeck> {
  late final TransitionService _ts = TransitionService(widget.db);
  late final TagService _tags = TagService(widget.db);
  int _index = 0;
  final List<String> _undo = [];
  bool _picking = false;
  bool _guide = false; // 引导模式：不持久化，每次进入默认普通
  bool _editing = false; // 卡片标题 / 描述编辑（card-editing，两模式共用）
  final _editTitle = TextEditingController();
  final _editNote = TextEditingController();

  /// 当前卡已选标签：仅归类到行动 / 项目（含新建项目）时落库；
  /// 跳过和非行动目标不保留（tags.md）。
  Set<String> _selectedTags = {};

  @override
  void initState() {
    super.initState();
    // 保存按钮的可用态跟随标题输入变化。
    _editTitle.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _editTitle.dispose();
    _editNote.dispose();
    super.dispose();
  }

  void _advance() {
    setState(() {
      _selectedTags = {};
      _editing = false; // 下一张不继承编辑态与标签
      _picking = false;
    });
    if (_index + 1 >= widget.queue.length) {
      widget.onDone();
    } else {
      setState(() => _index++);
    }
  }

  /// 标签挂载失败不阻断过卡：kind/status 已落库即是真相源，标签可重打；
  /// 若在此中断，指针会停在已归类的卡上（再点归类报错、撤回栈缺条目）。
  Future<void> _attachTagsQuietly(String id) async {
    if (_selectedTags.isEmpty) return;
    try {
      await _tags.attachTags(id, _selectedTags.toList());
    } catch (_) {}
  }

  Future<void> _classify(String id, ClassifyTarget target) async {
    await _ts.classify(id, target);
    if (target is ToAction ||
        target is ToProjectAction ||
        target is ToNewProject) {
      await _attachTagsQuietly(id);
    }
    _undo.add(id);
    _advance();
  }

  /// 引导「立即执行 → 完成」：归类 + 完成一次过卡；完成形态是行动，标签随落库。
  Future<void> _classifyAndComplete(String id, {String? projectID}) async {
    await _ts.classifyAndComplete(id, projectID: projectID);
    await _attachTagsQuietly(id);
    _undo.add(id);
    _advance();
  }

  Future<void> _undoLast() async {
    if (_undo.isEmpty) return;
    final id = _undo.removeLast();
    await _ts.toInbox(id);
    setState(() => _index--);
  }

  void _startEdit(TaskItem item) {
    _editTitle.text = item.title;
    _editNote.text = item.note ?? '';
    setState(() => _editing = true);
  }

  /// 编辑保存：立即写库并回写快照（queue 是可变快照，后续新建项目取的就是新标题）。
  Future<void> _saveCardEdit(TaskItem item) async {
    final title = _editTitle.text.trim();
    if (title.isEmpty) return;
    final note = _editNote.text.trim();
    final updated = await widget.db.updateItemFields(
      item.id,
      title: Value(title),
      note: Value(note.isEmpty ? null : note),
    );
    setState(() {
      widget.queue[_index] = updated;
      _editing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (_index >= widget.queue.length) {
      return Center(child: Text('收件箱已清空', style: theme.textTheme.muted));
    }
    final item = widget.queue[_index];
    final canSave = _editTitle.text.trim().isNotEmpty;
    // 项目列表走 StreamBuilder（关联已有项目 / 选择器数据源）。
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchProjects(),
      builder: (context, snap) {
        final projects = snap.data ?? const <TaskItem>[];
        return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text('判断', style: theme.textTheme.h2),
            const Spacer(),
            Text(
              '${_index + 1} / ${widget.queue.length}',
              style: theme.textTheme.muted,
            ),
            const SizedBox(width: 8),
            ShadButton.ghost(
              key: const Key('judgeExit'),
              onPressed: widget.onDone,
              child: const Text('退出'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            _modeChoice(
              value: 'normal',
              label: '普通',
              selected: !_guide,
              onPick: () => setState(() => _guide = false),
            ),
            const SizedBox(width: 4),
            _modeChoice(
              value: 'guide',
              label: '引导',
              selected: _guide,
              onPick: () => setState(() => _guide = true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ShadCard(
          key: const Key('judgeCard'),
          title: Row(
            children: [
              Expanded(child: Text(item.title, style: theme.textTheme.h3)),
              if (!_editing)
                ShadButton.ghost(
                  key: const Key('judgeEdit'),
                  leading: const Icon(LucideIcons.penLine, size: 16),
                  onPressed: () => _startEdit(item),
                  child: const Text('编辑'),
                ),
            ],
          ),
          description: item.note == null || item.note!.isEmpty
              ? null
              : Text(item.note!, style: theme.textTheme.muted),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editing) ...[
                ShadInput(
                  key: const Key('judgeTitleField'),
                  controller: _editTitle,
                  placeholder: const Text('标题'),
                ),
                const SizedBox(height: 8),
                ShadInput(
                  key: const Key('judgeNoteField'),
                  controller: _editNote,
                  placeholder: const Text('描述（可选）'),
                  minLines: 1,
                  maxLines: 4,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ShadButton(
                      key: const Key('judgeEditSave'),
                      onPressed: canSave ? () => _saveCardEdit(item) : null,
                      child: const Text('保存'),
                    ),
                    const SizedBox(width: 8),
                    ShadButton.ghost(
                      key: const Key('judgeEditCancel'),
                      onPressed: () => setState(() => _editing = false),
                      child: const Text('取消'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ShadSeparator.horizontal(color: theme.colorScheme.border),
                const SizedBox(height: 12),
              ],
              if (_guide)
                GuideFlow(
                  // 按卡片 id 挂载：换卡 / 撤回时重建，步骤状态与倒计时重置。
                  key: Key('guide-${item.id}'),
                  projects: projects,
                  onClassify: (target) => _classify(item.id, target),
                  onClassifyAndComplete: ({projectID}) =>
                      _classifyAndComplete(item.id, projectID: projectID),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ShadButton(
                      key: const Key('judgeToAction'),
                      onPressed: () => _classify(item.id, const ToAction()),
                      child: const Text('行动'),
                    ),
                    ShadButton.secondary(
                      key: const Key('judgePickProject'),
                      onPressed: () => setState(() => _picking = !_picking),
                      child: const Text('项目'),
                    ),
                    ShadButton.outline(
                      key: const Key('judgeToWaiting'),
                      onPressed: () => _classify(item.id, const ToWaiting()),
                      child: const Text('等待'),
                    ),
                    ShadButton.outline(
                      key: const Key('judgeToSomeday'),
                      onPressed: () => _classify(item.id, const ToSomeday()),
                      child: const Text('未来可能会'),
                    ),
                    ShadButton.destructive(
                      key: const Key('judgeToTrash'),
                      onPressed: () => _classify(item.id, const ToTrash()),
                      child: const Text('垃圾箱'),
                    ),
                  ],
                ),
                if (_picking) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in projects)
                        ShadButton.outline(
                          key: Key('judgeProjectOption-${p.id}'),
                          onPressed: () {
                            setState(() => _picking = false);
                            _classify(item.id, ToProjectAction(p.id));
                          },
                          child: Text(p.title),
                        ),
                      ShadButton(
                        key: const Key('judgeNewProject'),
                        onPressed: () {
                          setState(() => _picking = false);
                          _classify(item.id, const ToNewProject());
                        },
                        child: const Text('新建项目'),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  ShadButton.outline(
                    key: const Key('judgeTagsToggle'),
                    leading: const Icon(LucideIcons.tag, size: 16),
                    onPressed: () async {
                      final picked = await showTagPicker(
                        context,
                        db: widget.db,
                        initiallySelected: _selectedTags,
                      );
                      if (picked != null) {
                        setState(() => _selectedTags = picked);
                      }
                    },
                    child: Text(
                      _selectedTags.isEmpty ? '标签' : '标签 · ${_selectedTags.length}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ShadSeparator.horizontal(color: theme.colorScheme.border),
              const SizedBox(height: 12),
              Row(
                children: [
                  ShadButton.ghost(
                    key: const Key('judgeSkip'),
                    onPressed: _advance,
                    child: const Text('跳过'),
                  ),
                  const SizedBox(width: 8),
                  ShadButton.outline(
                    key: const Key('judgeUndo'),
                    onPressed: _undo.isEmpty ? null : _undoLast,
                    child: const Text('撤回上一张'),
                  ),
                ],
              ),
            ],
          ),
        ),
        ],
      );
      },
    );
  }

  /// 模式切换二态按钮（沿 settings_page choice-$key-$value 惯例）。
  Widget _modeChoice({
    required String value,
    required String label,
    required bool selected,
    required VoidCallback onPick,
  }) {
    return selected
        ? ShadButton.secondary(
            key: Key('choice-judgeMode-$value'),
            onPressed: () {},
            child: Text(label),
          )
        : ShadButton.ghost(
            key: Key('choice-judgeMode-$value'),
            onPressed: onPick,
            child: Text(label),
          );
  }
}
