import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/markdown_exporter.dart';
import '../../domain/tag_service.dart';
import '../shared/controls.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 设置页（docs/ui/windows/settings.md 两栏方案）：左分类栏宽 268（UI-SET-1），
/// 右内容区内容列最大 788 居中。分类页 = 页标题 20/600 + 卡（surfaceLow 无边框
/// 圆角 12）内的 70 高行（UI-SET-16/17）；「回顾与归档」用组标签分卡（UI-SET-18）。
/// 写入失败（UI-SET-7）右下角错误 toast +「修改暂存在内存中」+ 重试；
/// 重试成功后落库并撤 toast。开关开启色用 accent（仓库主人 2026-12-07 裁定）。
/// 回顾提醒的「送达」阻塞在 Windows 通知通道（见 DECISIONS.md），本期只落开关。
enum SettingsCategoryId { appearance, collect, reviewArchive, dataExport, general, tags }

class _CategorySpec {
  final SettingsCategoryId id;
  final String label;
  final IconData icon;
  const _CategorySpec(this.id, this.label, this.icon);
}

/// 七分类里的「快捷键」随 P5 落地，这里先出其余六个（UI-SET-1）。
const _categories = <_CategorySpec>[
  _CategorySpec(SettingsCategoryId.appearance, '外观', LucideIcons.palette),
  _CategorySpec(SettingsCategoryId.collect, '收集', LucideIcons.inbox),
  _CategorySpec(SettingsCategoryId.reviewArchive, '回顾与归档', LucideIcons.history),
  _CategorySpec(SettingsCategoryId.dataExport, '数据与导出', LucideIcons.download),
  _CategorySpec(SettingsCategoryId.general, '通用', LucideIcons.settings),
  _CategorySpec(SettingsCategoryId.tags, '标签管理', LucideIcons.tag),
];

class SettingsPage extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  /// 目录选择注入点：widget 测试传临时目录，生产走 file_picker。
  final Future<String?> Function()? pickDirectory;

  /// 导出执行注入点：widget 测试注入同步写盘的假件
  /// （FakeAsync 下真实文件 IO 永不完成），生产走 MarkdownExporter。
  final Future<int> Function(Directory dir)? runExport;

  /// 设置写入注入点：测试注入可失败的假件（UI-SET-7 保存失败态），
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

  /// 每次进入设置落在外观（features/settings.md 导航与搜索）。
  SettingsCategoryId _selected = SettingsCategoryId.appearance;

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
    final colors = ShadTheme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _categoryBar(colors),
              Container(
                key: const Key('settingsDivider'),
                width: 1,
                color: colors.custom['divider'],
              ),
              Expanded(child: _contentArea(colors)),
            ],
          ),
        ),
        if (_failed != null)
          Positioned(
            right: AppTokens.pagePaddingHorizontal,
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
    );
  }

  // —— 左分类栏（UI-SET-1 / UI-SET-13）——

  Widget _categoryBar(ShadColorScheme colors) {
    return Container(
      key: const Key('settingsCategoryBar'),
      width: AppTokens.settingsCategoryBarWidth,
      color: colors.custom['surfaceLow'],
      padding: const EdgeInsets.only(top: AppTokens.space6),
      child: Column(
        children: [
          for (final spec in _categories)
            _CategoryItem(
              keyName: spec.id.name,
              icon: spec.icon,
              label: spec.label,
              selected: spec.id == _selected,
              onTap: () => setState(() => _selected = spec.id),
            ),
        ],
      ),
    );
  }

  // —— 右内容区（UI-SET-1：内容列最大 788 居中，放不下时左右各留 32）——

  Widget _contentArea(ShadColorScheme colors) {
    return Container(
      key: const Key('settingsContentArea'),
      color: colors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final margin = math.max(
            AppTokens.space8,
            (constraints.maxWidth - AppTokens.settingsContentMaxWidth) / 2,
          );
          return SingleChildScrollView(
            key: const Key('settingsScroll'),
            padding: const EdgeInsets.only(
              top: AppTokens.settingsContentTopPadding,
              bottom: AppTokens.space8,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: Column(
                key: const Key('settingsContent'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_categoryPage(_selected)],
              ),
            ),
          );
        },
      ),
    );
  }

  // —— 分类页（UI-SET-16：页标题 20/600 与卡内文字左对齐，标题下 24 第一张卡）——

  Widget _categoryPage(SettingsCategoryId id) {
    switch (id) {
      case SettingsCategoryId.appearance:
        return _page('外观', [
          _card([
            _row(
              key: const Key('settings-row-theme'),
              title: '外观',
              control: _choiceRow(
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
            ),
          ], keyName: 'appearance'),
        ]);
      case SettingsCategoryId.collect:
        return _page('收集', [
          _card([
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
          ], keyName: 'collect'),
        ]);
      case SettingsCategoryId.reviewArchive:
        return _page('回顾与归档', [
          _group('回顾', [
            _metaSwitch(
              metaKey: 'reviewNotify',
              label: '到期提醒通知（每日 9:00）',
              hint: '送达待 Windows 通知通道决策，随回顾模块落地（DECISIONS.md）',
            ),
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
          ], cardKey: 'review'),
          _group('归档', [
            _choiceRow(
              key: 'archiveMode',
              options: const [('auto', '完成即自动归档'), ('manual', '手动归档')],
              selected: 'auto',
              asyncSelected: true,
              onPick: (v) => _saveMeta('archiveMode', v),
            ),
          ], cardKey: 'archive'),
          _group('垃圾箱', [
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
          ], cardKey: 'trash'),
        ]);
      case SettingsCategoryId.dataExport:
        return _page('数据与导出', [
          _card([
            _exportDirRow(),
            _invertedMetaSwitch(
              metaKey: 'autoExport',
              label: '每日首次启动自动导出',
              hint: '默认开；当日已导出或未选目录则跳过',
            ),
          ], keyName: 'dataExport'),
        ]);
      case SettingsCategoryId.general:
        return _page('通用', [
          _card([
            _plainRow(
              '版本',
              '0.9.0',
              rowKey: const Key('settings-row-version'),
            ),
            FutureBuilder<String?>(
              future: widget.db.metaGet('deviceId'),
              builder: (context, snap) {
                return _plainRow(
                  '设备 ID',
                  snap.data ?? '…',
                  rowKey: const Key('settings-row-deviceId'),
                );
              },
            ),
          ], keyName: 'general'),
        ]);
      case SettingsCategoryId.tags:
        return _page('标签管理', [_tagCard()]);
    }
  }

  Widget _page(String title, List<Widget> children) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // UI-SET-16：页标题与卡内文字左对齐（卡内行左右内缩 16）。
          padding: const EdgeInsets.only(left: AppTokens.space4),
          child: Text(
            title,
            style: theme.textTheme.h2.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space6),
        ...children,
      ],
    );
  }

  // —— 卡与行（UI-SET-17：卡 surfaceLow 无边框圆角 12，行高 70、左右内缩 16，
  // 相邻行之间 1px divider，首行上方与末行下方不画）——

  Widget _card(List<Widget> rows, {String? keyName}) {
    final colors = ShadTheme.of(context).colorScheme;
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(Container(height: 1, color: colors.custom['divider']));
      children.add(rows[i]);
    }
    return Container(
      key: keyName == null ? null : Key('settings-card-$keyName'),
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      child: Column(children: children),
    );
  }

  /// 组标签（UI-SET-18：caption 色 mutedForeground，距上一张卡 40、距本卡 20；
  /// 只用在回顾与归档分类）。
  Widget _group(String label, List<Widget> rows, {required String cardKey}) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppTokens.space6 + AppTokens.space4),
        Padding(
          padding: const EdgeInsets.only(left: AppTokens.space4),
          child: Text(
            label,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
        ),
        // UI-SET-18：组标签距本卡 20。
        const SizedBox(height: 20),
        _card(rows, keyName: cardKey),
      ],
    );
  }

  Widget _row({
    Key? key,
    required String title,
    Widget? description,
    required Widget control,
  }) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: key,
      height: AppTokens.settingsRowHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: theme.textTheme.p.copyWith(color: colors.foreground),
                ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  description,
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

  /// 行说明（UI-SET-17：说明 small 色 mutedForeground）。
  Widget _descText(String text, {Key? key}) {
    final theme = ShadTheme.of(context);
    return Text(
      key: key,
      text,
      style: theme.textTheme.small.copyWith(
        color: theme.colorScheme.mutedForeground,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _plainRow(String label, String value, {Key? rowKey}) {
    final theme = ShadTheme.of(context);
    return _row(
      key: rowKey,
      title: label,
      control: Text(
        value,
        style: theme.textTheme.small.copyWith(
          color: theme.colorScheme.mutedForeground,
        ),
      ),
    );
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
          key: Key('settings-row-$metaKey'),
          title: label,
          description: _descText(hint),
          control: _appSwitch(
            keyName: 'settings-$metaKey',
            value: value,
            onChanged: (v) => _saveMeta(metaKey, v ? '1' : '0'),
          ),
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
          key: Key('settings-row-$metaKey'),
          title: label,
          description: _descText(hint),
          control: _appSwitch(
            keyName: 'settings-$metaKey',
            value: value,
            onChanged: (v) => _saveMeta(metaKey, v ? '1' : '0'),
          ),
        );
      },
    );
  }

  /// 开关：样式沿用设计系统（轨道 38x22），开启色用 accent
  /// （docs/ui/windows/settings.md，仓库主人 2026-12-07 裁定）。
  Widget _appSwitch({
    required String keyName,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final colors = ShadTheme.of(context).colorScheme;
    return ShadSwitch(
      key: Key(keyName),
      value: value,
      checkedTrackColor: colors.accent,
      onChanged: onChanged,
    );
  }

  // —— 数据与导出（UI-SET-5）——

  Widget _exportDirRow() {
    final theme = ShadTheme.of(context);
    return FutureBuilder<String?>(
      future: widget.db.metaGet('exportDir'),
      builder: (context, snap) {
        return _row(
          key: const Key('settings-row-exportDir'),
          title: '导出目录',
          description: FutureBuilder<String?>(
            future: widget.db.metaGet('lastExportAt'),
            builder: (context, atSnap) {
              final raw = atSnap.data;
              final at = raw == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(int.parse(raw));
              final text = at == null
                  ? '上次导出：还没有'
                  : '上次导出：${at.year}-${at.month.toString().padLeft(2, '0')}-'
                    '${at.day.toString().padLeft(2, '0')} '
                    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
              return _descText(text, key: const Key('lastExportAt'));
            },
          ),
          control: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(
                  key: const Key('exportDirPath'),
                  snap.data?.isNotEmpty ?? false ? snap.data! : '未选择',
                  style: theme.textTheme.small.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

  // —— 标签管理（tags.md UI-TAG-3：分类页内一张卡）——

  Widget _tagCard() {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      padding: const EdgeInsets.all(AppTokens.space4),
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
          const SizedBox(height: AppTokens.space2),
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

/// 分类项（UI-SET-13：高 34、圆角 radiusControl、左右内缩 12，图标 20 加间距 12
/// 加名称 p；选中底 accentSoft、字 accentForeground、字重 600；悬停底 surfaceHigh）。
class _CategoryItem extends StatefulWidget {
  final String keyName;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryItem({
    required this.keyName,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_CategoryItem> createState() => _CategoryItemState();
}

class _CategoryItemState extends State<_CategoryItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            key: Key('settings-category-${widget.keyName}'),
            height: AppTokens.settingsCategoryItemHeight,
            margin: const EdgeInsets.symmetric(
              horizontal: AppTokens.sidebarInset,
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
            decoration: BoxDecoration(
              color: selected
                  ? colors.custom['accentSoft']
                  : _hover
                  ? colors.custom['surfaceHigh']
                  : null,
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusControl),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  widget.icon,
                  size: 20,
                  color: selected ? colors.accentForeground : colors.mutedForeground,
                ),
                const SizedBox(width: AppTokens.space3),
                Text(
                  widget.label,
                  style: theme.textTheme.p.copyWith(
                    color: selected ? colors.accentForeground : colors.foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
