// Understands short spoken/typed shop orders in Hindi, Hinglish or English.
// Pure Dart (no Flutter), so it can be tested on its own.

class PItem {
  final String id, name;
  const PItem(this.id, this.name);
}

class PLine {
  final String id;
  double q;
  PLine(this.id, this.q);
}

class VoiceParse {
  final List<PLine> lines;
  final String? custId;
  final bool credit;
  const VoiceParse(this.lines, this.custId, this.credit);
}

const _dv = <int, String>{
  0x0901: 'N',
  0x0902: 'N',
  0x0915: 'K',
  0x0916: 'K',
  0x0917: 'G',
  0x0918: 'G',
  0x0919: 'N',
  0x091A: 'C',
  0x091B: 'C',
  0x091C: 'J',
  0x091D: 'J',
  0x091E: 'N',
  0x091F: 'T',
  0x0920: 'T',
  0x0921: 'D',
  0x0922: 'D',
  0x0923: 'N',
  0x0924: 'T',
  0x0925: 'T',
  0x0926: 'D',
  0x0927: 'D',
  0x0928: 'N',
  0x092A: 'P',
  0x092B: 'F',
  0x092C: 'B',
  0x092D: 'B',
  0x092E: 'M',
  0x092F: '',
  0x0930: 'R',
  0x0932: 'L',
  0x0933: 'L',
  0x0935: 'V',
  0x0936: 'S',
  0x0937: 'S',
  0x0938: 'S',
  0x0939: 'H',
  0x0958: 'K',
  0x0959: 'K',
  0x095A: 'G',
  0x095B: 'J',
  0x095C: 'D',
  0x095D: 'D',
  0x095E: 'F',
  0x095F: ''
};

String skel(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    if (r >= 0x0900 && r <= 0x097F) {
      b.write(_dv[r] ?? '');
    } else {
      b.writeCharCode(r);
    }
  }
  var s = b.toString();
  s = s
      .replaceAll('chh', 'C')
      .replaceAll('ch', 'C')
      .replaceAll('kh', 'K')
      .replaceAll('gh', 'G')
      .replaceAll('jh', 'J')
      .replaceAll('th', 'T')
      .replaceAll('dh', 'D')
      .replaceAll('ph', 'F')
      .replaceAll('bh', 'B')
      .replaceAll('sh', 'S');
  final o = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    if (ch == 'w') {
      o.write('V');
    } else if (ch == 'z') {
      o.write('J');
    } else if (ch == 'q' || ch == 'x' || ch == 'c') {
      o.write('K');
    } else if ('aeiouy'.contains(ch)) {
      // vowels and y are ignored
    } else if (RegExp(r'[a-z]').hasMatch(ch)) {
      o.write(ch.toUpperCase());
    } else if (RegExp(r'[A-Z0-9]').hasMatch(ch)) {
      o.write(ch);
    }
  }
  return o.toString().replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

bool _isDev(String s) => s.runes.any((r) => r >= 0x0900 && r <= 0x097F);

const _units = <String, double>{
  'kilo': 1, 'kilos': 1, 'kg': 1, 'kgs': 1, 'kilogram': 1,
  '\u0915\u093F\u0932\u094B': 1, '\u0915\u0947\u091C\u0940': 1,
  'gram': 0.001, 'grams': 0.001, 'gm': 0.001, 'gms': 0.001, '\u0917\u094D\u0930\u093E\u092E': 0.001,
  'ml': 0.001,
  'ltr': 1, 'litre': 1, 'liter': 1, 'litres': 1, 'liters': 1, '\u0932\u0940\u091F\u0930': 1, '\u0932\u093F\u091F\u0930': 1,
  'packet': 1, 'packets': 1, 'pkt': 1, '\u092A\u0948\u0915\u0947\u091F': 1,
  'pc': 1, 'pcs': 1, 'piece': 1, 'pieces': 1, '\u092A\u0940\u0938': 1,
  'dozen': 1, '\u0926\u0930\u094D\u091C\u0928': 1,
};

const _words = <String, double>{
  'ek': 1, 'one': 1, '\u090F\u0915': 1,
  'do': 2, 'two': 2, '\u0926\u094B': 2,
  'teen': 3, 'three': 3, '\u0924\u0940\u0928': 3,
  'char': 4, 'chaar': 4, 'four': 4, '\u091A\u093E\u0930': 4,
  'paanch': 5, 'panch': 5, 'paach': 5, 'five': 5, '\u092A\u093E\u0902\u091A': 5, '\u092A\u093E\u0901\u091A': 5, '\u092A\u093E\u091A': 5,
  'chhe': 6, 'chhah': 6, 'chah': 6, 'six': 6, '\u091B\u0939': 6, '\u091B\u0903': 6, '\u091B\u0947': 6,
  'saat': 7, 'seven': 7, '\u0938\u093E\u0924': 7,
  'aath': 8, 'eight': 8, '\u0906\u0920': 8,
  'nau': 9, 'nine': 9, '\u0928\u094C': 9,
  'das': 10, 'ten': 10, '\u0926\u0938': 10,
  'aadha': 0.5, 'adha': 0.5, 'half': 0.5, '\u0906\u0927\u093E': 0.5,
  'dedh': 1.5, '\u0921\u0947\u0922\u093C': 1.5, '\u0921\u0947\u095D': 1.5, '\u0921\u0947\u0922': 1.5,
  'dhai': 2.5, 'dhaai': 2.5, '\u0922\u093E\u0908': 2.5, '\u095D\u093E\u0908': 2.5,
};

const _alias = <String, String>{
  'rice': 'chawal', 'atta': 'aata', 'ata': 'aata', 'aatta': 'aata', 'flour': 'aata', 'wheat': 'aata',
  'sugar': 'chini', 'salt': 'namak', 'milk': 'dudh', 'curd': 'dahi', 'egg': 'ande', 'eggs': 'ande', 'anda': 'ande',
};

const _credit = <String>{
  'udhaar', 'udhar', 'udhari', 'uddhar', 'credit', 'khata', 'khate', 'baki', 'baaki',
  '\u0909\u0927\u093E\u0930', '\u0909\u0927\u093E\u0930\u0940', '\u0916\u093E\u0924\u093E', '\u0916\u093E\u0924\u0947', '\u092C\u093E\u0915\u0940',
};

const _stop = <String>{
  'ko', 'ka', 'ki', 'ke', 'aur', 'and', 'for', 'mein', 'me', 'chahiye', 'dena', 'de', 'dedo', 'likho', 'add', 'sale',
  '\u0915\u094B', '\u0915\u093E', '\u0915\u0940', '\u0915\u0947', '\u0914\u0930', '\u092E\u0947\u0902', '\u091A\u093E\u0939\u093F\u090F', '\u0926\u0947',
};

double? _num(String raw) {
  final r = String.fromCharCodes(raw.runes.map((c) => (c >= 0x966 && c <= 0x96F) ? c - 0x966 + 0x30 : c));
  final d = double.tryParse(r);
  if (d != null) return d;
  return _words[raw];
}

List<String> _split(String text) {
  final t = text.toLowerCase().replaceAll('\u0964', ' ').replaceAll(RegExp(r'[,;:!?()\-_/"]'), ' ');
  final out = <String>[];
  for (var w in t.split(RegExp(r'\s+'))) {
    w = w.replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (w.isEmpty) continue;
    final m = RegExp(r'^(\d+(?:\.\d+)?)([a-z]+)$').firstMatch(w);
    if (m != null) {
      var u = m[2]!;
      if (u == 'g') u = 'gm';
      if (u == 'l') u = 'ltr';
      if (_units.containsKey(u)) {
        out.add(m[1]!);
        out.add(u);
        continue;
      }
    }
    out.add(w);
  }
  return out;
}

class _Tok {
  final String raw, sk, alt;
  bool used = false;
  _Tok(this.raw, this.sk, this.alt);
}

class _Cand {
  final String id;
  final List<String> words, sk;
  _Cand(this.id, this.words, this.sk);
}

class _Span {
  final String id;
  final int s, e;
  _Span(this.id, this.s, this.e);
}

VoiceParse parseVoice(String text, List<PItem> items, List<PItem> custs) {
  final toks = <_Tok>[];
  for (final w in _split(text)) {
    toks.add(_Tok(w, skel(w), _alias[w] ?? w));
  }
  final reserved = List<bool>.filled(toks.length, false);
  var credit = false;
  for (var i = 0; i < toks.length; i++) {
    final t = toks[i];
    if (_credit.contains(t.raw)) {
      credit = true;
      reserved[i] = true;
    } else if (_units.containsKey(t.raw) || _num(t.raw) != null || _stop.contains(t.raw)) {
      reserved[i] = true;
    }
  }

  final cands = <_Cand>[];
  for (final it in items) {
    final ws = it.name
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)'), ' ')
        .split(RegExp(r'[^a-z0-9\u0900-\u097F]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (ws.isEmpty) continue;
    cands.add(_Cand(it.id, ws, [for (final w in ws) skel(w)]));
  }
  cands.sort((a, b) => b.words.length.compareTo(a.words.length));

  final spans = <_Span>[];
  for (var pass = 0; pass < 2; pass++) {
    for (final c in cands) {
      final n = c.words.length;
      for (var p = 0; p + n <= toks.length; p++) {
        var ok = true;
        for (var k = 0; k < n; k++) {
          final t = toks[p + k];
          if (t.used || reserved[p + k]) {
            ok = false;
            break;
          }
          final same = pass == 0
              ? t.alt == c.words[k]
              : (c.sk[k].isNotEmpty && t.sk == c.sk[k] && (c.sk[k].length >= 2 || _isDev(t.raw) || _isDev(c.words[k])));
          if (!same) {
            ok = false;
            break;
          }
        }
        if (ok) {
          for (var k = 0; k < n; k++) {
            toks[p + k].used = true;
          }
          spans.add(_Span(c.id, p, p + n));
        }
      }
    }
  }
  spans.sort((a, b) => a.s.compareTo(b.s));

  final usedQty = List<bool>.filled(toks.length, false);
  final qtys = <String, double>{};
  final order = <String>[];
  for (final sp in spans) {
    double? q;
    var f = 1.0;
    var i = sp.s - 1;
    var steps = 0;
    var unitSeen = false;
    final mark = <int>[];
    while (i >= 0 && steps < 3) {
      if (usedQty[i] || toks[i].used) break;
      final r = toks[i].raw;
      if (!unitSeen && _units.containsKey(r)) {
        f = _units[r]!;
        unitSeen = true;
        mark.add(i);
        i--;
        steps++;
        continue;
      }
      final n = _num(r);
      if (n != null) {
        q = n * f;
        mark.add(i);
      }
      break;
    }
    if (q == null) {
      mark.clear();
      final j = sp.e;
      if (j < toks.length && !usedQty[j] && !toks[j].used) {
        final n = _num(toks[j].raw);
        if (n != null) {
          var ff = 1.0;
          mark.add(j);
          if (j + 1 < toks.length && !usedQty[j + 1] && _units.containsKey(toks[j + 1].raw)) {
            ff = _units[toks[j + 1].raw]!;
            mark.add(j + 1);
          }
          q = n * ff;
        }
      }
    }
    for (final m in mark) {
      usedQty[m] = true;
    }
    final amount = (q == null || q <= 0) ? 1.0 : (q * 1000).round() / 1000;
    if (!qtys.containsKey(sp.id)) order.add(sp.id);
    qtys[sp.id] = (qtys[sp.id] ?? 0) + amount;
  }

  String? cid;
  var best = 0;
  for (final c in custs) {
    final ws = c.name.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
    var score = 0;
    for (final w in ws) {
      final sw = skel(w);
      for (var i = 0; i < toks.length; i++) {
        if (toks[i].used || reserved[i]) continue;
        if (toks[i].raw == w || (sw.length >= 2 && toks[i].sk == sw)) {
          score++;
          break;
        }
      }
    }
    if (score > best) {
      best = score;
      cid = c.id;
    }
  }
  return VoiceParse([for (final id in order) PLine(id, qtys[id]!)], cid, credit);
}
