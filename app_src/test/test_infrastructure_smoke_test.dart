import 'package:dukan/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('test harness can load core Dukan model types', () {
    final item = Item('i1', 'Tea', 100, 80, 4);
    expect(item.name, 'Tea');
    expect(item.code, isEmpty);
  });
}
