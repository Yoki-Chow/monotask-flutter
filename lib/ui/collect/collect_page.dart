import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';

/// 收集页：收件箱列表 + 收集面板（标题必填、描述可选、草稿跨收起保留）。
/// 常规启动不自动打开面板（collect.md 行为语义）。
class CollectPage extends StatefulWidget {
  final AppDatabase db;

  const CollectPage({super.key, required this.db});

  @override
  State<CollectPage> createState() => _CollectPageState();
}

class _CollectPageState extends State<CollectPage> {
  static const _continuousKey = 'continuousCapture';

  // controllers 挂在 State 上：收起面板只移除面板 widget，草稿仍在。
  final _title = TextEditingController();
  final _note = TextEditingController();
  bool _panelOpen = false;
  bool _continuous = false;

  @override
  void initState() {
    super.initState();
    widget.db.metaGet(_continuousKey).then((v) {
      if (mounted) setState(() => _continuous = v == '1');
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    await widget.db.captureInboxItem(
      title: title,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    if (_continuous) {
      _title.clear();
      _note.clear();
    } else {
      setState(() => _panelOpen = false);
    }
  }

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
              Text('收集', style: theme.textTheme.h2),
              const Spacer(),
              ShadButton.secondary(
                key: const Key('openCapture'),
                leading: const Icon(LucideIcons.plus, size: 16),
                child: const Text('收集一条'),
                onPressed: () => setState(() => _panelOpen = true),
              ),
            ],
          ),
        ),
        if (_panelOpen) _capturePanel(),
        Expanded(child: _inboxList()),
      ],
    );
  }

  Widget _capturePanel() {
    final theme = ShadTheme.of(context);
    final canSubmit = _title.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ShadCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShadInput(
              key: const Key('titleField'),
              controller: _title,
              placeholder: const Text('标题（必填）'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            ShadInput(
              key: const Key('noteField'),
              controller: _note,
              placeholder: const Text('描述（可选）'),
              minLines: 2,
              maxLines: 5,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text('连续收集', style: theme.textTheme.small),
                const SizedBox(width: 8),
                ShadSwitch(
                  key: const Key('continuousSwitch'),
                  value: _continuous,
                  onChanged: (v) {
                    setState(() => _continuous = v);
                    widget.db.metaSet(_continuousKey, v ? '1' : '0');
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Spacer(),
                ShadButton.ghost(
                  key: const Key('collapseCapture'),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onPressed: () => setState(() => _panelOpen = false),
                  child: const Text('收起'),
                ),
                const SizedBox(width: 8),
                ShadButton(
                  key: const Key('submitCapture'),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  onPressed: canSubmit ? _submit : null,
                  child: const Text('提交'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _inboxList() {
    final theme = ShadTheme.of(context);
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchInbox(),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <TaskItem>[];
        if (items.isEmpty) {
          return Center(
            child: Text('收件箱是空的', style: theme.textTheme.muted),
          );
        }
        return ListView.separated(
          key: const Key('inboxList'),
          itemCount: items.length,
          separatorBuilder: (_, _) => ShadSeparator.horizontal(
            color: theme.colorScheme.border,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return Padding(
              key: Key('inbox-item-${item.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: theme.textTheme.list),
                  if (item.note != null)
                    Text(item.note!, style: theme.textTheme.muted),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
