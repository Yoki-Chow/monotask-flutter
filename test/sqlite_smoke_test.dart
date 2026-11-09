import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('host test can open in-memory sqlite3 and run a query', () {
    final db = sqlite3.openInMemory();
    final version = db.select('select sqlite_version() as v').first['v'] as String;
    db.dispose();
    expect(version, isNotEmpty);
  });
}
