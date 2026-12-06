import 'dart:io';

import '../db/app_database.dart';
import 'app_clock.dart';

/// Markdown 导出（settings.md export / tags.md export-tags）：
/// 一条目一文件，frontmatter 含 title/kind/status/tags（全路径记法）/时间戳，
/// 正文 = note。范围 = 全部非垃圾箱条目；已删标签（tombstone）不导出。
class MarkdownExporter {
  final AppDatabase db;

  MarkdownExporter(this.db);

  static String _yaml(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  static String _dayKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  static String _fileName(TaskItem item) {
    final cleaned = item.title
        .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${cleaned.isEmpty ? 'untitled' : cleaned}-${item.id.substring(0, 8)}.md';
  }

  String _iso(int millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis).toIso8601String();

  Future<int> exportTo(Directory dir) async {
    final items = await db.searchItems('');
    final allTags = await db.allTags();
    final byId = {for (final t in allTags) t.id: t};
    var count = 0;
    for (final item in items) {
      final tags = await db.tagsForItem(item.id);
      final tagPaths = [
        for (final t in tags)
          t.parentID == null || byId[t.parentID!] == null
              ? t.name
              : '${byId[t.parentID!]!.name}/${t.name}',
      ]..sort();
      final buf = StringBuffer()
        ..writeln('---')
        ..writeln('title: ${_yaml(item.title)}')
        ..writeln('kind: ${item.kind.name}')
        ..writeln('status: ${item.status.name}');
      if (tagPaths.isNotEmpty) {
        buf.writeln('tags: [${tagPaths.map(_yaml).join(', ')}]');
      }
      if (item.scheduledAt != null) {
        buf.writeln('scheduledAt: ${_iso(item.scheduledAt!)}');
      }
      buf
        ..writeln('updatedAt: ${_iso(item.updatedAt)}')
        ..writeln('---');
      if (item.note != null && item.note!.isNotEmpty) {
        buf
          ..writeln()
          ..writeln(item.note);
      }
      await File('${dir.path}${Platform.pathSeparator}${_fileName(item)}')
          .writeAsString(buf.toString(), flush: true);
      count++;
    }
    return count;
  }

  /// 每日首次启动自动导出（settings.md：默认开、当日只跑一次）。
  /// 返回本次导出条目数；开关关 / 未配置目录 / 今日已导出 → 0。
  Future<int> autoExportIfDue() async {
    if (await db.metaGet('autoExport') == '0') return 0;
    final dirPath = await db.metaGet('exportDir');
    if (dirPath == null || dirPath.isEmpty) return 0;
    final dir = Directory(dirPath);
    if (!await dir.exists()) return 0;
    if (await db.metaGet('lastExportDay') == _dayKey(appNow())) {
      return 0;
    }
    return _exportAndStamp(dir);
  }

  /// 手动立即导出：同样更新 lastExportDay / lastExportAt。
  Future<int> exportNow(Directory dir) => _exportAndStamp(dir);

  Future<int> _exportAndStamp(Directory dir) async {
    final n = await exportTo(dir);
    final now = appNow();
    await db.metaSet('lastExportDay', _dayKey(now));
    await db.metaSet('lastExportAt', now.millisecondsSinceEpoch.toString());
    return n;
  }
}
