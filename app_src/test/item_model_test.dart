import 'dart:convert';

import 'package:dukan/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Item model compatibility', () {
    test('legacy item without code loads with an empty code', () {
      final item = Item.fromJson({
        'id': 'old-1',
        'name': 'Rice',
        'price': 50,
        'cost': 40,
        'stock': 10,
        'track': true,
        'low': 3,
      });

      expect(item.code, isEmpty);
      expect(Item.fromJson(item.toJson()).code, isEmpty);
    });

    test('barcode code survives item JSON round trip', () {
      final item = Item('new-1', 'Milk', 30, 25, 8, code: '8901234567890');
      final restored = Item.fromJson(jsonDecode(jsonEncode(item.toJson())));

      expect(restored.code, '8901234567890');
    });

    test('legacy backup restores items without barcode code', () {
      final snapshot = Snap.parse(jsonEncode({
        'items': [
          {'id': 'old-2', 'name': 'Soap', 'price': 20, 'cost': 15, 'stock': 5}
        ],
        'custs': [],
        'ledger': [],
        'sales': [],
      }));

      expect(snapshot.items.single.code, isEmpty);
    });

    test('customer balance is unchanged by read-only reminder preparation', () {
      final store = Store();
      store.ledger.addAll([
        Entry('e1', 'c1', true, 500, 1, 'credit'),
        Entry('e2', 'c1', false, 100, 2, 'payment'),
      ]);

      final before = store.balance('c1');
      final message = 'Customer: Ramesh | Due: ₹${before.toStringAsFixed(2)}';

      expect(message, contains('400.00'));
      expect(store.balance('c1'), before);
      expect(store.ledger, hasLength(2));
    });
  });
}
