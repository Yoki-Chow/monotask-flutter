import 'package:flutter/material.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Text('收集', style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              FilledButton.tonalIcon(
                key: const Key('openCapture'),
                onPressed: () => setState(() => _panelOpen = true),
                icon: const Icon(Icons.add),
                label: const Text('收集一条'),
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
    final canSubmit = _title.text.trim().isNotEmpty;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('titleField'),
              controller: _title,
              decoration: const InputDecoration(
                labelText: '标题（必填）',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('noteField'),
              controller: _note,
              decoration: const InputDecoration(
                labelText: '描述（可选）',
                border: OutlineInputBorder(),
              ),
              minLines: 2,
              maxLines: 5,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    key: const Key('continuousSwitch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('连续收集'),
                    value: _continuous,
                    onChanged: (v) {
                      setState(() => _continuous = v);
                      widget.db.metaSet(_continuousKey, v ? '1' : '0');
                    },
                  ),
                ),
                TextButton(
                  key: const Key('collapseCapture'),
                  onPressed: () => setState(() => _panelOpen = false),
                  child: const Text('收起'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('submitCapture'),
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
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchInbox(),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <TaskItem>[];
        if (items.isEmpty) {
          return const Center(child: Text('收件箱是空的'));
        }
        return ListView.builder(
          key: const Key('inboxList'),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return ListTile(
              key: Key('inbox-item-${item.id}'),
              title: Text(item.title),
              subtitle: item.note == null ? null : Text(item.note!),
            );
          },
        );
      },
    );
  }
}
