import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../tokens.dart';

/// 是否运行在有窗口概念的平台（Windows 桌面）。
/// window_manager 相关操作与自绘标题栏仅在此为 true 时生效。
final bool isWindowPlatform = Platform.isWindows;

/// 标题栏（01-行动 页：40,36 1440x40 #F7F7F9）：左 logo 20px @54,46 +「Mono Task」
/// 14/600 #6B6F76 @82,44；右窗口控制三键 32x28 紧贴窗口右缘。
/// 隐藏了 Windows 原生标题栏，拖动 / 双击最大化 / 关闭需自绘。
class TitleBar extends StatelessWidget {
  const TitleBar({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      key: const Key('titlebar'),
      height: AppTokens.titleBarHeight,
      child: Row(
        children: [
          const SizedBox(width: 14),
          const _BrandMark(size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => windowManager.startDragging(),
              onDoubleTap: () async {
                if (await windowManager.isMaximized()) {
                  windowManager.unmaximize();
                } else {
                  windowManager.maximize();
                }
              },
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Mono Task',
                  style: theme.textTheme.h4.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ),
          ),
          if (isWindowPlatform) ...[
            const _WindowButton(
              key: Key('titlebar-minimize'),
              icon: LucideIcons.minus,
              action: _WindowAction.minimize,
            ),
            const _WindowButton(
              key: Key('titlebar-maximize'),
              icon: LucideIcons.square,
              action: _WindowAction.maximize,
            ),
            const _WindowButton(
              key: Key('titlebar-close'),
              icon: LucideIcons.x,
              action: _WindowAction.close,
            ),
          ],
        ],
      ),
    );
  }
}

/// 品牌标记：深蓝圆环 + 陶土色圆点（design/monotask-app-icon.svg）。
class _BrandMark extends StatelessWidget {
  final double size;
  const _BrandMark({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BrandMarkPainter()),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringRadius = size.width * (281 / 1024);
    final ringWidth = size.width * (72 / 1024);
    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth
        ..color = AppColorsLight.brandNavy,
    );
    canvas.drawCircle(
      center,
      size.width * (79 / 1024),
      Paint()..color = AppColorsLight.brandOrange,
    );
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => false;
}

enum _WindowAction { minimize, maximize, close }

/// 窗口控制键：32 宽、占满标题栏高；hover 高亮，关闭键 hover 泛红（Windows 惯例）。
class _WindowButton extends StatelessWidget {
  final IconData icon;
  final _WindowAction action;

  const _WindowButton({super.key, required this.icon, required this.action});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      width: 32,
      height: AppTokens.titleBarHeight,
      child: ShadIconButton.ghost(
        width: 32,
        height: AppTokens.titleBarHeight,
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 14, color: theme.colorScheme.mutedForeground),
        hoverBackgroundColor: action == _WindowAction.close
            ? const Color(0xFFE81123)
            : theme.colorScheme.custom['surfaceHigh'],
        hoverForegroundColor: action == _WindowAction.close
            ? const Color(0xFFFFFFFF)
            : null,
        onPressed: () => switch (action) {
          _WindowAction.minimize => windowManager.minimize(),
          _WindowAction.maximize => _toggleMaximize(),
          _WindowAction.close => windowManager.close(),
        },
      ),
    );
  }

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }
}
