import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/markdown_exporter.dart';
import '../../domain/tag_service.dart';
import '../shared/controls.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 设置页（06-设置 方案 B / settings.md）：单列分区（外观 / 收集 / 回顾与归档 /
/// 数据与导出 / 通用 + 标签管理），行 = 标签左、控件右。写入失败（p01 保存失败）
/// 右下角错误 toast +「修改暂存在内存中」+ 重试；重试成功后落库并撤 toast。
/// 回顾提醒的「送达」阻塞在 Windows 通知通道（见 DECISIONS.md），本期只落开关。
class SettingsPage extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 目录选择注入点：widget 测试传临时目录，生产走 file_picker。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点：widget 测试注入同步写盘的假件
  /// （FakeAsync 下真实文件 IO 永不完成），生产走 MarkdownExporter。
  final Future<int> Function(Directory dir)? runExport;

  /// 设置写入注入点：测试注入可失败的假件（06 p01 保存失败态），
  /// 生产走 db.metaSet。
  final Future<void> Function(String key, String value)? writeMeta;

  const SettingsPage({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    this.writeMeta,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _FailedSave {
  final String key;
  final String value;
  const _FailedSave(this.key, this.value);
}

class _SettingsPageState extends State<SettingsPage> {
  late final TagService _tags = TagService(widget.db);
  _FailedSave? _failed;

  Future<String?> _defaultPicker() => FilePicker.getDirectoryPath();

  /// 设置写入单点：成功清掉失败标记，失败把待写值暂存内存并出错误 toast。
  Future<void> _saveMeta(String key, String value) async {
    try {
      final write = widget.writeMeta ?? (k, v) => widget.db.metaSet(k, v);
      await write(key, value);
      if (mounted) setState(() => _failed = null);
    } catch (_) {
      if (mounted) setState(() => _failed = _FailedSave(key, value));
    }
  }

  Future<void> _retryFailed() async {
    final failed = _failed;
    if (failed == null) return;
    await _saveMeta(failed.key, failed.value);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.pagePaddingHorizontal,
        AppTokens.pagePaddingTop,
        AppTokens.pagePaddingHorizontal,
        0,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              key: const Key('settingsScroll'),
              padding: const EdgeInsets.only(bottom: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(title: '设置'),
                  const SizedBox(height: AppTokens.space3),
                  _section('外观', [
                    _choiceRow(
                      key: 'themeMode',
                      options: const [
                        ('system', '跟随系统'),
                        ('light', '浅色'),
                        ('dark', '深色'),
                      ],
                      selected: switch (widget.themeMode.value) {
                        ThemeMode.light => 'light',
                        ThemeMode.dark => 'dark',
                        _ => 'system',
                      },
                      onPick: (v) async {
                        widget.themeMode.value = switch (v) {
                          'light' => ThemeMode.light,
                          'dark' => ThemeMode.dark,
                          _ => ThemeMode.system,
                        };
                        await _saveMeta('themeMode', v);
                      },
                    ),
                  ]),
                  _section('收集', [
                    _metaSwitch(
                      metaKey: 'continuousCapture',
                      label: '连续收集',
                      hint: '开启后提交不收起面板，清空字段继续录入',
                    ),
                    _metaSwitch(
                      metaKey: 'reliefExit',
                      label: '收件箱减压出口',
                      hint: '默认关；开启后收件箱可一键推迟整理',
                    ),
                  ]),
                  _section('回顾与归档', [
                    _choiceRow(
                      key: 'reviewCycleDays',
                      options: const [
                        ('1', '每天'),
                        ('3', '每 3 天'),
                        ('7', '每周'),
                        ('30', '每月'),
                      ],
                      selected: '7',
                      asyncSelected: true,
                      onPick: (v) => _saveMeta('reviewCycleDays', v),
                    ),
                    _metaSwitch(
                      metaKey: 'reviewNotify',
                      label: '到期提醒通知（每日 9:00）',
                      hint: '送达待 Windows 通知通道决策，随回顾模块落地（DECISIONS.md）',
                    ),
                    _choiceRow(
                      key: 'archiveMode',
                      options: const [('auto', '完成即自动归档'), ('manual', '手动归档')],
                      selected: 'auto',
                      asyncSelected: true,
                      onPick: (v) => _saveMeta('archiveMode', v),
                    ),
                    _choiceRow(
                      key: 'trashCycleDays',
                      options: const [
                        ('7', '7 天'),
                        ('30', '30 天'),
                        ('90', '90 天'),
                        ('0', '永不'),
                      ],
                      selected: '30',
                      asyncSelected: true,
                      onPick: (v) async {
                        await _saveMeta('trashCycleDays', v);
                        await widget.db.purgeExpiredTrash(int.parse(v));
                      },
                    ),
                  ]),
                  _section('数据与导出', [
                    _exportDirRow(),
                    _invertedMetaSwitch(
                      metaKey: 'autoExport',
                      label: '每日首次启动自动导出',
                      hint: '默认开；当日已导出或未选目录则跳过',
                    ),
                    _lastExportLine(),
                  ]),
                  _section('通用', [
                    _plainRow('版本', '0.9.0'),
                    FutureBuilder<String?>(
                      future: widget.db.metaGet('deviceId'),
                      builder: (context, snap) {
                        return _plainRow('设备 ID', snap.data ?? '…');
                      },
                    ),
                  ]),
                  _tagSection(),
                ],
              ),
            ),
          ),
          if (_failed != null)
            Positioned(
              right: 0,
              bottom: AppTokens.space4,
              child: AppToast(
                keyName: 'settingsSaveFailed',
                title: '设置保存失败 · 配置文件被占用',
                description: '修改暂存在内存中',
                onRetry: _retryFailed,
                onClose: () => setState(() => _failed = null),
              ),
            ),
        ],
      ),
    );
  }

  /// 分区（06 p00 318,180 300x22）：小标题在卡外，卡内是行集合。
  Widget _section(String title, List<Widget> rows) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.custom['captionStrong']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(height: AppTokens.space2),
          Container(
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusOverlay),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rows,
            ),
          ),
        ],
      ),
    );
  }

  /// 行（06 p00 318,210 300x44）：标签左、控件右。
  Widget _row(String label, Widget control, {String? hint, Key? rowKey}) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: rowKey,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.small.copyWith(
                    color: colors.foreground,
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppTokens.space4),
          control,
        ],
      ),
    );
  }

  Widget _plainRow(String label, String value) {
    final theme = ShadTheme.of(context);
    return _row(label, Text(value, style: theme.textTheme.small.copyWith(
      color: theme.colorScheme.mutedForeground,
    )));
  }

  Widget _choiceRow({
    required String key,
    required List<(String, String)> options,
    required String selected,
    bool asyncSelected = false,
    required Future<void> Function(String) onPick,
  }) {
    Widget build(String selectedValue) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options) ...[
            if (value != options.first.$1) const SizedBox(width: AppTokens.space2),
            TopBarButton(
              keyName: 'choice-$key-$value',
              label: label,
              style: value == selectedValue
                  ? TopBarButtonStyle.soft
                  : TopBarButtonStyle.outline,
              onTap: value == selectedValue ? null : () => onPick(value),
            ),
          ],
        ],
      );
    }

    if (!asyncSelected) return build(selected);
    return FutureBuilder<String?>(
      future: widget.db.metaGet(key),
      builder: (context, snap) => build(snap.data ?? selected),
    );
  }

  Widget _metaSwitch({
    required String metaKey,
    required String label,
    required String hint,
  }) {
    return FutureBuilder<String?>(
      future: widget.db.metaGet(metaKey),
      builder: (context, snap) {
        final value = snap.data == '1';
        return _row(
          label,
          ShadSwitch(
            key: Key('settings-$metaKey'),
            value: value,
            onChanged: (v) => _saveMeta(metaKey, v ? '1' : '0'),
          ),
          hint: hint,
        );
      },
    );
  }

  /// 默认开的开关（settings.md autoExport）：meta 为 '0' 才算关。
  Widget _invertedMetaSwitch({
    required String metaKey,
    required String label,
    required String hint,
  }) {
    return FutureBuilder<String?>(
      future: widget.db.metaGet(metaKey),
      builder: (context, snap) {
        final value = snap.data != '0';
        return _row(
          label,
          ShadSwitch(
            key: Key('settings-$metaKey'),
            value: value,
            onChanged: (v) => _saveMeta(metaKey, v ? '1' : '0'),
          ),
          hint: hint,
        );
      },
    );
  }

  // —— 数据与导出（settings.md export）——

  Widget _exportDirRow() {
    final theme = ShadTheme.of(context);
    return FutureBuilder<String?>(
      future: widget.db.metaGet('exportDir'),
      builder: (context, snap) {
        return _row(
          '导出目录',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                key: const Key('exportDirPath'),
                snap.data?.isNotEmpty ?? false ? snap.data! : '未选择',
                style: theme.textTheme.small.copyWith(
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              TopBarButton(
                keyName: 'pickExportDir',
                label: '选择目录',
                onTap: () async {
                  final picker = widget.pickDirectory ?? _defaultPicker;
                  final path = await picker();
                  if (path == null || path.isEmpty) return;
                  await _saveMeta('exportDir', path);
                },
              ),
              const SizedBox(width: AppTokens.space2),
              FutureBuilder<String?>(
                future: widget.db.metaGet('exportDir'),
                builder: (context, dirSnap) {
                  final hasDir = dirSnap.data?.isNotEmpty ?? false;
                  return TopBarButton(
                    keyName: 'exportNow',
                    label: '立即导出',
                    style: TopBarButtonStyle.primary,
                    onTap: hasDir
                        ? () async {
                            final export = widget.runExport ??
                                ((d) =>
                                    MarkdownExporter(widget.db).exportNow(d));
                            final n = await export(Directory(dirSnap.data!));
                            if (!mounted) return;
                            setState(() {});
                            await showShadDialog(
                              context: this.context,
                              builder: (dialogCtx) => ShadDialog(
                                title: const Text('导出完成'),
                                description: Text('已导出 $n 条到所选目录。'),
                                actions: [
                                  ShadButton(
                                    key: const Key('exportDoneOk'),
                                    onPressed: () =>
                                        Navigator.of(dialogCtx).pop(),
                                    child: const Text('好'),
                                  ),
                                ],
                              ),
                            );
                          }
                        : null,
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _lastExportLine() {
    final theme = ShadTheme.of(context);
    return FutureBuilder<String?>(
      future: widget.db.metaGet('lastExportAt'),
      builder: (context, snap) {
        final at = snap.data == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(int.parse(snap.data!));
        return Padding(
          key: const Key('lastExportAt'),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            '上次导出：${at == null ? '还没有' : '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')} '
                '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}'}',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: theme.colorScheme.custom['textFaint'],
            ),
          ),
        );
      },
    );
  }

  // —— 标签管理（tags.md tag-management / settings.md）——

  Widget _tagSection() {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '标签管理',
            style: theme.textTheme.custom['captionStrong']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(height: AppTokens.space2),
          Container(
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusOverlay),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
                const SizedBox(height: 8),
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
              style: theme.textTheme.small.copyWith(
                color: isGroup
                    ? colors.foreground
                    : colors.mutedForeground,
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
