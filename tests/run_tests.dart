import '../app_src/catalog.dart';
import '../app_src/payment_parse.dart';
import '../app_src/voice_parse.dart';

void expect(bool cond, String msg) {
  if (!cond) throw AssertionError('FAIL: $msg');
}

void testVoiceParse() {
  final items = [
    const PItem('1', 'Chawal (kg)'),
    const PItem('2', 'Aata (kg)'),
    const PItem('3', 'Chini (kg)'),
    const PItem('4', 'Door Mat'),
    const PItem('5', 'Dudh (pkt)'),
  ];
  final custs = [
    const PItem('c1', 'Ramesh Kumar'),
    const PItem('c2', 'Sunita Devi'),
  ];

  // Basic Hindi/Hinglish udhaar order
  final r1 = parseVoice('Ramesh ko 2 kilo chawal udhaar', items, custs);
  expect(r1.credit == true, 'r1 should be credit');
  expect(r1.custId == 'c1', 'r1 custId should be c1');
  expect(r1.lines.length == 1 && r1.lines.first.id == '1' && r1.lines.first.q == 2.0, 'r1 should have 2 chawal');

  // Regression: "door" must NOT trigger udhaar (old t.sk == 'DR' bug)
  final r2 = parseVoice('1 door mat', items, custs);
  expect(r2.credit == false, 'r2 door mat should not be credit');
  expect(r2.lines.length == 1 && r2.lines.first.id == '4', 'r2 should match Door Mat');

  // Hindi Devanagari udhaar + quantity
  final r3 = parseVoice('Ramesh \u0915\u094B 500 \u0917\u094D\u0930\u093E\u092E \u091A\u093E\u0935\u0932 \u0909\u0927\u093E\u0930', items, custs);
  expect(r3.credit == true, 'r3 Hindi udhaar should be credit');
  expect(r3.lines.length == 1 && (r3.lines.first.q - 0.5).abs() < 0.001, 'r3 should be 0.5 kg chawal');

  // English alias mapping (rice -> chawal, sugar -> chini, milk -> dudh)
  final r4 = parseVoice('2kg rice and 1 packet milk', items, custs);
  expect(r4.credit == false, 'r4 should not be credit');
  expect(r4.lines.length == 2, 'r4 should have 2 items');

  // Half / aadha
  final r5 = parseVoice('aadha kilo chini', items, custs);
  expect(r5.lines.length == 1 && r5.lines.first.id == '3' && r5.lines.first.q == 0.5, 'r5 should be 0.5 chini');

  // Customer matching without credit
  final r6 = parseVoice('Sunita 5kg atta', items, custs);
  expect(r6.custId == 'c2', 'r6 should match Sunita');
  expect(r6.lines.length == 1 && r6.lines.first.id == '2' && r6.lines.first.q == 5.0, 'r6 should be 5 aata');

  // Devanagari item name matching
  final hiItems = [
    const PItem('h1', '\u091A\u093E\u0935\u0932'),
    const PItem('h2', '\u091A\u0940\u0928\u0940'),
  ];
  final r7 = parseVoice('2 \u0915\u093F\u0932\u094B \u091A\u093E\u0935\u0932 \u0914\u0930 1 \u0915\u093F\u0932\u094B \u091A\u0940\u0928\u0940', hiItems, custs);
  expect(r7.lines.length == 2, 'r7 should match 2 Devanagari items, got ${r7.lines.length}');
  expect(r7.lines.first.id == 'h1' && r7.lines.first.q == 2.0, 'r7 first item should be 2 kg chawal');
  expect(r7.lines.last.id == 'h2' && r7.lines.last.q == 1.0, 'r7 second item should be 1 kg chini');
}

void testPaymentParse() {
  final custs = [
    const PItem('c1', 'Ramesh Kumar'),
    const PItem('c2', 'Priya Sharma'),
  ];

  // Incoming UPI SMS
  final p1 = parsePayment('Your a/c is credited by Rs. 500.00 from RAMESH KUMAR on 24-Dec. UPI Ref 123456.');
  expect(p1 != null, 'p1 should parse');
  expect(p1!.incoming == true, 'p1 should be incoming');
  expect(p1.amount == 500.0, 'p1 amount should be 500');
  final rank1 = rankCustomers(p1, custs);
  expect(rank1.isNotEmpty && rank1.first.key == 'c1', 'p1 should rank Ramesh first');

  // Outgoing debit SMS
  final p2 = parsePayment('Rs 250 debited from your account paid to Priya Sharma.');
  expect(p2 != null, 'p2 should parse');
  expect(p2!.incoming == false, 'p2 should be outgoing');

  // Rupee symbol notification
  final p3 = parsePayment('Priya Sharma paid you ₹1,250 via GPay');
  expect(p3 != null, 'p3 should parse');
  expect(p3!.incoming == true && p3.amount == 1250.0, 'p3 should be incoming 1250');
  final rank3 = rankCustomers(p3, custs);
  expect(rank3.isNotEmpty && rank3.first.key == 'c2', 'p3 should rank Priya first');

  // Trailing currency + CR short code
  final p4 = parsePayment('750.50 Rs Cr from Ramesh Kumar via UPI');
  expect(p4 != null, 'p4 should parse trailing Rs');
  expect(p4!.incoming == true && (p4.amount - 750.5).abs() < 0.01, 'p4 should be incoming 750.50');

  // Invalid text
  expect(parsePayment('Hello good morning') == null, 'non-payment text should return null');
}

void testCatalog() {
  expect(catalog.isNotEmpty, 'catalog should not be empty');
  var total = 0;
  for (final g in catalog) {
    expect(g.title.isNotEmpty, 'group title should not be empty');
    expect(g.items.isNotEmpty, 'group ${g.title} should have items');
    total += g.items.length;
  }
  expect(total >= 150, 'catalog should have at least 150 items, got $total');
}

void main() {
  testVoiceParse();
  testPaymentParse();
  testCatalog();
  print('All tests passed!');
}
