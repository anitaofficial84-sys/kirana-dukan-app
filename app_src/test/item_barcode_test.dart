import 'dart:convert';

import 'package:dukan/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Item barcode compatibility', () {
    test('legacy item without barcode loads with an empty barcode', () {
      final item = Item.fromJson({
        'id': 'old-1',
        'name': 'Rice',
        'price': 50,
        'cost': 40,
        'stock': 10,
        'track': true,
        'low': 3,
      });

      expect(item.barcode, isEmpty);
      expect(Item.fromJson(item.toJson()).barcode, isEmpty);
    });

    test('barcode survives item JSON round trip', () {
      final item = Item('new-1', 'Milk', 30, 25, 8, barcode: '8901234567890');
      final restored = Item.fromJson(jsonDecode(jsonEncode(item.toJson())) as Map<String, dynamic>);

      expect(restored.barcode, '8901234567890');
    });

    test('legacy backup restores items without barcode data', () {
      final snapshot = Snap.parse(jsonEncode({
        'items': [
          {'id': 'old-2', 'name': 'Soap', 'price': 20, 'cost': 15, 'stock': 5}
        ],
        'custs': [],
        'ledger': [],
        'sales': [],
      }));

      expect(snapshot.items.single.barcode, isEmpty);
    });

    test('store finds a linked barcode and ignores blank scans', () {
      final store = Store();
      store.items.add(Item('p-1', 'Tea', 100, 80, 4, barcode: '8901111111111'));

      expect(store.itemByBarcode('8901111111111')?.id, 'p-1');
      expect(store.itemByBarcode(' 8901111111111 ')?.id, 'p-1');
      expect(store.itemByBarcode(''), isNull);
    });
  });
}
