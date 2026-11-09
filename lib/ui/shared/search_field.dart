import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';

/// 全局与局部搜索共用的搜索输入框（search.md 组件统一）。
/// 行为一致性由 [matchesQuery] 保证：标题 + 正文、大小写不敏感。
class SearchField extends StatelessWidget {
  final String placeholder;
  final ValueChanged<String> onChanged;

  const SearchField({
    super.key,
    required this.placeholder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ShadInput(
      placeholder: Text(placeholder),
      onChanged: onChanged,
    );
  }
}

/// 搜索匹配规则（search.md / archive.md）：标题 + 正文，大小写不敏感。
bool matchesQuery(TaskItem item, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return item.title.toLowerCase().contains(q) ||
      (item.note ?? '').toLowerCase().contains(q);
}
