import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// UI-SHELL-19：应用图标 ico 的尺寸表回归。
/// ico 由 tool/make_app_icon.py 从 docs/ui/design/monotask-app-icon.svg
/// 生成，必须恰好含 16、24、32、48、64、128、256 七个尺寸。
void main() {
  test('UI-SHELL-19：应用图标 ico 含 16/24/32/48/64/128/256 七个尺寸', () {
    final bytes =
        File('windows/runner/resources/app_icon.ico').readAsBytesSync();
    expect(bytes.length, greaterThan(6));
    // ICONDIR：保留字段 u16 必须为 0，类型 u16 必须为 1（图标）。
    expect(bytes[0] + (bytes[1] << 8), 0, reason: 'ico 保留字段必须为 0');
    expect(bytes[2] + (bytes[3] << 8), 1, reason: 'ico 类型必须是 1（图标）');
    final count = bytes[4] + (bytes[5] << 8);
    const expectedSizes = {16, 24, 32, 48, 64, 128, 256};
    final sizes = <int>{};
    for (var i = 0; i < count; i++) {
      final off = 6 + 16 * i;
      // 宽高各占 1 字节，0 表示 256。
      int dim(int b) => b == 0 ? 256 : b;
      final w = dim(bytes[off]);
      final h = dim(bytes[off + 1]);
      expect(w, h, reason: '第 $i 帧宽 $w 与高 $h 不一致');
      final dataLength = bytes[off + 8] +
          (bytes[off + 9] << 8) +
          (bytes[off + 10] << 16) +
          (bytes[off + 11] << 24);
      final dataOffset = bytes[off + 12] +
          (bytes[off + 13] << 8) +
          (bytes[off + 14] << 16) +
          (bytes[off + 15] << 24);
      expect(dataOffset + dataLength, lessThanOrEqualTo(bytes.length),
          reason: '第 $i 帧（$w px）数据越界');
      sizes.add(w);
    }
    expect(count, expectedSizes.length, reason: 'ico 应恰好 7 帧');
    expect(sizes, expectedSizes);
  });
}
