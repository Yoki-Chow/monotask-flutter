import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/item_tile.dart';
import '../shared/tag_picker.dart';

/// 行动页：行动/等待中分段 + 完成即出列 + 标签筛选 + 全局搜索入口（actions.md / search.md）。
class ActionsPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const ActionsPage({super.key, required this.db, required this.onOpenDetail});

  @override
  State<ActionsPage> createState() => _ActionsPageState();
}

class _ActionsPageState extends State<ActionsPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  bool _waiting = false;
  String _query = '';

  /// 标签筛选（tags.md filtering）：选中标签 + 组展开结果（组 ∪ 子标签）。
  String? _tagFilterID;
  Set<String>? _resolvedTagIDs;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Text('行动', style: theme.textTheme.h3),
              const Spacer(),
              SizedBox(
                width: 150,
                child: ShadInput(
                  key: const Key('globalSearch'),
                  placeholder: const Text('搜索全部'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ],
          ),
        ),
        if (_query.trim().isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _segment('行动', !_waiting),
                const SizedBox(width: 4),
                _segment('等待中', _waiting),
              ],
            ),
          ),
        if (_query.trim().isEmpty && !_waiting)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TagFilterRow(
              db: widget.db,
              keyPrefix: 'tagFilter',
              selectedTagID: _tagFilterID,
              onPick: (id) async {
                if (id == null) {
                  setState(() {
                    _tagFilterID = null;
                    _resolvedTagIDs = null;
                  });
                  return;
                }
                final resolved = await TagService(widget.db).filterTagIDs(id);
                setState(() {
                  _tagFilterID = id;
                  _resolvedTagIDs = resolved;
                });
              },
            ),
          ),
        Expanded(
          child: _query.trim().isEmpty ? _boxList() : _searchResults(),
        ),
      ],
    );
  }

  Widget _segment(String label, bool active) {
    return active
        ? ShadButton.secondary(
            onPressed: () => setState(() => _waiting = label == '等待中'),
            child: Text(label),
          )
        : ShadButton.ghost(
            onPressed: () => setState(() => _waiting = label == '等待中'),
            child: Text(label),
          );
  }

  Widget _boxList() {
    final stream = _waiting
        ? widget.db.watchWaiting()
        : (_resolvedTagIDs == null
              ? widget.db.watchActions()
              : widget.db.watchActionsTagged(_resolvedTagIDs!));
    return StreamBuilder<List<TaskItem>>(
      stream: stream,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <TaskItem>[];
        if (items.isEmpty) {
          return _empty(_waiting ? '等待中是空的' : '行动列表是空的');
        }
        return ListView.separated(
          key: Key(_waiting ? 'waitingList' : 'actionList'),
          itemCount: items.length,
          separatorBuilder: (_, _) => ShadSeparator.horizontal(
            color: ShadTheme.of(context).colorScheme.border,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return ItemTile(
              item: item,
              showKind: _waiting,
              onTap: () => widget.onOpenDetail(item.id),
              onComplete:
                  _waiting ? null : () => _completeWithArchivePolicy(item.id),
            );
          },
        );
      },
    );
  }

  /// 完成后按设置的归档方式处理：自动归档（默认）completed 直达 archived，
  /// 循环旧实例完成即 archived 不受设置影响（actions.md 唯一例外）。
  Future<void> _completeWithArchivePolicy(String id) async {
    final done = await _ts.complete(id);
    final mode = await widget.db.metaGet('archiveMode');
    if (done.status == Status.completed && mode != 'manual') {
      await _ts.archive(id);
    }
  }

  Widget _searchResults() {
    return FutureBuilder<List<TaskItem>>(
      future: widget.db.searchItems(_query.trim()),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <TaskItem>[];
        if (items.isEmpty) {
          return _empty('没有匹配「${_query.trim()}」的结果');
        }
        return ListView.separated(
          key: const Key('searchResults'),
          itemCount: items.length,
          separatorBuilder: (_, _) => ShadSeparator.horizontal(
            color: ShadTheme.of(context).colorScheme.border,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return ItemTile(
              item: item,
              showKind: true,
              onTap: () => widget.onOpenDetail(item.id),
            );
          },
        );
      },
    );
  }

  Widget _empty(String text) {
    return Center(
      child: Text(text, style: ShadTheme.of(context).textTheme.muted),
    );
  }
}
