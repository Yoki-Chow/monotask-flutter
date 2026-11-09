import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/tag_picker.dart';

/// 判断卡组（judge.md）：逐张过卡五选归类，确认即落库。
/// 队列是进入判断时的快照，判断中新收集不插队，退出后可见。
/// 默认顺序 = 收件箱列表序（新收集在前，LIFO）；跳过只移指针不改状态。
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
  List<TaskItem> _projects = const [];
  bool _picking = false;

  /// 当前卡已选标签：仅归类到行动 / 项目子行动时落库；
  /// 跳过与非行动目标不保留（tags.md）。
  Set<String> _selectedTags = {};

  @override
  void initState() {
    super.initState();
    widget.db.watchProjects().first.then((projects) {
      if (mounted) setState(() => _projects = projects);
    });
  }

  void _advance() {
    setState(() => _selectedTags = {});
    if (_index + 1 >= widget.queue.length) {
      widget.onDone();
    } else {
      setState(() => _index++);
    }
  }

  Future<void> _classify(String id, ClassifyTarget target) async {
    await _ts.classify(id, target);
    if (_selectedTags.isNotEmpty &&
        (target is ToAction || target is ToProjectAction)) {
      await _tags.attachTags(id, _selectedTags.toList());
    }
    _undo.add(id);
    _advance();
  }

  Future<void> _undoLast() async {
    if (_undo.isEmpty) return;
    final id = _undo.removeLast();
    await _ts.toInbox(id);
    setState(() => _index--);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    if (_index >= widget.queue.length) {
      return Center(child: Text('收件箱已清空', style: theme.textTheme.muted));
    }
    final item = widget.queue[_index];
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
        const SizedBox(height: 16),
        ShadCard(
          key: const Key('judgeCard'),
          title: Text(item.title, style: theme.textTheme.h3),
          description: item.note == null || item.note!.isEmpty
              ? null
              : Text(item.note!, style: theme.textTheme.muted),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                if (_projects.isEmpty)
                  Text('还没有项目，先去项目页创建。', style: theme.textTheme.muted)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in _projects)
                        ShadButton.outline(
                          key: Key('judgeProjectOption-${p.id}'),
                          onPressed: () {
                            setState(() => _picking = false);
                            _classify(item.id, ToProjectAction(p.id));
                          },
                          child: Text(p.title),
                        ),
                    ],
                  ),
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
  }
}
