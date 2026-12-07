import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';

/// 清单视图（actions.md saved-views）：名字 + 范围 + 标签条件命名保存，一键切回。
/// 持久化在 meta 表 `savedViews` 键（JSON 数组）。
class SavedView {
  final String id;
  final String name;

  /// 按标签筛选时的标签 id；为空表示不带标签条件。
  final String? tagID;

  /// 保存时的范围（features/filters.md：视图 = 名字 + 范围 + 标签）：
  /// 'actions' = 行动，'waiting' = 等待中。旧数据（v1 只存 tagID）按行动兜底。
  final String scope;

  const SavedView({
    required this.id,
    required this.name,
    this.tagID,
    this.scope = 'actions',
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'tagID': tagID,
    'scope': scope,
  };

  static SavedView fromJson(Map<String, Object?> json) => SavedView(
    id: json['id']! as String,
    name: json['name']! as String,
    tagID: json['tagID'] as String?,
    scope: json['scope'] as String? ?? 'actions',
  );
}

class SavedViewsStore extends ChangeNotifier {
  SavedViewsStore(this.db);

  final AppDatabase db;
  static const metaKey = 'savedViews';

  List<SavedView> _views = const [];
  List<SavedView> get views => _views;

  Future<void> load() async {
    final raw = await db.metaGet(metaKey);
    _views = raw == null
        ? const []
        : (jsonDecode(raw) as List)
              .map((e) => SavedView.fromJson(e as Map<String, Object?>))
              .toList();
    notifyListeners();
  }

  Future<SavedView> add(
    String name, {
    String? tagID,
    String scope = 'actions',
  }) async {
    final view = SavedView(
      id: 'sv_${appNow().microsecondsSinceEpoch}',
      name: name,
      tagID: tagID,
      scope: scope,
    );
    _views = [..._views, view];
    await _persist();
    return view;
  }

  Future<void> remove(String id) async {
    _views = _views.where((v) => v.id != id).toList();
    await _persist();
  }

  Future<void> _persist() async {
    await db.metaSet(
      metaKey,
      jsonEncode(_views.map((v) => v.toJson()).toList()),
    );
    notifyListeners();
  }
}
