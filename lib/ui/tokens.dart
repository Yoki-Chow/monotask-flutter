import 'package:flutter/widgets.dart';

/// 设计 token。唯一事实源是 design/pages/ 的 drawio XML：
/// 色板来自 00-总览.drawio，全局参数来自 13-交互状态.drawio，
/// 几何常量取自各基础页的元素坐标（每项旁注明出处页与坐标）。
/// 页面 XML 里出现的 10.5 / 11.5 / 12.5 / 13.5 是画布半像素值，
/// 按 13-交互状态的封闭字阶归档：≤ 11.5 → 12，12.5 / 13.5 → 14。
abstract final class AppTokens {
  // ---- 字阶（13-交互状态：字阶 12 / 14 / 18 / 20 / 28） ----
  static const double caption = 12;
  static const double body = 14;
  static const double subtitleLarge = 18;
  static const double subtitle = 20;
  static const double title = 28;

  // 行高取自页面文本框高度：标题 34（01-行动 318,100 420x34）、
  // 正文 20（366,312 594x20）、说明 16（366,334 594x16）。
  static const double captionHeight = 16;
  static const double bodyHeight = 20;
  static const double subtitleLargeHeight = 26;
  static const double subtitleHeight = 28;
  static const double titleHeight = 34;

  // ---- 圆角（13-交互状态：圆角 4 / 8 / 12 / 全圆） ----
  static const double radiusControl = 4;
  static const double radiusContainer = 8;
  static const double radiusOverlay = 12;

  // ---- 间距（4px 栅格） ----
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;
  static const double space8 = 32;

  // ---- 壳层几何（01-行动 页坐标，窗口 1440x900 @ 40,36） ----
  /// 标题栏高：40,36 1440x40。
  static const double titleBarHeight = 40;
  /// 侧栏展开宽：40,76 244x860。
  static const double sidebarWidth = 244;
  /// 侧栏折叠宽：行动-折叠边栏 页内容起点 x=138，减窗口左缘 40 与页边距 32。
  static const double sidebarCollapsedWidth = 64;
  /// 侧栏项内缩：选中底 52,100 220x38，距侧栏左缘 12。
  static const double sidebarInset = 12;
  /// 一级导航项高 / 节距：100→142，行高 38。
  static const double sidebarItemHeight = 38;
  static const double sidebarItemPitch = 42;
  /// 二级项高 / 节距：88,300 140x32，300→334。
  static const double sidebarSubItemHeight = 32;
  static const double sidebarSubItemPitch = 34;
  /// 分区内容区滚动上限（UI-SHELL-18，2026-12-08 修订）：按该分区的行高
  /// 算足 5 行 = 4 个节距 + 1 个行高。38 号行 4*42+38=206，二级 32 号行
  /// 4*34+32=168。不写死像素值；「沉淀」固定五行永不超出，不设滚动区。
  static double sidebarSectionMaxHeight(double rowHeight, double pitch) =>
      4 * pitch + rowHeight;
  /// 窗口控制键：1384,42 32x28，三键紧贴窗口右缘（命中区拉满标题栏高）。
  static const double windowButtonWidth = 32;
  static const double windowButtonHeight = 28;

  // ---- 内容区 ----
  /// 四边留白 32（13-交互状态）。上边距取标题 y=100 减标题栏底 76 = 24。
  static const double pagePaddingHorizontal = 32;
  static const double pagePaddingTop = 24;
  /// 顶栏控件高 32（搜索框 894,104 260x32）。
  static const double topBarControlHeight = 32;
  /// 页内搜索框宽 260（13-交互状态）。
  static const double searchFieldWidth = 260;
  /// 筛选行高 28（13-交互状态；行动 12 tab 316,180 92x28）。
  static const double filterRowHeight = 28;
  /// 任务行高 54–58（13-交互状态）。
  static const double taskRowHeight = 58;
  /// 详情侧栏宽：行动-已选中 页列表右缘 1182，详情文字起点 1272，
  /// 右缘 1448；按 32 内边距反推面板宽 240。13-交互状态写 192，取页面稿。
  static const double detailPanelWidth = 240;
  /// 详情面板拖宽上限（shell.md UI-SHELL-6：240 到 600）。
  static const double detailPanelMaxWidth = 600;
  static const double detailPanelGap = 32;
  /// 批量面板宽 118（13-交互状态）。
  static const double batchPanelWidth = 118;

  // ---- 响应式断点（14-响应式） ----
  /// ≤ 1200：侧栏自动折叠，详情面板收起，列表占满内容宽。
  static const double breakpointCompact = 1200;
  /// ≤ 900：头部精简，分段控件隐藏，主按钮缩短。
  static const double breakpointMinimal = 900;

  // ---- 设置页（docs/ui/windows/settings.md，数值来自 2026-12-06 Cursor 设置页实测） ----
  /// 左分类栏宽（UI-SET-1）。
  static const double settingsCategoryBarWidth = 268;
  /// 内容列最大宽（UI-SET-1）。
  static const double settingsContentMaxWidth = 788;
  /// 内容列上留白（UI-SET-1）。
  static const double settingsContentTopPadding = 64;
  /// 分类项高（UI-SET-13）。
  static const double settingsCategoryItemHeight = 34;
  /// 设置行高（UI-SET-17）。
  static const double settingsRowHeight = 70;

  // ---- 组件规格（13-交互状态） ----
  /// 开关轨道 38x22，滑块 18x18。
  static const double switchTrackWidth = 38;
  static const double switchTrackHeight = 22;
  static const double switchThumbSize = 18;
  /// 复选框点击区域 ≥ 32x32。
  static const double checkboxHitSize = 32;
  /// 行首完成圈 / 多选方框的可视尺寸。
  static const double rowLeadingSize = 18;
}

/// 浅色色板（00-总览 色板 + 01-行动 / 04-项目 / 05-沉淀 页实际用色）。
abstract final class AppColorsLight {
  static const background = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF1C1C1E);
  static const card = Color(0xFFFFFFFF);
  static const popover = Color(0xFFFFFFFF);

  static const primary = Color(0xFF2B63D9);
  static const primaryForeground = Color(0xFFFFFFFF);
  static const secondary = Color(0xFFF2F2F6);
  static const secondaryForeground = Color(0xFF1C1C1E);
  static const muted = Color(0xFFF2F2F6);
  static const mutedForeground = Color(0xFF6B6F76);
  static const accent = Color(0xFFEAF1FF);
  static const accentForeground = Color(0xFF2B63D9);
  static const destructive = Color(0xFFD93036);
  static const destructiveForeground = Color(0xFFFFFFFF);
  static const border = Color(0xFFE9EAEE);
  static const input = Color(0xFFE3E3E9);
  static const ring = Color(0xFF2B63D9);
  static const selection = Color(0x332B63D9);

  /// 标题栏与侧栏底色：40,36 1440x40 与 40,76 244x860 均 #F7F7F9。
  static const surfaceLow = Color(0xFFF7F7F9);
  /// 输入框 / 次级按钮底色：894,104 260x32 #F2F2F6。
  static const surfaceHigh = Color(0xFFF2F2F6);
  /// 列表行分隔线色。
  static const divider = Color(0xFFF2F2F6);
  static const borderStrong = Color(0xFFD9DAE0);
  /// 占位 / 时间戳等最弱文字：#8A8D96。
  static const textFaint = Color(0xFF8A8D96);
  static const accentSoft = Color(0xFFEAF1FF);
  static const accentBorder = Color(0xFFC7D8FF);
  static const dangerSoft = Color(0xFFFDECEC);
  /// 回收站「2 天后清除」红字。
  static const dangerText = Color(0xFFB3261E);
  static const success = Color(0xFF22803C);
  static const successSoft = Color(0xFFE7F6F4);
  /// 「已等 3 天」琥珀文字。
  static const warning = Color(0xFF9A6D00);
  /// 未来可能会（沉淀分区色）。
  static const someday = Color(0xFF7A5AF8);
  static const somedaySoft = Color(0xFFF1EDFE);
  /// 参考资料（沉淀分区色）。
  static const reference = Color(0xFF0F8A7D);
  /// 品牌色（00-总览，仅图标 / 启动画面用）。
  static const brandNavy = Color(0xFF1A3446);
  static const brandCream = Color(0xFFEFECE1);
  static const brandOrange = Color(0xFFB64B29);
}

/// 深色色板（12-深色主题 5 页实际用色；surface 翻转，accent 提亮至 #4C8DFF）。
abstract final class AppColorsDark {
  static const background = Color(0xFF232529);
  static const foreground = Color(0xFFE8E9EC);
  static const card = Color(0xFF26282D);
  static const popover = Color(0xFF2A2D33);

  static const primary = Color(0xFF4C8DFF);
  static const primaryForeground = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF2A2D33);
  static const secondaryForeground = Color(0xFFE8E9EC);
  static const muted = Color(0xFF2A2D33);
  static const mutedForeground = Color(0xFFA6A9AF);
  static const accent = Color(0xFF1E2F4D);
  static const accentForeground = Color(0xFF4C8DFF);
  static const destructive = Color(0xFFE5646A);
  static const destructiveForeground = Color(0xFFFFFFFF);
  static const border = Color(0xFF3A3D44);
  static const input = Color(0xFF3A3D44);
  static const ring = Color(0xFF4C8DFF);
  static const selection = Color(0x404C8DFF);

  static const surfaceLow = Color(0xFF1F2126);
  static const surfaceHigh = Color(0xFF2A2D33);
  static const divider = Color(0xFF2E3136);
  static const borderStrong = Color(0xFF45484F);
  static const textFaint = Color(0xFF7C7F86);
  static const accentSoft = Color(0xFF1E2F4D);
  static const accentBorder = Color(0xFF2F4A7A);
  static const dangerSoft = Color(0xFF3A2426);
  static const dangerText = Color(0xFFE5646A);
  static const success = Color(0xFF4CB782);
  static const successSoft = Color(0xFF1E3634);
  static const warning = Color(0xFFE0A63D);
  static const someday = Color(0xFFA58BFF);
  static const somedaySoft = Color(0xFF2C2440);
  static const reference = Color(0xFF3DBDAF);
  static const brandNavy = Color(0xFF1A3446);
  static const brandCream = Color(0xFFEFECE1);
  static const brandOrange = Color(0xFFB64B29);
}

/// 色板中「主色族以外」的扩展角色，放进 ShadColorScheme.custom，
/// 以 `ShadTheme.of(context).colorScheme.custom['surfaceLow']` 读取。
const appCustomColorKeys = [
  'surfaceLow',
  'surfaceHigh',
  'divider',
  'borderStrong',
  'textFaint',
  'accentSoft',
  'accentBorder',
  'dangerSoft',
  'dangerText',
  'success',
  'successSoft',
  'warning',
  'someday',
  'somedaySoft',
  'reference',
];
