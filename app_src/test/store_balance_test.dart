import 'package:dukan/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('customer balance read does not mutate the ledger', () {
    final store = Store();
    store.ledger.addAll([
      Entry('e1', 'c1', true, 500, 1, 'credit'),
      Entry('e2', 'c1', false, 100, 2, 'payment'),
    ]);

    final before = store.balance('c1');
    final entryIdsBefore = store.ledger.map((entry) => entry.id).toList();
    final after = store.balance('c1');

    expect(before, 400.0);
    expect(after, before);
    expect(store.ledger.map((entry) => entry.id).toList(), entryIdsBefore);
  });
}
