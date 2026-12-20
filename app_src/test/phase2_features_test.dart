import 'package:flutter_test/flutter_test.dart';
import 'package:dukan/main.dart';

void main() {
  group('Phase 2 voice entry', () {
    final items = [
      Item('milk', 'Milk', 30, 20, 10),
      Item('rice', 'Rice', 60, 45, 20),
    ];
    test('matches a spoken item with quantity before its name', () {
      expect(parseVoiceCart('2 milk', items), {'milk': 2.0});
    });
    test('defaults quantity to one and supports quantity after name', () {
      expect(parseVoiceCart('milk 3', items), {'milk': 3.0});
      expect(parseVoiceCart('rice', items), {'rice': 1.0});
    });
    test('ignores unknown products and non-positive quantities', () {
      expect(parseVoiceCart('unknown item', items), isEmpty);
      expect(parseVoiceCart('0 milk', items), isEmpty);
    });
  });

  group('Phase 2 auto reorder', () {
    test('does not suggest reorder for untracked items', () {
      final item = Item('x', 'Loose item', 10, 5, 0, track: false);
      expect(suggestedReorderQty(item, []), 0);
    });
    test('suggests top-up for a low-stock item without sales history', () {
      final item = Item('x', 'Tea', 10, 5, 1, low: 3);
      expect(suggestedReorderQty(item, []), 5);
    });
    test('uses recent sold quantities to estimate a 14-day target', () {
      final item = Item('x', 'Milk', 10, 5, 2, low: 1);
      final now = DateTime.now().millisecondsSinceEpoch;
      final sale = Sale('s', now, 40, 0, 'Milk x4', lines: [Line('x', 'Milk', 4, 40, 4)]);
      expect(suggestedReorderQty(item, [sale]), 0);
    });
  });
}
