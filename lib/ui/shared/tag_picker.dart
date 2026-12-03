import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';

/// 标签筛选条：全部 + 各标签（全路径记法），供行动 / 项目列表复用（tags.md filtering）。
/// onPick 传 tagID（null = 全部）；组展开（组 ∪ 子标签）由调用方经 TagService 解析。
class TagFilterRow extends StatelessWidget {
  final AppDatabase db;
  final String? selectedTagID;
  final String keyPrefix;
  final void Function(String? tagID) onPick;

  const TagFilterRow({
    super.key,
    required this.db,
    required this.selectedTagID,
    required this.keyPrefix,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Tag>>(
      stream: db.watchTags(),
      builder: (context, snapshot) {
        final tags = snapshot.data ?? const <Tag>[];
        if (tags.isEmpty) return const SizedBox.shrink();
        final byId = {for (final t in tags) t.id: t};
        return Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            _chip(
              context,
              key: Key('$keyPrefix-all'),
              label: '全部',
              selected: selectedTagID == null,
              onTap: () => onPick(null),
            ),
            for (final t in tags)
              _chip(
                context,
                key: Key('$keyPrefix-${t.id}'),
                label: tagDisplayPath(t, byId),
                selected: selectedTagID == t.id,
                onTap: () => onPick(t.id),
              ),
          ],
        );
      },
    );
  }

  Widget _chip(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return selected
        ? ShadButton.secondary(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: () {},
            child: Text(label),
          )
        : ShadButton.ghost(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: onTap,
            child: Text(label),
          );
  }
}

/// #组/标签 展示记法：组内子标签拼父名，未分组与孤儿只写名（tags.md）。
String tagDisplayPath(Tag tag, Map<String, Tag> byId) {
  final parent = tag.parentID == null ? null : byId[tag.parentID!];
  if (parent == null) return '#${tag.name}';
  return '#${parent.name}/${tag.name}';
}

/// 标签选择弹窗：模糊搜索 + 多选（tags.md 判断卡片 / 编辑页共用）。
/// 返回确认后的 tagID 集合；取消返回 null。
Future<Set<String>?> showTagPicker(
  BuildContext context, {
  required AppDatabase db,
  Set<String> initiallySelected = const {},
}) {
  return showShadDialog<Set<String>>(
    context: context,
    builder: (context) => _TagPickerDialog(
      db: db,
      initiallySelected: initiallySelected,
    ),
  );
}

class _TagPickerDialog extends StatefulWidget {
  final AppDatabase db;
  final Set<String> initiallySelected;

  const _TagPickerDialog({required this.db, required this.initiallySelected});

  @override
  State<_TagPickerDialog> createState() => _TagPickerDialogState();
}

class _TagPickerDialogState extends State<_TagPickerDialog> {
  String _query = '';
  late final Set<String> _selected = {...widget.initiallySelected};

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadDialog(
      title: const Text('选择标签'),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ShadButton(
          key: const Key('tagPickerConfirm'),
          onPressed: () => Navigator.of(context).pop(_selected),
          child: const Text('确定'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShadInput(
            key: const Key('tagPickerSearch'),
            placeholder: const Text('搜索标签'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 8),
          if (_selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final id in _selected)
                    FutureBuilder<Tag?>(
                      future: widget.db.tagById(id),
                      builder: (context, snap) {
                        final tag = snap.data;
                        return ShadBadge.secondary(
                          key: Key('pickedTag-$id'),
                          child: Text(tag == null ? '?' : '#${tag.name}'),
                        );
                      },
                    ),
                ],
              ),
            ),
          SizedBox(
            height: 240,
            width: 360,
            child: StreamBuilder<List<Tag>>(
              stream: widget.db.watchTags(),
              builder: (context, snapshot) {
                final tags = snapshot.data ?? const <Tag>[];
                final byId = {for (final t in tags) t.id: t};
                final q = _query.trim().toLowerCase();
                final visible = tags
                    .where(
                      (t) => tagDisplayPath(t, byId).toLowerCase().contains(q),
                    )
                    .toList();
                if (visible.isEmpty) {
                  return Center(
                    child: Text('没有匹配的标签', style: theme.textTheme.muted),
                  );
                }
                return ListView(
                  // 底部留白让最后一行完整显示（audit B3：对话框最后一行被切一半）。
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (final t in visible)
                      _selected.contains(t.id)
                          ? ShadButton.secondary(
                              key: Key('tagOption-${t.id}'),
                              onPressed: () =>
                                  setState(() => _selected.remove(t.id)),
                              child: Text(
                                tagDisplayPath(t, byId),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            )
                          : ShadButton.ghost(
                              key: Key('tagOption-${t.id}'),
                              onPressed: () =>
                                  setState(() => _selected.add(t.id)),
                              child: Text(
                                tagDisplayPath(t, byId),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
