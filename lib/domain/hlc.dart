import 'dart:math';

import 'app_clock.dart';

/// 混合逻辑时钟。序列化为定宽字符串，字典序比较等于逻辑序比较，
/// 这是同步侧 LWW 与增量游标的唯一依据（contracts/schema.md）。
///
/// 格式：{millis 16 位零填充}-{counter 5 位零填充}-{nodeId 8 位小写十六进制}
class Hlc implements Comparable<Hlc> {
  static const _millisWidth = 16;
  static const _counterWidth = 5;
  static const _nodeIdWidth = 8;

  final int millis;
  final int counter;
  final String nodeId;

  Hlc(this.millis, this.counter, this.nodeId) {
    if (millis < 0 || counter < 0 || counter > 99999) {
      throw ArgumentError('millis/counter out of range: $millis/$counter');
    }
    final re = RegExp('^[0-9a-f]{$_nodeIdWidth}\$');
    if (!re.hasMatch(nodeId)) {
      throw ArgumentError('nodeId must be $_nodeIdWidth lowercase hex chars');
    }
  }

  String get value =>
      '${millis.toString().padLeft(_millisWidth, '0')}'
      '-${counter.toString().padLeft(_counterWidth, '0')}-$nodeId';

  static Hlc parse(String value) {
    final parts = value.split('-');
    if (parts.length != 3) {
      throw FormatException('bad hlc: $value');
    }
    return Hlc(int.parse(parts[0]), int.parse(parts[1]), parts[2]);
  }

  @override
  int compareTo(Hlc other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is Hlc && value == other.value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// 单进程单调发号器：同一毫秒内自增 counter，物理时钟回拨时维持单调。
class HlcClock {
  final String nodeId;
  final int Function() _physicalMillis;

  Hlc? _last;

  HlcClock(this.nodeId, {int Function()? physicalMillis})
    : _physicalMillis = physicalMillis ?? _defaultPhysicalMillis {
    Hlc(0, 0, nodeId);
  }

  static int _defaultPhysicalMillis() => appNow().millisecondsSinceEpoch;

  Hlc tick() {
    final now = _physicalMillis();
    final last = _last;
    final Hlc next;
    if (last == null || now > last.millis) {
      next = Hlc(now, 0, nodeId);
    } else {
      next = Hlc(last.millis, last.counter + 1, nodeId);
    }
    _last = next;
    return next;
  }

  static String randomNodeId([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
  }
}
