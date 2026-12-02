import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/main.dart';

void main() {
  group('dbPathOverride', () {
    test('取 --db= 后面的路径', () {
      expect(
        dbPathOverride([r'--db=C:\audit\monotask-audit.sqlite']),
        r'C:\audit\monotask-audit.sqlite',
      );
    });

    test('没有 --db= 返回 null', () {
      expect(dbPathOverride(['--a11y']), isNull);
      expect(dbPathOverride(const []), isNull);
    });
  });

  test('defaultDbFile 落在应用数据目录下', () {
    final dir = Directory(r'C:\Users\x\AppData\Roaming\dev.monotask\monotask');
    final file = defaultDbFile(dir);
    expect(file.parent.path, dir.path);
    expect(file.uri.pathSegments.last, 'monotask.sqlite');
  });
}
