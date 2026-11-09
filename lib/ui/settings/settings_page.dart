import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';

/// 设置页：外观 / 收集偏好 / 回收站周期 / 归档方式 / 回顾周期。
/// 标签管理与导出为占位（tags.md / settings.md 其余子功能后续落地）。
class SettingsPage extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<ThemeMode> themeMode;

  const SettingsPage({super.key, required this.db, required this.themeMode});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ListView(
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
        ]),
        _card('标签与导出', [
          Text('标签管理、Markdown 导出将在后续版本提供。', style: theme.textTheme.muted),
        ]),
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
}
