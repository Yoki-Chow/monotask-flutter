import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 删除确认对话框（UI-SHELL-15，全局共用）：标题 + 说明 +「取消」+ 确认键；
/// 确认键 danger 底白字，文案随操作（「移到回收站」）。Esc 与「取消」关闭，
/// 默认焦点在「取消」。用户发起的删除都先出它（判断「垃圾箱」、详情面板
/// 「移到回收站」、多选「删除所选」），系统回滚路径不出。
/// 对话框在根 Navigator 的 overlay 里，不在壳层焦点链上，Esc 在这里自己拦。
/// 确认返回 true；取消 / Esc / 点屏障返回 false（不写库）。
Future<bool> confirmTrash(
  BuildContext context, {
  required String title,
  required String description,
  String confirmLabel = '移到回收站',
  String keyName = 'confirmTrash',
}) {
  return showShadDialog<bool>(
    context: context,
    builder: (context) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(false),
      },
      child: ShadDialog(
        title: Text(title),
        description: Text(description),
        actions: [
          ShadButton.ghost(
            key: Key('$keyName-cancel'),
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          ShadButton.destructive(
            key: Key('$keyName-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  ).then((v) => v ?? false);
}

/// 单行文本输入弹窗（新建行动 / 保存清单视图共用）。确定时去首尾空白，
/// 空串视为取消；返回 null。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String confirmLabel = '确定',
  String keyName = 'prompt',
}) {
  return showShadDialog<String>(
    context: context,
    builder: (context) => _PromptDialog(
      title: title,
      confirmLabel: confirmLabel,
      keyName: keyName,
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String keyName;

  const _PromptDialog({
    required this.title,
    required this.confirmLabel,
    required this.keyName,
  });

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    Navigator.of(context).pop(text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    return ShadDialog(
      title: Text(widget.title),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ShadButton(
          key: Key('${widget.keyName}-confirm'),
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
      child: ShadInput(
        key: Key('${widget.keyName}-input'),
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

/// 单选列表弹窗（移动到项目 / 批量改日程 / 详情面板项目选择器）：每行一个通栏幽灵按钮。
/// 返回所选值；取消返回 null。
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<(T value, String label)> options,
  String keyName = 'pick',
}) {
  return showShadDialog<T>(
    context: context,
    builder: (context) => ShadDialog(
      title: Text(title),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (value, label) in options)
              ShadButton.ghost(
                key: Key('$keyName-option-${value ?? 'none'}'),
                expands: true,
                mainAxisAlignment: MainAxisAlignment.start,
                onPressed: () => Navigator.of(context).pop(value),
                child: Text(label),
              ),
          ],
        ),
      ),
    ),
  );
}

/// 循环天数弹窗（UI-ACT-18 详情面板循环行「更改」）：天数输入（正整数）+「保存」+「取消」。
/// 条目没有日程时顶部提示「循环需要先设日程」，「保存」禁用（UX-ACT-7 scheduledAt 必填）。
/// 确认返回天数；取消返回 null。
Future<int?> promptRecurrenceDays(
  BuildContext context, {
  required int? currentDays,
  required bool hasSchedule,
  String keyName = 'recurrence',
}) {
  return showShadDialog<int>(
    context: context,
    builder: (context) => _RecurrenceDialog(
      currentDays: currentDays,
      hasSchedule: hasSchedule,
      keyName: keyName,
    ),
  );
}

class _RecurrenceDialog extends StatefulWidget {
  final int? currentDays;
  final bool hasSchedule;
  final String keyName;

  const _RecurrenceDialog({
    required this.currentDays,
    required this.hasSchedule,
    required this.keyName,
  });

  @override
  State<_RecurrenceDialog> createState() => _RecurrenceDialogState();
}

class _RecurrenceDialogState extends State<_RecurrenceDialog> {
  late final _controller = TextEditingController(
    text: widget.currentDays?.toString() ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _days {
    final value = int.tryParse(_controller.text.trim());
    return value == null || value < 1 ? null : value;
  }

  bool get _canSave => widget.hasSchedule && _days != null;

  void _submit() {
    final days = _days;
    if (days == null) return;
    Navigator.of(context).pop(days);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadDialog(
      title: const Text('更改循环'),
      actions: [
        ShadButton.ghost(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ShadButton(
          key: Key('${widget.keyName}-confirm'),
          onPressed: _canSave ? _submit : null,
          child: const Text('保存'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.hasSchedule)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('循环需要先设日程', style: theme.textTheme.muted),
            ),
          ShadInput(
            key: Key('${widget.keyName}-input'),
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}
