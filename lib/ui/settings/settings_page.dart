import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/defaults.dart';
import '../../domain/markdown_exporter.dart';
import '../../domain/tag_service.dart';
import '../../platform/quick_entry_hotkey.dart';
import '../shared/controls.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 设置页（docs/ui/windows/settings.md 两栏方案）：左分类栏宽 268（UI-SET-1），
/// 栏顶「← 返回」加搜索框（UI-SET-13），搜索把分类列表换成「分类 › 条目」结果
/// （UI-SET-14），回车或点选切到该分类并把匹配行定位到内容区顶部（UX-SET-11），
/// 清空恢复分类列表（AC-SET-11），无结果显示「没有匹配的设置」（UI-SET-19）。
/// 右内容区内容列最大 788 居中。分类页 = 页标题 20/600 + 卡（surfaceLow 无边框
/// 圆角 12）内的 70 高行（UI-SET-16/17）；「回顾与归档」用组标签分卡（UI-SET-18）。
/// 写入失败（UI-SET-7）右下角错误 toast +「修改暂存在内存中」+ 重试；
/// 重试成功后落库并撤 toast。开关开启色用 accent（仓库主人 2026-12-07 裁定）。
/// 回顾提醒的「送达」阻塞在 Windows 通知通道（见 DECISIONS.md），本期只落开关。

/// 行说明文案（UI-SET-17 说明位与搜索登记共用同一份）。
const _hintContinuousCapture = '开启后提交不收起面板，清空字段继续录入';
const _hintReliefExit = '默认关；开启后收件箱可一键推迟整理';
const _hintReviewNotify = '送达待 Windows 通知通道决策，随回顾模块落地（DECISIONS.md）';
const _hintAutoExport = '默认开；当日已导出或未选目录则跳过';
const _hintQuickEntry = '在任何应用中按下即可打开收集';

/// 搜索登记（UI-SET-14）：标题与说明都不区分大小写地参与匹配。
class _SearchEntry {
  final SettingsCategoryId category;
  final String rowKey;
  final String title;
  final String description;
  const _SearchEntry(this.category, this.rowKey, this.title, this.description);
}

const _searchEntries = <_SearchEntry>[
  _SearchEntry(SettingsCategoryId.appearance, 'settings-row-theme', '外观', ''),
  _SearchEntry(SettingsCategoryId.collect, 'settings-row-continuousCapture', '连续收集', _hintContinuousCapture),
  _SearchEntry(SettingsCategoryId.collect, 'settings-row-reliefExit', '收件箱减压出口', _hintReliefExit),
  _SearchEntry(SettingsCategoryId.reviewArchive, 'settings-row-reviewNotify', '到期提醒通知（每日 9:00）', _hintReviewNotify),
  _SearchEntry(SettingsCategoryId.reviewArchive, 'settings-row-reviewCycle', '回顾周期', ''),
  _SearchEntry(SettingsCategoryId.reviewArchive, 'settings-row-archiveMode', '归档方式', ''),
  _SearchEntry(SettingsCategoryId.reviewArchive, 'settings-row-trashCycle', '垃圾箱清理周期', ''),
  _SearchEntry(SettingsCategoryId.dataExport, 'settings-row-exportDir', '导出目录', ''),
  _SearchEntry(SettingsCategoryId.dataExport, 'settings-row-autoExport', '每日首次启动自动导出', _hintAutoExport),
  _SearchEntry(SettingsCategoryId.shortcuts, 'settings-row-quickEntryHotkey', '快速入口', _hintQuickEntry),
  _SearchEntry(SettingsCategoryId.general, 'settings-row-version', '版本', ''),
  _SearchEntry(SettingsCategoryId.general, 'settings-row-deviceId', '设备 ID', ''),
];

enum SettingsCategoryId { appearance, collect, reviewArchive, dataExport, shortcuts, general, tags }

class _CategorySpec {
  final SettingsCategoryId id;
  final String label;
  final IconData icon;
  const _CategorySpec(this.id, this.label, this.icon);
}

/// 快捷键只在 Windows 与 Mac 渲染（UI-SET-1 / features/settings.md Gotchas）。
bool get shortcutsSupported =>
    Platform.isWindows || Platform.isMacOS;

/// 七分类（UI-SET-1）：快捷键分类仅 Windows 与 Mac。
List<_CategorySpec> get _visibleCategories => [
  const _CategorySpec(SettingsCategoryId.appearance, '外观', LucideIcons.palette),
  const _CategorySpec(SettingsCategoryId.collect, '收集', LucideIcons.inbox),
  const _CategorySpec(SettingsCategoryId.reviewArchive, '回顾与归档', LucideIcons.history),
  const _CategorySpec(SettingsCategoryId.dataExport, '数据与导出', LucideIcons.download),
  if (shortcutsSupported)
    const _CategorySpec(SettingsCategoryId.shortcuts, '快捷键', LucideIcons.keyboard),
  const _CategorySpec(SettingsCategoryId.general, '通用', LucideIcons.settings),
  const _CategorySpec(SettingsCategoryId.tags, '标签管理', LucideIcons.tag),
];

/// 搜索登记（UI-SET-14）：标题与说明都不区分大小写地参与匹配；
/// 非桌面平台不登记快捷键条目。
List<_SearchEntry> get _searchableEntries => shortcutsSupported
    ? _searchEntries
    : _searchEntries
        .where((e) => e.category != SettingsCategoryId.shortcuts)
        .toList();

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

  /// 「← 返回」（UI-SET-13 / UX-SET-1）：回到进入设置前的页面，
  /// 由壳层给（路由栈在壳层手里）；null 时按钮禁用（golden 单渲染页面）。
  final VoidCallback? onBack;

  /// 全局快速入口服务（UI-SET-11/12 改绑）；测试注入假件，缺省走单例。
  final QuickEntryHotkey? hotkey;

  const SettingsPage({
    super.key,
    required this.db,
    required this.themeMode,
    this.pickDirectory,
    this.runExport,
    this.writeMeta,
    this.onBack,
    this.hotkey,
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

  /// UI-SET-12：组合被占用时的 toast 文案标记；null = 不显示。
  bool _hotkeyOccupied = false;

  QuickEntryHotkey get _hotkey => widget.hotkey ?? QuickEntryHotkey.instance;

  /// 每次进入设置落在外观（features/settings.md 导航与搜索）。
  SettingsCategoryId _selected = SettingsCategoryId.appearance;

  /// 搜索（UI-SET-14）：查询词非空时分类列表换成匹配条目。
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  int _resultIndex = 0;

  /// 内容区滚动控制：搜索选中后把匹配行定位到内容区顶部（UX-SET-11）。
  final _contentScroll = ScrollController();
  final _scrollTargetKey = GlobalKey();
  String? _pendingScrollRowKey;

  List<_SearchEntry> get _results {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _searchableEntries
        .where((e) =>
            e.title.toLowerCase().contains(q) ||
            e.description.toLowerCase().contains(q))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    _contentScroll.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() {
      _query = _searchController.text;
      _resultIndex = 0;
    });
  }

  /// UI-SET-14：上下键移动选中，回车选中（焦点在搜索框内时经焦点链冒泡到这里）。
  KeyEventResult _onSearchKey(FocusNode node, KeyEvent event) {
    final results = _results;
    if (results.isEmpty) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _resultIndex = (_resultIndex + 1) % results.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _resultIndex = (_resultIndex - 1 + results.length) % results.length,
      );
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _selectResult(results[_resultIndex.clamp(0, results.length - 1)]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// UX-SET-11：选中结果 → 内容区切到该分类、匹配行定位到内容区顶部、搜索框清空。
  void _selectResult(_SearchEntry entry) {
    setState(() {
      _selected = entry.category;
      _pendingScrollRowKey = entry.rowKey;
      _query = '';
      _resultIndex = 0;
      _searchController.clear();
    });
  }

  void _scheduleScrollToTarget() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingScrollRowKey == null) return;
      _pendingScrollRowKey = null;
      final ctx = _scrollTargetKey.currentContext;
      final scrollable = ctx == null ? null : Scrollable.maybeOf(ctx);
      if (ctx == null || scrollable == null) return;
      final box = ctx.findRenderObject() as RenderBox;
      final viewport = scrollable.context.findRenderObject()! as RenderBox;
      // 行顶相对视口顶的当前距离；滚过这个距离行顶就落在视口顶（可滚时）。
      final delta =
          box.localToGlobal(Offset.zero).dy - viewport.localToGlobal(Offset.zero).dy;
      final maxExtent = _contentScroll.hasClients
          ? _contentScroll.position.maxScrollExtent
          : 0.0;
      final target = (_contentScroll.hasClients ? _contentScroll.offset : 0) +
          delta;
      final clamped = target.clamp(0.0, maxExtent);
      if (_contentScroll.hasClients && _contentScroll.offset != clamped) {
        _contentScroll.jumpTo(clamped);
      }
    });
  }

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

  /// 垃圾箱清理周期（settings.md 垃圾箱自动清理的起算时刻记法）：
  /// 从「永不」改为任一天数 = 开启，起算时刻记在 local_meta
  /// `AppDatabase.trashCleanupStartedAtKey`，是那次选择的时刻；
  /// 开启状态在天数之间切换不重置起算；选「永不」（0）= 关闭，起算时刻作废。
  /// 改动周期不触发清理，清理只在启动时执行（AppDatabase.startupTrashCleanup）。
  Future<void> _pickTrashCycle(String v) async {
    final current = int.tryParse(await widget.db.metaGet('trashCycleDays') ?? '');
    final wasEnabled = (current ?? defaultTrashCycleDays) > 0;
    await _saveMeta('trashCycleDays', v);
    final cycle = int.tryParse(v) ?? 0;
    if (cycle <= 0) {
      await _saveMeta(AppDatabase.trashCleanupStartedAtKey, '');
    } else if (!wasEnabled) {
      await _saveMeta(
        AppDatabase.trashCleanupStartedAtKey,
        '${appNow().millisecondsSinceEpoch}',
      );
    }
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
          )
        else if (_hotkeyOccupied)
          Positioned(
            right: AppTokens.pagePaddingHorizontal,
            bottom: AppTokens.space4,
            child: AppToast(
              keyName: 'hotkeyOccupied',
              title: '快捷键设置失败',
              description: '该组合已被占用，请换一个组合',
              onClose: () => setState(() => _hotkeyOccupied = false),
            ),
          ),
      ],
    );
  }

  // —— 左分类栏（UI-SET-1 / UI-SET-13）——

  Widget _categoryBar(ShadColorScheme colors) {
    final theme = ShadTheme.of(context);
    return Container(
      key: const Key('settingsCategoryBar'),
      width: AppTokens.settingsCategoryBarWidth,
      color: colors.custom['surfaceLow'],
      padding: const EdgeInsets.only(top: AppTokens.space6),
      child: Column(
        children: [
          // UI-SET-13：「← 返回」文字按钮，距栏顶 24（栏的 padding-top）。
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.sidebarInset,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ShadButton.ghost(
                key: const Key('settingsBack'),
                height: AppTokens.topBarControlHeight,
                leading: const Icon(LucideIcons.arrowLeft, size: 14),
                onPressed: widget.onBack,
                child: Text('返回', style: theme.textTheme.small),
              ),
            ),
          ),
          // UI-SET-13：搜索框在返回下 24。
          const SizedBox(height: AppTokens.space6),
          Focus(onKeyEvent: _onSearchKey, child: _searchBox(colors)),
          // UI-SET-13：分类列表在搜索框下 22。
          const SizedBox(height: 22),
          Expanded(child: _barList(colors)),
        ],
      ),
    );
  }

  /// 分类列表 / 搜索结果 / 无结果文案（UI-SET-13 / UI-SET-14 / UI-SET-19）。
  Widget _barList(ShadColorScheme colors) {
    if (_query.isEmpty) {
      return SingleChildScrollView(
        child: Column(
          children: [
            for (final spec in _visibleCategories)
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
    final theme = ShadTheme.of(context);
    final results = _results;
    if (results.isEmpty) {
      // UI-SET-19：无结果显示 caption 灰字，内容区保持当前分类。
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.sidebarInset,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '没有匹配的设置',
            key: const Key('settingsSearchEmpty'),
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
        ),
      );
    }
    final index = _resultIndex.clamp(0, results.length - 1);
    return SingleChildScrollView(
      child: Column(
        children: [
          for (var i = 0; i < results.length; i++)
            _resultItem(results[i], selected: i == index),
        ],
      ),
    );
  }

  /// 搜索结果条目：「分类 › 条目名」（UI-SET-14），键盘上下移动的高亮用选中态样式。
  Widget _resultItem(_SearchEntry entry, {required bool selected}) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final categoryLabel = _visibleCategories
        .firstWhere((c) => c.id == entry.category)
        .label;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectResult(entry),
        child: Container(
          key: Key('settings-result-${entry.rowKey}'),
          height: AppTokens.settingsCategoryItemHeight,
          margin: const EdgeInsets.symmetric(
            horizontal: AppTokens.sidebarInset,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: selected ? colors.custom['accentSoft'] : null,
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusControl),
            ),
          ),
          child: Text(
            '$categoryLabel › ${entry.title}',
            style: theme.textTheme.p.copyWith(
              color: selected ? colors.accentForeground : colors.foreground,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  /// 搜索框（UI-SET-14）：ShadInput 高 32，占位「搜索设置」，左放大镜；
  /// 输入框规格沿用设计系统（底 surfaceHigh、边框 input、聚焦 primary）。
  Widget _searchBox(ShadColorScheme colors) {
    final theme = ShadTheme.of(context);
    return Container(
      key: const Key('settingsSearchBox'),
      height: AppTokens.topBarControlHeight,
      margin: const EdgeInsets.symmetric(horizontal: AppTokens.sidebarInset),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      decoration: BoxDecoration(
        color: colors.custom['surfaceHigh'],
        border: Border.all(
          color: _searchFocus.hasFocus ? colors.primary : colors.input,
        ),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: 14, color: colors.custom['textFaint']),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: ShadInput(
              key: const Key('settingsSearchInput'),
              controller: _searchController,
              focusNode: _searchFocus,
              placeholder: const Text('搜索设置'),
              placeholderStyle: theme.textTheme.p.copyWith(
                color: colors.custom['textFaint'],
              ),
              style: theme.textTheme.p,
              padding: EdgeInsets.zero,
              // 外框由本容器的 BoxDecoration 承担。
              decoration: ShadDecoration.none,
            ),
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
          if (_pendingScrollRowKey != null) {
            _scheduleScrollToTarget();
          }
          return SingleChildScrollView(
            key: const Key('settingsScroll'),
            controller: _contentScroll,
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
              hint: _hintReviewNotify,
            ),
            _row(
              key: const Key('settings-row-reviewCycle'),
              title: '回顾周期',
              control: _choiceRow(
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
            ),
          ], cardKey: 'review'),
          _group('归档', [
            _row(
              key: const Key('settings-row-archiveMode'),
              title: '归档方式',
              control: _choiceRow(
                key: 'archiveMode',
                options: const [('auto', '完成即自动归档'), ('manual', '手动归档')],
                selected: 'auto',
                asyncSelected: true,
                onPick: (v) => _saveMeta('archiveMode', v),
              ),
            ),
          ], cardKey: 'archive'),
          _group('垃圾箱', [
            _row(
              key: const Key('settings-row-trashCycle'),
              title: '垃圾箱清理周期',
              control: _choiceRow(
                key: 'trashCycleDays',
                options: const [
                  ('7', '7 天'),
                  ('30', '30 天'),
                  ('90', '90 天'),
                  ('0', '永不'),
                ],
                selected: '30',
                asyncSelected: true,
                // UI-SET-4 / features：改动周期不触发清理，清理只在启动时执行；
                // 起算时刻记法见 _pickTrashCycle（settings.md 垃圾箱自动清理）。
                onPick: _pickTrashCycle,
              ),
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
      case SettingsCategoryId.shortcuts:
        return _page('快捷键', [
          _card([_quickEntryRow()], keyName: 'shortcuts'),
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
    Widget row = Container(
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
    // 搜索选中的定位目标行：包一层 GlobalKey 供 post-frame 滚动计算。
    if (key != null && _pendingScrollRowKey != null && key == Key(_pendingScrollRowKey!)) {
      row = KeyedSubtree(key: _scrollTargetKey, child: row);
    }
    return row;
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

  /// 短枚举下拉（UI-SET-2 / UI-SET-4：ShadSelect 高 32）。
  /// 选中态来自异步读取：触发器外层 KeyedSubtree 挂稳定 Key `select-<key>`，
  /// ShadSelect 自身按「key + 当前值」挂 ValueKey，meta 读取完成后重建并落到
  /// 实际值（initialValue 只在 initState 生效）。选项 Key 沿用 `choice-<key>-<value>`。
  Widget _choiceRow({
    required String key,
    required List<(String, String)> options,
    required String selected,
    bool asyncSelected = false,
    required Future<void> Function(String) onPick,
  }) {
    Widget build(String selectedValue) {
      final theme = ShadTheme.of(context);
      final colors = theme.colorScheme;
      String labelOf(String value) =>
          options.firstWhere((o) => o.$1 == value, orElse: () => options.first).$2;
      return KeyedSubtree(
        key: Key('select-$key'),
        child: ShadSelect<String>(
          key: ValueKey('select-$key-value-$selectedValue'),
          initialValue: selectedValue,
          options: [
            for (final (value, label) in options)
              ShadOption(
                key: Key('choice-$key-$value'),
                value: value,
                // 下拉选中色 accent（仓库主人 2026-12-07 裁定；
                // shadcn 默认 optionTheme.selectedBackgroundColor 为 null）。
                selectedBackgroundColor: colors.accent,
                child: Text(label, style: theme.textTheme.p),
              ),
          ],
          selectedOptionBuilder: (context, value) =>
              Text(labelOf(value), style: theme.textTheme.p),
          onChanged: (v) {
            if (v != null) onPick(v);
          },
          // 高 32 = 文本 20 + 上下 5 + 边框 2；5 不在 4px 栅格上。
          // optical：下拉触发器与输入框同高（UI-SET-2/4 高 32）。
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space3,
            vertical: 5,
          ),
          decoration: ShadDecoration(
            color: colors.custom['surfaceHigh'],
            border: ShadBorder.all(
              color: colors.input,
              width: 1,
              radius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusControl),
              ),
            ),
            focusedBorder: ShadBorder.all(
              color: colors.primary,
              width: 1,
              radius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusControl),
              ),
            ),
            secondaryBorder: ShadBorder.all(width: 0),
            secondaryFocusedBorder: ShadBorder.all(width: 0),
          ),
        ),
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

  // —— 快捷键（UI-SET-11 / UI-SET-12）——

  /// 「快速入口」行：左标签与说明，右描边按钮显示当前组合；行尾「恢复默认」
  /// 仅在当前不是默认组合时渲染。组合存 local_meta（QuickEntryHotkey.metaKey）。
  Widget _quickEntryRow() {
    return FutureBuilder<String?>(
      future: widget.db.metaGet(QuickEntryHotkey.metaKey),
      builder: (context, snap) {
        final encoded = snap.data ?? QuickEntryHotkey.defaultComboEncoded;
        final combo =
            HotkeyCombo.tryParse(encoded) ?? HotkeyCombo.defaultCombo;
        return _row(
          key: const Key('settings-row-quickEntryHotkey'),
          title: '快速入口',
          description: _descText(_hintQuickEntry),
          control: _QuickEntryRecorder(
            key: const Key('hotkeyRecorder'),
            hotkey: _hotkey,
            combo: combo,
            isDefault: encoded == QuickEntryHotkey.defaultComboEncoded,
            /// UI-SET-11/12：合法组合立即生效并保存；返回 false = 被占用，
            /// 不保存、原组合保持可用（toast 在页面出）。
            onCapture: (newEncoded) async {
              final ok = _hotkey.apply(newEncoded);
              if (!ok) {
                if (mounted) setState(() => _hotkeyOccupied = true);
                return false;
              }
              await _saveMeta(QuickEntryHotkey.metaKey, newEncoded);
              if (mounted) setState(() {});
              return true;
            },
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
              // UI-TAG-3：组行加粗。
              style: theme.textTheme.small.copyWith(
                color: isGroup
                    ? colors.foreground
                    : colors.mutedForeground,
                fontWeight: isGroup ? FontWeight.w600 : null,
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

/// 录制控件（UI-SET-11 / UI-SET-12）：描边按钮显示当前组合；点按进入录制态
/// （文案变「按下新的组合键…」，本控件挂焦点消费按键，不传给其他控件）。
/// 按出合法组合立即回调 [onCapture] 保存生效；组合不含修饰键时按钮下方出
/// caption 灰字提示、不保存；Esc 退出录制并保持原组合；行尾「恢复默认」
/// 仅在当前不是默认组合时渲染。
/// 录制期间临时注销全局热键（suspend），这样原组合也能被录成新组合；
/// 退出时 resume 恢复原组合、捕获成功则 cancelSuspend 丢弃。
class _QuickEntryRecorder extends StatefulWidget {
  final QuickEntryHotkey hotkey;
  final HotkeyCombo combo;
  final bool isDefault;
  final Future<bool> Function(String encoded) onCapture;

  const _QuickEntryRecorder({
    super.key,
    required this.hotkey,
    required this.combo,
    required this.isDefault,
    required this.onCapture,
  });

  @override
  State<_QuickEntryRecorder> createState() => _QuickEntryRecorderState();
}

class _QuickEntryRecorderState extends State<_QuickEntryRecorder> {
  bool _recording = false;
  bool _invalid = false;
  final _heldModifiers = <LogicalKeyboardKey>{};
  final _focus = FocusNode();

  @override
  void dispose() {
    if (_recording) widget.hotkey.resume();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    widget.hotkey.suspend();
    setState(() {
      _recording = true;
      _invalid = false;
      _heldModifiers.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _stop({required bool keepOriginal}) {
    if (keepOriginal) {
      widget.hotkey.resume();
    } else {
      widget.hotkey.cancelSuspend();
    }
    if (mounted) {
      _focus.unfocus();
      setState(() {
        _recording = false;
        _invalid = false;
        _heldModifiers.clear();
      });
    }
  }

  Future<void> _capture(HotkeyCombo combo) async {
    final encoded = combo.encode();
    final ok = await widget.onCapture(encoded);
    _stop(keepOriginal: !ok);
  }

  /// UI-SET-11：录制态吃掉所有按键（不传给其他控件）；Esc 退出并保持原组合。
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _stop(keepOriginal: true);
      return KeyEventResult.handled;
    }
    if (HotkeyCombo.isModifier(key)) {
      if (event is KeyDownEvent) _heldModifiers.add(key);
      if (event is KeyUpEvent) _heldModifiers.remove(key);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent) {
      final combo = HotkeyCombo.fromCapture(_heldModifiers, key);
      if (combo == null || !combo.isValid) {
        // UI-SET-12：不含修饰键（或键不可映射）不保存，出提示，继续录制。
        setState(() => _invalid = true);
        return KeyEventResult.handled;
      }
      _capture(combo);
      return KeyEventResult.handled;
    }
    return KeyEventResult.handled;
  }

  Future<void> _reset() async {
    await widget.onCapture(QuickEntryHotkey.defaultComboEncoded);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final button = TopBarButton(
      keyName: 'hotkeyRecord',
      label: _recording ? '按下新的组合键…' : widget.combo.label(),
      onTap: _recording ? null : _start,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              button,
              if (_invalid) ...[
                const SizedBox(height: 2),
                Text(
                  key: const Key('hotkeyModifierHint'),
                  '需要至少一个修饰键加一个普通键',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!widget.isDefault) ...[
          const SizedBox(width: AppTokens.space2),
          ShadButton.ghost(
            key: const Key('hotkeyReset'),
            height: AppTokens.topBarControlHeight,
            onPressed: _recording ? null : _reset,
            child: Text('恢复默认', style: theme.textTheme.small),
          ),
        ],
      ],
    );
  }
}
