import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../tokens.dart';
import 'controls.dart';

/// #组/标签 展示记法：组内子标签拼父名，未分组与孤儿只写名（tags.md）。
String tagDisplayPath(Tag tag, Map<String, Tag> byId) {
  final parent = tag.parentID == null ? null : byId[tag.parentID!];
  if (parent == null) return '#${tag.name}';
  return '#${parent.name}/${tag.name}';
}

/// 标签筛选下拉（UI-FLT-1）：「全部」tab +「标签」tab（筛选中「标签 ×1」）+
/// popover 面板（宽 240，两级分组：组 `#名` 加粗、子标签缩进，空时「暂无标签」；
/// 选中项高亮为次级样式）。行动页（前缀 tagFilter）与项目页（前缀 projTagFilter）
/// 共用同一控件，不用 chip 行（UI-PRJ-2）。
class TagFilterDropdown extends StatefulWidget {
  final AppDatabase db;
  final String? selectedTagID;
  final String keyPrefix;
  final void Function(String? tagID) onPick;

  const TagFilterDropdown({
    super.key,
    required this.db,
    required this.selectedTagID,
    required this.keyPrefix,
    required this.onPick,
  });

  @override
  State<TagFilterDropdown> createState() => _TagFilterDropdownState();
}

class _TagFilterDropdownState extends State<TagFilterDropdown> {
  final _menu = ShadPopoverController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.selectedTagID != null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusTab(
          label: '全部',
          selected: !filtered,
          keyName: '${widget.keyPrefix}-all',
          onTap: () => widget.onPick(null),
        ),
        const SizedBox(width: AppTokens.space2),
        ShadPopover(
          controller: _menu,
          popover: (_) => _menuPanel(),
          child: StatusTab(
            label: filtered ? '标签 ×1' : '标签',
            selected: filtered,
            dropdown: true,
            icon: LucideIcons.tag,
            keyName: widget.keyPrefix,
            onTap: _menu.toggle,
          ),
        ),
      ],
    );
  }

  /// 下拉面板（两级分组随 watchTags 展开；无设计稿，沿用 popover 默认样式）。
  /// 面板自身拿焦点（autofocus 在 portal 挂树时生效；ShadPopover 内部的
  /// requestFocus 发生在 portal 挂树前，是空操作），Esc 退当前层
  ///（design-system「Esc 退当前层」）：不然 Esc 落到壳层，收的是详情面板。
  Widget _menuPanel() {
    final theme = ShadTheme.of(context);
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          _menu.hide();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SizedBox(
        key: Key('${widget.keyPrefix}Menu'),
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
                    rows.add(
                      _tagOption(child, label: child.name, indent: true),
                    );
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
      ),
    );
  }

  /// 面板行：选中项高亮为次级样式（UI-FLT-1），未选为 ghost；点选后收起面板
  ///（与旧行为一致，浮层 barrier 会吞掉下一次 tab 点击）。
  Widget _tagOption(
    Tag tag, {
    required String label,
    bool bold = false,
    bool indent = false,
  }) {
    final theme = ShadTheme.of(context);
    final selected = widget.selectedTagID == tag.id;
    final child = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.small.copyWith(
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      ),
    );
    if (selected) {
      return ShadButton.secondary(
        key: Key('${widget.keyPrefix}-${tag.id}'),
        height: 28,
        expands: true,
        mainAxisAlignment: MainAxisAlignment.start,
        padding: EdgeInsets.only(left: indent ? 28 : AppTokens.space3),
        onPressed: () {
          _menu.hide();
          widget.onPick(null);
        },
        child: child,
      );
    }
    return ShadButton.ghost(
      key: Key('${widget.keyPrefix}-${tag.id}'),
      height: 28,
      expands: true,
      mainAxisAlignment: MainAxisAlignment.start,
      padding: EdgeInsets.only(left: indent ? 28 : AppTokens.space3),
      onPressed: () {
        _menu.hide();
        widget.onPick(tag.id);
      },
      child: child,
    );
  }
}

/// 标签筛选条（旧 chip 行）：全部 + 各标签（全路径记法）。项目页已改用
/// [TagFilterDropdown]（UI-PRJ-2），搜索页仍用 chip 行（searchTagFilter）。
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

/// 标签选择弹窗：模糊搜索 + 多选（tags.md 判断卡片 / 编辑页共用）。
/// 返回确认后的 tagID 集合；取消返回 null。
Future<Set<String>?> showTagPicker(
  BuildContext context, {
  required AppDatabase db,
  Set<String> initiallySelected = const {},
}) {
  return showShadDialog<Set<String>>(
    context: context,
    builder: (context) =>
        _TagPickerDialog(db: db, initiallySelected: initiallySelected),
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
                        // UI-TAG-1：已选 badge 点按即移除（再点列表行也可取消）。
                        return GestureDetector(
                          onTap: () => setState(() => _selected.remove(id)),
                          child: ShadBadge.secondary(
                            key: Key('pickedTag-$id'),
                            child: Text(tag == null ? '?' : '#${tag.name}'),
                          ),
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
                return ListView.builder(
                  // 底部留白让最后一行完整显示（audit B3：对话框最后一行被切一半）。
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final t = visible[index];
                    return _selected.contains(t.id)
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
                          );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
