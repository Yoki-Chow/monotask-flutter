import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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

/// 单选列表弹窗（移动到项目 / 批量改日程）：每行一个通栏幽灵按钮。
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
