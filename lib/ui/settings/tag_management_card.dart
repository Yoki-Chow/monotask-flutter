import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/tag_service.dart';
import '../shared/controls.dart';
import '../tokens.dart';

/// 标签管理卡（tags.md UI-TAG-3：分类页内一张卡）。
class TagManagementCard extends StatefulWidget {
  final AppDatabase db;

  const TagManagementCard({super.key, required this.db});

  @override
  State<TagManagementCard> createState() => _TagManagementCardState();
}

class _TagManagementCardState extends State<TagManagementCard> {
  late final TagService _tags = TagService(widget.db);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      padding: const EdgeInsets.all(AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppTokens.space2,
            runSpacing: AppTokens.space2,
            children: [
              TopBarButton(
                keyName: 'newTagGroup',
                label: '新建组',
                onTap: () => _promptCreate(
                  title: '新建标签组',
                  onConfirm: (name) =>
                      _tags.createTag(name: name, isGroup: true),
                ),
              ),
              TopBarButton(
                keyName: 'newTag',
                label: '新建标签',
                onTap: () => _promptCreate(
                  title: '新建标签',
                  onConfirm: (name) => _tags.createTag(name: name),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space2),
          StreamBuilder<List<Tag>>(
            stream: widget.db.watchTags(),
            builder: (context, snap) {
              final tags = snap.data ?? const <Tag>[];
              if (tags.isEmpty) {
                return Text(
                  '还没有标签。',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.custom['textFaint'],
                  ),
                );
              }
              final groups = tags.where((t) => t.isGroup).toList();
              final childrenOf = <String, List<Tag>>{};
              for (final t in tags) {
                if (!t.isGroup && t.parentID != null) {
                  childrenOf.putIfAbsent(t.parentID!, () => []).add(t);
                }
              }
              final ungrouped = tags
                  .where((t) => !t.isGroup && t.parentID == null)
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final g in groups) ...[
                    _tagRow(g, isGroup: true),
                    for (final child in childrenOf[g.id] ?? const <Tag>[])
                      Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: _tagRow(child),
                      ),
                  ],
                  for (final t in ungrouped) _tagRow(t),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tagRow(Tag tag, {bool isGroup = false}) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      key: Key('tagRow-${tag.id}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '#${tag.name}',
              // UI-TAG-3：组行加粗。
              style: theme.textTheme.small.copyWith(
                color: isGroup
                    ? colors.foreground
                    : colors.mutedForeground,
                fontWeight: isGroup ? FontWeight.w700 : null,
              ),
            ),
          ),
          if (isGroup)
            TopBarButton(
              keyName: 'addChildTag-${tag.id}',
              label: '加子标签',
              onTap: () => _promptCreate(
                title: '在 #${tag.name} 下新建标签',
                onConfirm: (name) =>
                    _tags.createTag(name: name, parentID: tag.id),
              ),
            ),
          TopBarButton(
            keyName: 'renameTag-${tag.id}',
            label: '重命名',
            onTap: () => _promptCreate(
              title: '重命名标签',
              initial: tag.name,
              onConfirm: (name) => _tags.renameTag(tag.id, name),
            ),
          ),
          const SizedBox(width: AppTokens.space2),
          TopBarButton(
            keyName: 'deleteTag-${tag.id}',
            label: '删除',
            onTap: () => _tags.deleteTag(tag.id),
          ),
        ],
      ),
    );
  }

  Future<void> _promptCreate({
    required String title,
    required Future<Object?> Function(String name) onConfirm,
    String? initial,
  }) async {
    final controller = TextEditingController(text: initial ?? '');
    final result = await showShadDialog<String>(
      context: context,
      builder: (context) => ShadDialog(
        title: Text(title),
        actions: [
          ShadButton.ghost(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          ShadButton(
            key: const Key('promptConfirm'),
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('确定'),
          ),
        ],
        child: ShadInput(
          key: const Key('promptInput'),
          controller: controller,
          autofocus: true,
        ),
      ),
    );
    final name = result?.trim() ?? '';
    if (name.isEmpty) return;
    await onConfirm(name);
    if (mounted) setState(() {});
  }
}
