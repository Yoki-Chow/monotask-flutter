import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/markdown_exporter.dart';
import '../../domain/tag_service.dart';

/// 设置页（settings.md）：外观 / 收集 / 回收站 / 归档方式 / 回顾 / 标签管理 / 导出。
/// 回顾提醒的「送达」阻塞在 Windows 通知通道（见 DECISIONS.md），本期只落开关。
class SettingsPage extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 目录选择注入点：widget 测试传临时目录，生产走 file_picker。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点：widget 测试注入同步写盘的假件
  /// （FakeAsync 下真实文件 IO 永不完成），生产走 MarkdownExporter。
  final Future<int> Function(Directory dir)? runExport;

  const SettingsPage({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TagService _tags = TagService(widget.db);

  Future<String?> _defaultPicker() => FilePicker.getDirectoryPath();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ListView(
      key: const Key('settingsScroll'),
      padding: const EdgeInsets.all(16),
      children: [
        Text('设置', style: theme.textTheme.h2),
        const SizedBox(height: 12),
        _card('外观', [
          _choiceRow(
            key: 'themeMode',
            options: const [('system', '跟随系统'), ('light', '浅色'), ('dark', '深色')],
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
              await widget.db.metaSet('themeMode', v);
            },
          ),
        ]),
        _card('收集', [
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
        _card('回收站', [
          FutureBuilder<String?>(
            future: widget.db.metaGet('trashCycleDays'),
            builder: (context, snap) {
              final current = snap.data ?? '30';
              return _choiceRow(
                key: 'trashCycleDays',
                options: const [
                  ('7', '7 天'),
                  ('30', '30 天'),
                  ('90', '90 天'),
                  ('0', '永不'),
                ],
                selected: current,
                onPick: (v) async {
                  await widget.db.metaSet('trashCycleDays', v);
                  await widget.db.purgeExpiredTrash(int.parse(v));
                  setState(() {});
                },
              );
            },
          ),
        ]),
        _card('归档方式', [
          FutureBuilder<String?>(
            future: widget.db.metaGet('archiveMode'),
            builder: (context, snap) {
              final current = snap.data ?? 'auto';
              return _choiceRow(
                key: 'archiveMode',
                options: const [('auto', '自动归档'), ('manual', '手动归档')],
                selected: current,
                onPick: (v) => widget.db.metaSet('archiveMode', v),
              );
            },
          ),
        ]),
        _card('回顾', [
          FutureBuilder<String?>(
            future: widget.db.metaGet('reviewCycle'),
            builder: (context, snap) {
              final current = snap.data ?? 'weekly';
              return _choiceRow(
                key: 'reviewCycle',
                options: const [
                  ('daily', '每天'),
                  ('3days', '每 3 天'),
                  ('weekly', '每周'),
                  ('monthly', '每月'),
                ],
                selected: current,
                onPick: (v) => widget.db.metaSet('reviewCycle', v),
              );
            },
          ),
          _metaSwitch(
            metaKey: 'reviewNotify',
            label: '到期提醒（每日 9:00）',
            hint: '送达待 Windows 通知通道决策，随回顾模块落地（DECISIONS.md）',
          ),
        ]),
        _tagManageCard(context),
        _exportCard(context),
        _card('本机', [
          FutureBuilder<String?>(
            future: widget.db.metaGet('deviceId'),
            builder: (context, snap) {
              return Text(
                '设备 ID：${snap.data ?? '…'}',
                style: theme.textTheme.small,
              );
            },
          ),
        ]),
      ],
    );
  }

  // —— 标签管理（tags.md tag-management / settings.md）——

  Widget _tagManageCard(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ShadCard(
        title: Text('标签管理', style: theme.textTheme.h4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ShadButton.secondary(
                  key: const Key('newTagGroup'),
                  onPressed: () => _promptCreate(
                    title: '新建标签组',
                    onConfirm: (name) => _tags.createTag(name: name, isGroup: true),
                  ),
                  child: const Text('新建组'),
                ),
                ShadButton.outline(
                  key: const Key('newTag'),
                  onPressed: () => _promptCreate(
                    title: '新建标签',
                    onConfirm: (name) => _tags.createTag(name: name),
                  ),
                  child: const Text('新建标签'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<Tag>>(
              stream: widget.db.watchTags(),
              builder: (context, snap) {
                final tags = snap.data ?? const <Tag>[];
                if (tags.isEmpty) {
                  return Text('还没有标签。', style: theme.textTheme.muted);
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
                      _tagRow(context, g, isGroup: true),
                      for (final child in childrenOf[g.id] ?? const <Tag>[])
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: _tagRow(context, child),
                        ),
                    ],
                    for (final t in ungrouped) _tagRow(context, t),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tagRow(BuildContext context, Tag tag, {bool isGroup = false}) {
    final theme = ShadTheme.of(context);
    return Padding(
      key: Key('tagRow-${tag.id}'),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '#${tag.name}',
              style: isGroup
                  ? theme.textTheme.small
                  : theme.textTheme.small.copyWith(
                      color: theme.colorScheme.mutedForeground,
                    ),
            ),
          ),
          if (isGroup)
            ShadButton.ghost(
              key: Key('addChildTag-${tag.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => _promptCreate(
                title: '在 #${tag.name} 下新建标签',
                onConfirm: (name) =>
                    _tags.createTag(name: name, parentID: tag.id),
              ),
              child: const Text('加子标签'),
            ),
          ShadButton.ghost(
            key: Key('renameTag-${tag.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            onPressed: () => _promptCreate(
              title: '重命名标签',
              initial: tag.name,
              onConfirm: (name) => _tags.renameTag(tag.id, name),
            ),
            child: const Text('重命名'),
          ),
          ShadButton.ghost(
            key: Key('deleteTag-${tag.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            onPressed: () => _tags.deleteTag(tag.id),
            child: const Text('删除'),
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

  // —— 导出（settings.md export）——

  Widget _exportCard(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ShadCard(
        title: Text('导出', style: theme.textTheme.h4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<String?>(
              future: widget.db.metaGet('exportDir'),
              builder: (context, snap) {
                return Text(
                  '导出目录：${snap.data ?? '未选择'}',
                  key: const Key('exportDirPath'),
                  style: theme.textTheme.small,
                );
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ShadButton.outline(
                  key: const Key('pickExportDir'),
                  onPressed: () async {
                    final picker =
                        widget.pickDirectory ?? _defaultPicker;
                    final path = await picker();
                    if (path == null || path.isEmpty) return;
                    await widget.db.metaSet('exportDir', path);
                    setState(() {});
                  },
                  child: const Text('选择目录'),
                ),
                FutureBuilder<String?>(
                  future: widget.db.metaGet('exportDir'),
                  builder: (context, snap) {
                    final hasDir = snap.data?.isNotEmpty ?? false;
                    return ShadButton(
                      key: const Key('exportNow'),
                      onPressed: hasDir
                          ? () async {
                              final export = widget.runExport ??
                                  ((d) =>
                                      MarkdownExporter(widget.db).exportNow(d));
                              final n = await export(Directory(snap.data!));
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
                      child: const Text('立即导出'),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            _invertedMetaSwitch(
              metaKey: 'autoExport',
              label: '每日首次启动自动导出',
              hint: '默认开；当日已导出或未选目录则跳过',
            ),
            FutureBuilder<String?>(
              future: widget.db.metaGet('lastExportAt'),
              builder: (context, snap) {
                final at = snap.data == null
                    ? null
                    : DateTime.fromMillisecondsSinceEpoch(int.parse(snap.data!));
                return Text(
                  '上次导出：${at == null ? "还没有" : '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')} '
                      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}'}',
                  key: const Key('lastExportAt'),
                  style: theme.textTheme.muted,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(String title, List<Widget> children) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ShadCard(
        title: Text(title, style: theme.textTheme.h4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _choiceRow({
    required String key,
    required List<(String, String)> options,
    required String selected,
    required Future<void> Function(String) onPick,
  }) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (value, label) in options)
          value == selected
              ? ShadButton.secondary(
                  key: Key('choice-$key-$value'),
                  onPressed: () {},
                  child: Text(label),
                )
              : ShadButton.ghost(
                  key: Key('choice-$key-$value'),
                  onPressed: () => onPick(value),
                  child: Text(label),
                ),
      ],
    );
  }

  Widget _metaSwitch({
    required String metaKey,
    required String label,
    required String hint,
  }) {
    final theme = ShadTheme.of(context);
    return FutureBuilder<String?>(
      future: widget.db.metaGet(metaKey),
      builder: (context, snap) {
        final value = snap.data == '1';
        return Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.small),
                  Text(hint, style: theme.textTheme.muted),
                ],
              ),
            ),
            ShadSwitch(
              key: Key('settings-$metaKey'),
              value: value,
              onChanged: (v) async {
                await widget.db.metaSet(metaKey, v ? '1' : '0');
                setState(() {});
              },
            ),
          ],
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
    final theme = ShadTheme.of(context);
    return FutureBuilder<String?>(
      future: widget.db.metaGet(metaKey),
      builder: (context, snap) {
        final value = snap.data != '0';
        return Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: theme.textTheme.small),
                  Text(hint, style: theme.textTheme.muted),
                ],
              ),
            ),
            ShadSwitch(
              key: Key('settings-$metaKey'),
              value: value,
              onChanged: (v) async {
                await widget.db.metaSet(metaKey, v ? '1' : '0');
                setState(() {});
              },
            ),
          ],
        );
      },
    );
  }
}
