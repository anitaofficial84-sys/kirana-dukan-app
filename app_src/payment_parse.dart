// Reads UPI / bank payment messages (SMS or PhonePe / GPay / Paytm notification text).
// Pure Dart (no Flutter), so it can be tested on its own.
import 'voice_parse.dart';

class PayParse {
  final double amount;
  final bool incoming;
  final List<String> names;
  const PayParse(this.amount, this.incoming, this.names);
}

String _cutName(String s) {
  final m = RegExp(
    r'\n|\(|\)|,|@|[0-9]|\.\s|\.$| ref| on | via | upi| at | to | vpa| in | your | for | using | txn| transaction| with | successfully| a/c| account',
    caseSensitive: false,
  ).firstMatch(s);
  final t = m == null ? s : s.substring(0, m.start);
  return t.trim();
}

PayParse? parsePayment(String raw) {
  final t = raw.replaceAll('\u20B9', ' Rs ');
  final am = RegExp(r'(?:\brs\.?|\binr|\brupees)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: false).firstMatch(t) ??
      RegExp(r'([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(?:rs\.?|inr|rupees)\b', caseSensitive: false).firstMatch(t);
  if (am == null) return null;
  final amount = double.tryParse(am[1]!.replaceAll(',', ''));
  if (amount == null || amount <= 0) return null;
  final low = t.toLowerCase();
  final out = RegExp(r'debited|you paid|paid to|sent to|withdrawn|transferred to|\bdr\b').hasMatch(low);
  final inc = !out && RegExp(r'credited|received|paid you|sent you|deposited|credit of|\bcr\b').hasMatch(low);

  final names = <String>[];
  for (final m in RegExp(r'\bfrom\s+', caseSensitive: false).allMatches(t)) {
    final n = _cutName(t.substring(m.end));
    if (n.length >= 2 && RegExp(r'[A-Za-z]').hasMatch(n)) names.add(n);
  }
  final pay = RegExp(r"([A-Za-z][A-Za-z.' ]{1,40}?)\s+(?:paid|sent)\s+you", caseSensitive: false).firstMatch(t);
  if (pay != null) {
    final ws = pay[1]!.trim().split(RegExp(r'\s+'));
    names.add(ws.sublist(ws.length > 3 ? ws.length - 3 : 0).join(' '));
  }
  for (final m in RegExp(r'([a-z0-9._\-]{3,})@[a-z]{2,}', caseSensitive: false).allMatches(t)) {
    for (final c in m[1]!.split(RegExp(r'[^A-Za-z]+'))) {
      if (c.length >= 3) names.add(c);
    }
  }
  for (final m in RegExp(r'upi/\d+/([A-Za-z][A-Za-z ]{1,40})', caseSensitive: false).allMatches(t)) {
    names.add(m[1]!.trim());
  }
  return PayParse(amount, inc, names);
}

const _skip = <String>{
  'upi', 'ref', 'bank', 'from', 'paid', 'you', 'the', 'your', 'with', 'sent', 'money', 'received', 'credited',
  'payment', 'account', 'transfer', 'via', 'vpa', 'imps', 'neft', 'rtgs', 'linked', 'info', 'for', 'and',
};

/// Returns customer ids with a score (how many name words matched), best first.
List<MapEntry<String, int>> rankCustomers(PayParse p, List<PItem> custs) {
  final pw = <String>{};
  for (final n in p.names) {
    for (final w in n.toLowerCase().split(RegExp(r'[^a-z]+'))) {
      if (w.length >= 3 && !_skip.contains(w)) pw.add(w);
    }
  }
  final psk = <String>{for (final w in pw) skel(w)};
  final res = <MapEntry<String, int>>[];
  for (final c in custs) {
    var score = 0;
    for (final w in c.name.toLowerCase().split(RegExp(r'[^a-z\u0900-\u097F]+'))) {
      if (w.length < 3) continue;
      final sk = skel(w);
      if (pw.contains(w) || (sk.length >= 2 && psk.contains(sk))) score++;
    }
    if (score > 0) res.add(MapEntry(c.id, score));
  }
  res.sort((a, b) => b.value.compareTo(a.value));
  return res;
}
