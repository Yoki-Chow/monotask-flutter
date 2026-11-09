import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/hlc.dart';

void main() {
  test('format is fixed-width, parse round-trips', () {
    final h = Hlc(1769931245123, 42, 'a1b2c3d4');
    expect(h.value, '0001769931245123-00042-a1b2c3d4');
    expect(Hlc.parse(h.value), h);
  });

  test('lexicographic string order matches logical order', () {
    final samples = <Hlc>[
      Hlc(100, 0, 'aaaaaaaa'),
      Hlc(100, 1, 'aaaaaaaa'),
      Hlc(100, 1, 'bbbbbbbb'),
      Hlc(101, 0, '00000000'),
      Hlc(1769931245123, 99999, 'ffffffff'),
    ]..shuffle();
    final byString = [...samples]
      ..sort((a, b) => a.value.compareTo(b.value));
    final byLogic = [...samples]..sort((a, b) => a.compareTo(b));
    for (var i = 0; i < samples.length; i++) {
      expect(byString[i], byLogic[i], reason: 'position $i diverges');
    }
  });

  test('tick is monotonic inside one millisecond and across clock rollback', () {
    var physical = 5000;
    final clock = HlcClock('a1b2c3d4', physicalMillis: () => physical);

    final first = clock.tick();
    expect(first.millis, 5000);
    expect(first.counter, 0);

    final second = clock.tick();
    expect(second.millis, 5000);
    expect(second.counter, 1);

    physical = 4000; // 物理时钟回拨，不得倒退
    final third = clock.tick();
    expect(third.millis, 5000);
    expect(third.counter, 2);
    expect(third.value.compareTo(second.value), greaterThan(0));
  });

  test('rejects malformed values', () {
    expect(() => Hlc(100, 0, 'SHORT'), throwsArgumentError);
    expect(() => Hlc(100, 0, 'A1B2C3D4'), throwsArgumentError);
    expect(() => Hlc(100, 100000, 'a1b2c3d4'), throwsArgumentError);
    expect(() => Hlc.parse('nope'), throwsFormatException);
  });
}
