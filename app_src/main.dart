import 'dart:convert';
import 'package:flutter/material.dart';
import 'phase2.dart';
import 'phase3.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'catalog.dart';
import 'emoji.dart';

const ink = Color(0xFF151515);
const paper = Color(0xFFFFFEFA);
const mist = Color(0xFFFAF7EF);
const line = Color(0xFFECE6D6);
const muted = Color(0xFF7C7567);
const warn = Color(0xFFB3261E);
const brand = Color(0xFF151515);
const sky = Color(0xFFFAF7EF);
const goodC = Color(0xFF2F6B3B);
const soft = Color(0xFFF8F4EA);
const serif = 'serif';

double r2(double v) => (v * 100).round() / 100;
double r3(double v) => (v * 1000).round() / 1000;

String qty(double d) {
  if (d == d.roundToDouble()) return d.toStringAsFixed(0);
  var s = d.toStringAsFixed(3);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

String money(double v) {
  final neg = v < 0;
  final a = v.abs();
  final s = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);
  final parts = s.split('.');
  var ip = parts[0];
  if (ip.length > 3) {
    final last3 = ip.substring(ip.length - 3);
    var rest = ip.substring(0, ip.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    ip = '${groups.join(',')},$last3';
  }
  final dec = parts.length > 1 ? '.${parts[1]}' : '';
  return '${neg ? '-' : ''}₹$ip$dec';
}

String dateText(int t) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${d.day} ${m[d.month - 1]}';
}

String timeText(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final mm = d.minute.toString().padLeft(2, '0');
  return '$h:$mm ${d.hour >= 12 ? 'pm' : 'am'}';
}

bool sameDay(int t, DateTime d) {
  final x = DateTime.fromMillisecondsSinceEpoch(t);
  return x.year == d.year && x.month == d.month && x.day == d.day;
}

bool isToday(int t) => sameDay(t, DateTime.now());

int _idn = 0;
String newId() => '${DateTime.now().microsecondsSinceEpoch}${_idn++}';

class Item {
  String id, name;
  double price, cost, stock, low;
  bool track;
  String code, unit, expiry;
  Item(this.id, this.name, this.price, this.cost, this.stock,
      {this.track = true, this.low = 3, this.code = '', this.unit = '', this.expiry = ''});
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'cost': cost,
        'stock': stock,
        'track': track,
        'low': low,
        'code': code,
        'unit': unit,
        'expiry': expiry,
      };
  factory Item.fromJson(Map<String, dynamic> j) {
    final stock = ((j['stock'] as num?) ?? 0).toDouble();
    return Item(
      j['id'] as String,
      j['name'] as String,
      (j['price'] as num).toDouble(),
      ((j['cost'] as num?) ?? 0).toDouble(),
      stock,
      track: (j['track'] as bool?) ?? stock > 0,
      low: ((j['low'] as num?) ?? 3).toDouble(),
      code: (j['code'] as String?) ?? '',
      unit: (j['unit'] as String?) ?? '',
      expiry: (j['expiry'] as String?) ?? '',
    );
  }
  bool get isLow => track && stock <= low;
  String get unitSuffix => unit.isEmpty ? '' : ' $unit';
  String get stockText => !track ? 'Stock nahi gin rahe' : (stock <= 0 ? 'Khatam' : '${qty(stock)}$unitSuffix bacha');

  DateTime? get expiryDate {
    final s = expiry.trim();
    if (s.isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
    if (m != null) {
      return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    }
    final m2 = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(s);
    if (m2 != null) {
      return DateTime(int.parse(m2[3]!), int.parse(m2[2]!), int.parse(m2[1]!));
    }
    return null;
  }

  int? get daysToExpiry {
    final d = expiryDate;
    if (d == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return d.difference(today).inDays;
  }

  bool get isExpired => (daysToExpiry ?? 999) < 0;
  bool get isExpiringSoon {
    final d = daysToExpiry;
    return d != null && d <= 7;
  }

  String get expiryText {
    final d = daysToExpiry;
    if (d == null) return '';
    if (d < 0) return 'Expire ho gaya';
    if (d == 0) return 'Aaj expire';
    if (d <= 7) return '$d din mein expire';
    return 'Exp: $expiry';
  }
}

class Cust {
  String id, name, phone;
  int remindedAt;
  Cust(this.id, this.name, this.phone, {this.remindedAt = 0});
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'remindedAt': remindedAt};
  factory Cust.fromJson(Map<String, dynamic> j) =>
      Cust(j['id'] as String, j['name'] as String, (j['phone'] as String?) ?? '', remindedAt: ((j['remindedAt'] as num?) ?? 0).toInt());
}

class Entry {
  String id, cid, note;
  bool credit;
  double amt;
  int t;
  String? sid;
  Entry(this.id, this.cid, this.credit, this.amt, this.t, this.note, {this.sid});
  Map<String, dynamic> toJson() =>
      {'id': id, 'cid': cid, 'credit': credit, 'amt': amt, 't': t, 'note': note, 'sid': sid};
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        j['id'] as String,
        j['cid'] as String,
        j['credit'] as bool,
        (j['amt'] as num).toDouble(),
        (j['t'] as num).toInt(),
        (j['note'] as String?) ?? '',
        sid: j['sid'] as String?,
      );
}

class Line {
  String iid, name;
  double q, amt, ds;
  Line(this.iid, this.name, this.q, this.amt, this.ds);
  Map<String, dynamic> toJson() => {'iid': iid, 'name': name, 'q': q, 'amt': amt, 'ds': ds};
  factory Line.fromJson(Map<String, dynamic> j) => Line(
        j['iid'] as String,
        j['name'] as String,
        (j['q'] as num).toDouble(),
        (j['amt'] as num).toDouble(),
        ((j['ds'] as num?) ?? 0).toDouble(),
      );
}

class Sale {
  String id, summary, pay;
  int t;
  double amt, profit, discount;
  List<Line> lines;
  String? cid, eid;
  Sale(this.id, this.t, this.amt, this.profit, this.summary,
      {this.lines = const [], this.cid, this.eid, String? pay, this.discount = 0})
      : pay = pay ?? (cid != null ? 'credit' : 'cash');
  bool get canUndo => lines.isNotEmpty || amt > 0;
  bool get isUpi => pay == 'upi';
  bool get isCredit => pay == 'credit' || cid != null;
  String get payLabel => isCredit ? 'Udhaar' : (isUpi ? 'UPI' : 'Cash');
  Map<String, dynamic> toJson() => {
        'id': id,
        't': t,
        'amt': amt,
        'profit': profit,
        'summary': summary,
        'lines': lines.map((e) => e.toJson()).toList(),
        'cid': cid,
        'eid': eid,
        'pay': pay,
        'discount': discount,
      };
  factory Sale.fromJson(Map<String, dynamic> j) {
    final cid = j['cid'] as String?;
    return Sale(
      j['id'] as String,
      (j['t'] as num).toInt(),
      (j['amt'] as num).toDouble(),
      ((j['profit'] as num?) ?? 0).toDouble(),
      (j['summary'] as String?) ?? '',
      lines: ((j['lines'] as List?) ?? const []).map((e) => Line.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      cid: cid,
      eid: j['eid'] as String?,
      pay: (j['pay'] as String?) ?? (cid != null ? 'credit' : 'cash'),
      discount: ((j['discount'] as num?) ?? 0).toDouble(),
    );
  }
}

class Expense {
  String id, note;
  double amt;
  int t;
  Expense(this.id, this.amt, this.note, this.t);
  Map<String, dynamic> toJson() => {'id': id, 'amt': amt, 'note': note, 't': t};
  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        j['id'] as String,
        (j['amt'] as num).toDouble(),
        (j['note'] as String?) ?? '',
        (j['t'] as num).toInt(),
      );
}

class Supplier {
  String id, name, phone;
  Supplier(this.id, this.name, this.phone);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone};
  factory Supplier.fromJson(Map<String, dynamic> j) =>
      Supplier(j['id'] as String, j['name'] as String, (j['phone'] as String?) ?? '');
}

class SupEntry {
  String id, supId, note;
  bool bill; // true = maal liya (dena hai), false = payment diya
  double amt;
  int t;
  SupEntry(this.id, this.supId, this.bill, this.amt, this.t, this.note);
  Map<String, dynamic> toJson() => {'id': id, 'supId': supId, 'bill': bill, 'amt': amt, 't': t, 'note': note};
  factory SupEntry.fromJson(Map<String, dynamic> j) => SupEntry(
        j['id'] as String,
        j['supId'] as String,
        j['bill'] as bool,
        (j['amt'] as num).toDouble(),
        (j['t'] as num).toInt(),
        (j['note'] as String?) ?? '',
      );
}

class Snap {
  final List<Item> items;
  final List<Cust> custs;
  final List<Entry> ledger;
  final List<Sale> sales;
  final List<Expense> expenses;
  final List<Supplier> suppliers;
  final List<SupEntry> supLedger;
  final Map<String, String> settings;
  Snap(this.items, this.custs, this.ledger, this.sales,
      {this.expenses = const [], this.suppliers = const [], this.supLedger = const [], this.settings = const {}});

  static Snap parse(String raw) {
    final m = jsonDecode(raw);
    if (m is! Map) throw const FormatException('bad backup');
    List<T> read<T>(String k, T Function(Map<String, dynamic>) f) {
      final v = m[k];
      if (v is! List) throw const FormatException('bad backup');
      return v.map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    }

    if (m.containsKey('custs') && m.containsKey('ledger')) {
      final exps = m['expenses'] is List
          ? (m['expenses'] as List).map((e) => Expense.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : <Expense>[];
      final sups = m['suppliers'] is List
          ? (m['suppliers'] as List).map((e) => Supplier.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : <Supplier>[];
      final supLed = m['supLedger'] is List
          ? (m['supLedger'] as List).map((e) => SupEntry.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : <SupEntry>[];
      final sets = m['settings'] is Map
          ? Map<String, String>.fromEntries((m['settings'] as Map).entries.map((e) => MapEntry(e.key.toString(), e.value?.toString() ?? '')))
          : <String, String>{};
      return Snap(read('items', Item.fromJson), read('custs', Cust.fromJson), read('ledger', Entry.fromJson), read('sales', Sale.fromJson),
          expenses: exps, suppliers: sups, supLedger: supLed, settings: sets);
    }
    if (m.containsKey('cust') && m.containsKey('led') && m['items'] is List && m['sales'] is List) {
      final items = (m['items'] as List).map((e) {
        final j = Map<String, dynamic>.from(e as Map);
        final stock = ((j['qty'] as num?) ?? 0).toDouble();
        return Item(
          j['id'] as String,
          j['name'] as String,
          ((j['rate'] as num?) ?? 0).toDouble(),
          ((j['cost'] as num?) ?? 0).toDouble(),
          stock,
          track: (j['tr'] as bool?) ?? true,
          low: ((j['min'] as num?) ?? 2).toDouble(),
        );
      }).toList();
      final custs = (m['cust'] as List).map((e) {
        final j = Map<String, dynamic>.from(e as Map);
        return Cust(j['id'] as String, j['name'] as String, (j['ph'] as String?) ?? '');
      }).toList();
      final sidToEid = <String, String>{};
      final sidToCid = <String, String>{};
      final ledger = (m['led'] as List).map((e) {
        final j = Map<String, dynamic>.from(e as Map);
        final id = j['id'] as String;
        final cid = j['cid'] as String;
        final sid = j['sid'] as String?;
        if (sid != null) {
          sidToEid[sid] = id;
          sidToCid[sid] = cid;
        }
        return Entry(
          id,
          cid,
          j['type'] == 'u',
          ((j['amt'] as num?) ?? 0).toDouble(),
          ((j['t'] as num?) ?? 0).toInt(),
          (j['note'] as String?) ?? '',
          sid: sid,
        );
      }).toList();
      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final e in m['sales'] as List) {
        final j = Map<String, dynamic>.from(e as Map);
        final bid = (j['bid'] as String?) ?? (j['id'] as String);
        grouped.putIfAbsent(bid, () => []).add(j);
      }
      final sales = grouped.entries.map((entry) {
        final rows = entry.value;
        final first = rows.first;
        final lines = rows
            .map((r) => Line(
                  (r['iid'] as String?) ?? '',
                  (r['name'] as String?) ?? '',
                  ((r['qty'] as num?) ?? 0).toDouble(),
                  ((r['amt'] as num?) ?? 0).toDouble(),
                  ((r['ds'] as num?) ?? (r['qty'] as num?) ?? 0).toDouble(),
                ))
            .toList();
        final amt = r2(lines.fold(0.0, (s, l) => s + l.amt));
        final profit = r2(rows.fold(0.0, (s, r) => s + (((r['pr'] as num?) ?? 0).toDouble())));
        final summary = lines.map((l) => '${l.name} x${qty(l.q)}').join(', ');
        return Sale(
          entry.key,
          ((first['t'] as num?) ?? 0).toInt(),
          amt,
          profit,
          summary,
          lines: lines,
          cid: sidToCid[entry.key],
          eid: sidToEid[entry.key],
        );
      }).toList();
      return Snap(items, custs, ledger, sales);
    }
    throw const FormatException('bad backup');
  }

  static Snap? tryParse(String raw) {
    try {
      return parse(raw.trim());
    } catch (_) {
      return null;
    }
  }
}

class Store extends ChangeNotifier {
  List<Item> items = [];
  List<Cust> custs = [];
  List<Entry> ledger = [];
  List<Sale> sales = [];
  List<Expense> expenses = [];
  List<Supplier> suppliers = [];
  List<SupEntry> supLedger = [];
  Map<String, String> settings = {};
  SharedPreferences? prefs;

  static const key = 'dukan_v2';
  static const prevKey = 'dukan_v2_prev';

  String get shopName => (settings['shopName'] ?? '').trim();
  String get shopPhone => (settings['shopPhone'] ?? '').trim();
  String get shopAddress => (settings['shopAddress'] ?? '').trim();
  String get shopUpi => (settings['shopUpi'] ?? '').trim();
  String get appPin => (settings['appPin'] ?? '').trim();

  void updateSettings({required String name, required String phone, required String address, required String upi, String? pin}) {
    settings = {
      'shopName': name.trim(),
      'shopPhone': phone.trim(),
      'shopAddress': address.trim(),
      'shopUpi': upi.trim(),
      'appPin': (pin ?? appPin).trim(),
    };
    save();
  }

  List<Item> get expiringItems {
    final l = items.where((i) => i.isExpiringSoon).toList();
    l.sort((a, b) => (a.daysToExpiry ?? 999).compareTo(b.daysToExpiry ?? 999));
    return l;
  }

  Map<String, double> supBalances() {
    final m = <String, double>{};
    for (final e in supLedger) {
      m[e.supId] = (m[e.supId] ?? 0) + (e.bill ? e.amt : -e.amt);
    }
    return m;
  }

  double supBalance(String id) => supLedger.where((e) => e.supId == id).fold(0.0, (s, e) => s + (e.bill ? e.amt : -e.amt));

  double get totalSupDue {
    final m = supBalances();
    var s = 0.0;
    for (final sup in suppliers) {
      final b = m[sup.id] ?? 0;
      if (b > 0) s += b;
    }
    return r2(s);
  }

  Supplier addSupplier(String name, String phone) {
    final s = Supplier(newId(), name.trim(), phone.trim());
    suppliers.add(s);
    save();
    return s;
  }

  void deleteSupplier(String id) {
    suppliers.removeWhere((s) => s.id == id);
    supLedger.removeWhere((e) => e.supId == id);
    save();
  }

  void addSupEntry(String supId, bool bill, double amt, String note) {
    supLedger.add(SupEntry(newId(), supId, bill, r2(amt), DateTime.now().millisecondsSinceEpoch, note.trim()));
    save();
  }

  void deleteSupEntry(SupEntry e) {
    supLedger.removeWhere((x) => x.id == e.id);
    save();
  }

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs!.getString(key);
    if (raw != null) {
      try {
        _apply(Snap.parse(raw));
      } catch (_) {
        prefs!.setString('dukan_v2_unreadable', raw);
      }
    }
    notifyListeners();
  }

  void _apply(Snap s) {
    items = s.items;
    custs = s.custs;
    ledger = s.ledger;
    sales = s.sales;
    expenses = List<Expense>.from(s.expenses);
    suppliers = List<Supplier>.from(s.suppliers);
    supLedger = List<SupEntry>.from(s.supLedger);
    settings = Map<String, String>.from(s.settings);
  }

  Map<String, dynamic> _data() => {
        'items': items.map((e) => e.toJson()).toList(),
        'custs': custs.map((e) => e.toJson()).toList(),
        'ledger': ledger.map((e) => e.toJson()).toList(),
        'sales': sales.map((e) => e.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'suppliers': suppliers.map((e) => e.toJson()).toList(),
        'supLedger': supLedger.map((e) => e.toJson()).toList(),
        'settings': settings,
      };

  void save() {
    prefs?.setString(key, jsonEncode(_data()));
    notifyListeners();
  }

  String backupJson() => jsonEncode({'app': 'dukan', 'v': 4, ..._data()});

  int get lastBackup => prefs?.getInt('last_backup') ?? 0;
  void markBackup() {
    prefs?.setInt('last_backup', DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
  }

  bool get hasPrev => prefs?.getString(prevKey) != null;

  void restoreSnap(Snap s) {
    final cur = prefs?.getString(key);
    if (cur != null) prefs?.setString(prevKey, cur);
    _apply(s);
    save();
  }

  String? restorePrev() {
    final p = prefs?.getString(prevKey);
    if (p == null) return 'Wapas lane ke liye purana data nahi mila.';
    final s = Snap.tryParse(p);
    if (s == null) return 'Purana data padha nahi ja saka.';
    restoreSnap(s);
    return null;
  }

  /// Single-pass customer balance map for O(L) Khata rendering & sorting.
  Map<String, double> balances() {
    final m = <String, double>{};
    for (final e in ledger) {
      m[e.cid] = (m[e.cid] ?? 0) + (e.credit ? e.amt : -e.amt);
    }
    return m;
  }

  double balance(String cid) => ledger.where((e) => e.cid == cid).fold(0.0, (s, e) => s + (e.credit ? e.amt : -e.amt));

  /// Sum of positive customer dues only (advances don't reduce what others owe).
  double get totalDue {
    final m = balances();
    var s = 0.0;
    for (final c in custs) {
      final b = m[c.id] ?? 0;
      if (b > 0) s += b;
    }
    return r2(s);
  }

  /// Sum of customer advance credits (negative balances shown as positive).
  double get totalAdvance {
    final m = balances();
    var s = 0.0;
    for (final c in custs) {
      final b = m[c.id] ?? 0;
      if (b < 0) s += -b;
    }
    return r2(s);
  }

  List<Sale> salesForDay(DateTime d) => sales.where((s) => sameDay(s.t, d)).toList();
  List<Sale> get todaySales => salesForDay(DateTime.now());
  List<Expense> expensesForDay(DateTime d) => expenses.where((e) => sameDay(e.t, d)).toList();
  List<Expense> get todayExpenses => expensesForDay(DateTime.now());

  void addExpense(double amt, String note) {
    expenses.add(Expense(newId(), r2(amt), note.trim(), DateTime.now().millisecondsSinceEpoch));
    save();
  }

  void deleteExpense(Expense e) {
    expenses.removeWhere((x) => x.id == e.id);
    save();
  }

  Item? itemById(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  String custName(String? id) {
    if (id == null) return '';
    for (final c in custs) {
      if (c.id == id) return c.name;
    }
    return '';
  }

  Map<String, int> freq() {
    final lim = DateTime.now().millisecondsSinceEpoch - 30 * 86400000;
    final m = <String, int>{};
    for (final s in sales) {
      if (s.t < lim) continue;
      for (final l in s.lines) {
        if (l.iid.isNotEmpty) m[l.iid] = (m[l.iid] ?? 0) + 1;
      }
    }
    return m;
  }

  Cust addCust(String name, String phone) {
    final c = Cust(newId(), name, phone);
    custs.add(c);
    save();
    return c;
  }

  void deleteCust(String id) {
    custs.removeWhere((c) => c.id == id);
    ledger.removeWhere((e) => e.cid == id);
    save();
  }

  void addEntry(String cid, bool credit, double amt, String note) {
    ledger.add(Entry(newId(), cid, credit, r2(amt), DateTime.now().millisecondsSinceEpoch, note));
    save();
  }

  void deleteEntry(Entry e) {
    ledger.removeWhere((x) => x.id == e.id);
    save();
  }

  List<String> recordSale(Map<String, double> cart, String? cid,
      {String pay = 'cash', double discount = 0, List<Line> extraLines = const []}) {
    final warns = <String>[];
    final lines = <Line>[];
    double amt = 0, profit = 0;
    for (final e in cart.entries) {
      final it = itemById(e.key);
      if (it == null) continue;
      final q = e.value;
      final a = r2(it.price * q);
      var ds = 0.0;
      if (it.track) {
        ds = q < it.stock ? q : (it.stock > 0 ? it.stock : 0.0);
        if (q > it.stock) warns.add(it.name);
        it.stock = r3(it.stock - ds);
      }
      if (it.cost > 0) profit += (it.price - it.cost) * q;
      amt += a;
      lines.add(Line(it.id, it.name, q, a, ds));
    }
    for (final l in extraLines) {
      lines.add(l);
      amt += l.amt;
    }
    if (lines.isEmpty) return warns;
    final cleanDisc = discount.clamp(0.0, amt);
    amt = r2(amt - cleanDisc);
    profit = r2(profit - cleanDisc);
    final effectivePay = cid != null ? 'credit' : pay;
    final now = DateTime.now().millisecondsSinceEpoch;
    final sid = newId();
    final summary = lines.map((l) => '${l.name} x${qty(l.q)}').join(', ');
    String? eid;
    if (cid != null) {
      eid = newId();
      ledger.add(Entry(eid, cid, true, amt, now, summary, sid: sid));
    }
    sales.add(Sale(sid, now, amt, profit, summary, lines: lines, cid: cid, eid: eid, pay: effectivePay, discount: r2(cleanDisc)));
    save();
    return warns;
  }

  int undoSale(Sale s) {
    var missing = 0;
    for (final l in s.lines) {
      if (l.iid.isEmpty) continue;
      final it = itemById(l.iid);
      if (it == null) {
        if (l.ds > 0) missing++;
        continue;
      }
      if (it.track) it.stock = r3(it.stock + l.ds);
    }
    if (s.eid != null) ledger.removeWhere((e) => e.id == s.eid);
    sales.removeWhere((x) => x.id == s.id);
    save();
    return missing;
  }

  /// Returns a single line from a sale, restocking it and adjusting linked khata entry.
  /// Returns true if the item was found/restocked (or untracked), false if the item was deleted.
  bool returnSaleLine(Sale s, int idx) {
    if (idx < 0 || idx >= s.lines.length) return true;
    if (s.lines.length == 1) {
      return undoSale(s) == 0;
    }
    final l = s.lines.removeAt(idx);
    var ok = true;
    double lineProfit = 0;
    if (l.iid.isNotEmpty) {
      final it = itemById(l.iid);
      if (it == null) {
        if (l.ds > 0) ok = false;
      } else {
        if (it.track) it.stock = r3(it.stock + l.ds);
        if (it.cost > 0) lineProfit = (it.price - it.cost) * l.q;
      }
    }
    s.amt = r2((s.amt - l.amt).clamp(0.0, double.infinity));
    s.profit = r2(s.profit - lineProfit);
    s.summary = s.lines.map((x) => '${x.name} x${qty(x.q)}').join(', ');
    if (s.eid != null) {
      for (final e in ledger) {
        if (e.id == s.eid) {
          e.amt = s.amt;
          e.note = s.summary;
          break;
        }
      }
    }
    save();
    return ok;
  }
}

final store = Store();

final bigBtn = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  shape: const StadiumBorder(),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
);

final bigOutline = OutlinedButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  foregroundColor: ink,
  side: const BorderSide(color: line),
  shape: const StadiumBorder(),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
);

InputDecoration deco(String label, {Widget? prefix}) => InputDecoration(
      labelText: label,
      prefixIcon: prefix,
      filled: true,
      fillColor: mist,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
    );

void snack(BuildContext c, String m) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, backgroundColor: ink));
}

class _FormDialog extends StatefulWidget {
  final String title;
  final List<String> labels, init;
  final Set<int> nums, phones;
  const _FormDialog(this.title, this.labels, this.init, this.nums, this.phones);
  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final cs = [for (var i = 0; i < widget.labels.length; i++) TextEditingController(text: widget.init[i])];

  @override
  void dispose() {
    for (final c in cs) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < widget.labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: cs[i],
                autofocus: i == 0,
                textCapitalization:
                    (widget.nums.contains(i) || widget.phones.contains(i)) ? TextCapitalization.none : TextCapitalization.words,
                keyboardType: widget.phones.contains(i)
                    ? TextInputType.phone
                    : (widget.nums.contains(i) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text),
                decoration: deco(widget.labels[i]),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: muted))),
        FilledButton(onPressed: () => Navigator.pop(context, cs.map((e) => e.text.trim()).toList()), child: const Text('Save')),
      ],
    );
  }
}

Future<List<String>?> form(BuildContext ctx, String title, List<String> labels, List<String> init,
    {Set<int> nums = const {}, Set<int> phones = const {}}) {
  return showDialog<List<String>>(
    context: ctx,
    builder: (_) => _FormDialog(title, labels, init, nums, phones),
  );
}

Future<bool> confirm(BuildContext ctx, String title, String body, {String ok = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: ctx,
    builder: (c) => AlertDialog(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel', style: TextStyle(color: muted))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r ?? false;
}

Widget header(String title, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontFamily: serif, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.5))),
        if (trailing != null) trailing,
      ]),
    );

class Empty extends StatelessWidget {
  final String title, sub;
  const Empty(this.title, this.sub, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: muted)),
          ]),
        ),
      );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  runApp(const DukanApp());
}

class DukanApp extends StatelessWidget {
  const DukanApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dukan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: brand,
          onPrimary: paper,
          secondary: brand,
          onSecondary: paper,
          surface: paper,
          onSurface: ink,
          outline: line,
          error: warn,
        ),
        scaffoldBackgroundColor: soft,
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: const StadiumBorder(), minimumSize: const Size(0, 50))),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: const StadiumBorder(), minimumSize: const Size(0, 50))),
        appBarTheme: const AppBarTheme(backgroundColor: soft, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
        navigationBarTheme: NavigationBarThemeData(backgroundColor: paper, indicatorColor: const Color(0xFFEFE8D4), elevation: 0, height: 72, labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      ),
      home: const PinGate(),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: tab, children: const [SellPage(), KhataPage(), ItemsPage(), ReportPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Bikri'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Khata'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Hisaab'),
        ],
      ),
    );
  }
}

class SellPage extends StatefulWidget {
  const SellPage({super.key});
  @override
  State<SellPage> createState() => _SellPageState();
}

class _SellPageState extends State<SellPage> {
  final cart = <String, double>{};
  final extraLines = <Line>[];
  String query = '';

  double get total {
    double t = 0;
    for (final e in cart.entries) {
      final i = store.itemById(e.key);
      if (i != null) t += i.price * e.value;
    }
    for (final l in extraLines) {
      t += l.amt;
    }
    return r2(t);
  }

  bool get hasCart => cart.isNotEmpty || extraLines.isNotEmpty;

  void clearCart() => setState(() {
        cart.clear();
        extraLines.clear();
      });

  Future<void> addLooseItem() async {
    final r = await form(context, 'Khula samaan', ['Naam (optional)', 'Rakam (₹)'], ['Khula samaan', ''], nums: {1});
    if (r == null) return;
    final a = double.tryParse(r[1].replaceAll(',', '.')) ?? 0;
    if (a <= 0) {
      if (mounted) snack(context, 'Sahi rakam daalein.');
      return;
    }
    final name = r[0].isEmpty ? 'Khula samaan' : r[0];
    setState(() => extraLines.add(Line('', name, 1, r2(a), 0)));
  }

  Future<void> setQty(Item it) async {
    final n = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: paper,
      builder: (_) => _QtySheet(it, cart[it.id] ?? 0),
    );
    if (n == null || !mounted) return;
    setState(() {
      if (n <= 0) {
        cart.remove(it.id);
      } else {
        cart[it.id] = r3(n);
      }
    });
  }

  Widget stepper(Item it) {
    final n = cart[it.id] ?? 0;
    if (n == 0) {
      return OutlinedButton(
        onPressed: () => setState(() => cart[it.id] = 1),
        style: OutlinedButton.styleFrom(foregroundColor: brand, side: const BorderSide(color: brand, width: 1.5), minimumSize: const Size(84, 44), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        child: const Text('+ ADD'),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.outlined(
        onPressed: () => setState(() {
          if (n <= 1) {
            cart.remove(it.id);
          } else {
            cart[it.id] = r3(n - 1);
          }
        }),
        icon: const Icon(Icons.remove),
      ),
      GestureDetector(
        onTap: () => setQty(it),
        child: SizedBox(width: 48, child: Text(qty(n), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
      ),
      IconButton.filled(
        onPressed: () => setState(() => cart[it.id] = r3(n + 1)),
        icon: const Icon(Icons.add),
      ),
    ]);
  }

  Future<void> checkout([String? pre]) async {
    final t = total;
    final res = pre != null
        ? _CheckoutResult(pre, 0)
        : await showModalBottomSheet<_CheckoutResult>(
            context: context,
            isScrollControlled: true,
            backgroundColor: paper,
            builder: (_) => _CheckoutSheet(t, extraLines),
          );
    if (res == null || !mounted) return;
    String? cid;
    if (res.pay == 'credit') {
      cid = await pickCustomer(context);
      if (cid == null || !mounted) return;
    }
    final net = r2((t - res.discount).clamp(0.0, t));
    final warns = store.recordSale(cart, cid, pay: res.pay, discount: res.discount, extraLines: List<Line>.from(extraLines));
    clearCart();
    final pLabel = res.pay == 'credit' ? 'Udhaar' : (res.pay == 'upi' ? 'UPI' : 'Cash');
    snack(context, 'Bill save ho gaya ($pLabel)  ${money(net)}${warns.isEmpty ? '' : '. Stock kam tha: ${warns.join(', ')}. Stock update karein.'}');
  }

  Future<void> scanSell() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanPage(
          title: 'Barcode scan karein',
          onCode: (code) {
            final it = store.itemByCode(code);
            if (it == null) return ScanResult('Barcode $code nahi mila. Stock tab mein jakar jodein.', false);
            setState(() => cart[it.id] = r3((cart[it.id] ?? 0) + 1));
            return ScanResult('${it.name} jud gaya (${qty(cart[it.id]!)}).  Total ${money(total)}', true);
          },
        ),
      ),
    );
  }

  Future<void> voiceSell() async {
    final r = await showModalBottomSheet<VoiceOrder>(
      context: context,
      isScrollControlled: true,
      backgroundColor: paper,
      builder: (_) => const VoiceSheet(),
    );
    if (r == null || !mounted) return;
    if (!r.saved) {
      setState(() {
        r.lines.forEach((id, q) => cart[id] = r3((cart[id] ?? 0) + q));
      });
    }
    snack(context, r.msg);
  }

  String cat = 'Sab';

  static String _itemCat(String name) {
    final low = name.toLowerCase();
    for (final g in catalog) {
      for (final n in g.items) {
        if (n.toLowerCase() == low) return g.title;
      }
    }
    return 'Baaki';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final today = store.todaySales;
          final sum = today.fold(0.0, (s, x) => s + x.amt);
          final profit = today.fold(0.0, (s, x) => s + x.profit);
          final fq = store.freq();
          final catMap = <String, String>{for (final i in store.items) i.id: _itemCat(i.name)};
          final cats = <String>{'Sab', if (fq.isNotEmpty) 'Top'};
          for (final c in catMap.values) {
            cats.add(c);
          }
          if (!cats.contains(cat)) cat = 'Sab';
          final qLow = query.trim().toLowerCase();
          final list = store.items.where((i) {
            if (qLow.isNotEmpty && !i.name.toLowerCase().contains(qLow)) return false;
            if (cat == 'Top') return (fq[i.id] ?? 0) > 0;
            if (cat != 'Sab') return catMap[i.id] == cat;
            return true;
          }).toList()
            ..sort((a, b) {
              final c = (fq[b.id] ?? 0).compareTo(fq[a.id] ?? 0);
              return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TodaySalesPage())),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
                  decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(22), border: Border.all(color: line)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Aaj ki bikri', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                        Text(money(sum), style: const TextStyle(fontFamily: serif, fontSize: 42, fontWeight: FontWeight.w800, color: ink)),
                        Text('${today.length} bill${profit > 0 ? '  |  Munafa ${money(profit)}' : ''}', style: const TextStyle(color: muted)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right, color: muted),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 6),
            const LowBanner(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Item dhundo', prefix: const Icon(Icons.search)))),
                const SizedBox(width: 6),
                IconButton.outlined(
                  onPressed: addLooseItem,
                  tooltip: 'Khula samaan',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48), side: const BorderSide(color: line)),
                  icon: const Icon(Icons.post_add),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  onPressed: scanSell,
                  tooltip: 'Barcode scan',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48), side: const BorderSide(color: line)),
                  icon: const Icon(Icons.qr_code_scanner),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  onPressed: voiceSell,
                  tooltip: 'Bol kar likho',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48), side: const BorderSide(color: line)),
                  icon: const Icon(Icons.mic_none),
                ),
              ]),
            ),
            if (store.items.isNotEmpty && cats.length > 2)
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  children: [
                    for (final c in cats)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(c),
                          selected: cat == c,
                          onSelected: (_) => setState(() => cat = c),
                        ),
                      ),
                  ],
                ),
              )
            else
              const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty && extraLines.isEmpty
                  ? Empty(
                      store.items.isEmpty ? 'Abhi koi item nahi' : 'Koi item nahi mila',
                      store.items.isEmpty ? 'Stock tab mein jakar ready list se item jodo, phir yahan se becho.' : 'Search ya category badal kar dekho.',
                    )
                  : ListView(children: [
                      if (extraLines.isNotEmpty)
                        for (var idx = 0; idx < extraLines.length; idx++)
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                            decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
                            child: Row(children: [
                              const Icon(Icons.shopping_bag_outlined, color: muted),
                              const SizedBox(width: 10),
                              Expanded(child: Text(extraLines[idx].name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                              Text(money(extraLines[idx].amt), style: const TextStyle(fontWeight: FontWeight.w700)),
                              IconButton(
                                onPressed: () => setState(() => extraLines.removeAt(idx)),
                                icon: const Icon(Icons.close, size: 18, color: muted),
                              ),
                            ]),
                          ),
                      for (final it in list)
                        InkWell(
                          onTap: (cart[it.id] ?? 0) == 0 ? () => setState(() => cart[it.id] = 1) : null,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
                            child: Row(children: [
                              AnimEmoji(it.name),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(it.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                                  Text(
                                    '${money(it.price)}${it.unit.isEmpty ? '' : '/${it.unit}'}${it.track ? '  ${it.stockText}' : ''}',
                                    style: TextStyle(color: it.isLow ? warn : muted, fontWeight: FontWeight.w600),
                                  ),
                                  if (it.isExpiringSoon)
                                    Text(it.expiryText, style: const TextStyle(color: warn, fontSize: 12, fontWeight: FontWeight.w700)),
                                ]),
                              ),
                              stepper(it),
                            ]),
                          ),
                        ),
                    ]),
            ),
            if (hasCart)
              Container(
                padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                decoration: const BoxDecoration(color: paper, border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  IconButton(onPressed: clearCart, icon: const Icon(Icons.close), tooltip: 'Cart khali karo'),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: paper, minimumSize: const Size.fromHeight(54), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      onPressed: () => checkout(),
                      child: Text('Bill  ${money(total)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: warn, side: const BorderSide(color: warn, width: 1.5), minimumSize: const Size(98, 54), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    onPressed: () => checkout('credit'),
                    child: const Text('Udhaar'),
                  ),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class _CheckoutResult {
  final String pay;
  final double discount;
  const _CheckoutResult(this.pay, this.discount);
}

class _CheckoutSheet extends StatefulWidget {
  final double total;
  final List<Line> extraLines;
  const _CheckoutSheet(this.total, this.extraLines);
  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final discCtl = TextEditingController();

  @override
  void dispose() {
    discCtl.dispose();
    super.dispose();
  }

  double get discount => (double.tryParse(discCtl.text.trim().replaceAll(',', '.')) ?? 0).clamp(0.0, widget.total);
  double get net => r2(widget.total - discount);

  String get upiLink {
    final pa = Uri.encodeComponent(store.shopUpi);
    final pn = Uri.encodeComponent(store.shopName.isEmpty ? 'Dukan' : store.shopName);
    return 'upi://pay?pa=$pa&pn=$pn&am=${net.toStringAsFixed(2)}&cu=INR';
  }

  Future<void> copyUpiLink() async {
    await Clipboard.setData(ClipboardData(text: upiLink));
    if (mounted) snack(context, 'UPI payment link (${money(net)}) copy ho gaya!');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Bill Total', style: TextStyle(color: muted)),
            Text(money(net), style: const TextStyle(fontFamily: serif, fontSize: 38, fontWeight: FontWeight.w800)),
            if (discount > 0) Text('Subtotal ${money(widget.total)}  -  Chhoot ${money(discount)}', style: const TextStyle(color: muted)),
            const SizedBox(height: 12),
            TextField(
              controller: discCtl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: deco('Discount / chhoot ₹ (optional)'),
            ),
            if (store.shopUpi.isNotEmpty && net > 0) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: bigOutline,
                onPressed: copyUpiLink,
                icon: const Icon(Icons.qr_code_2, size: 20),
                label: Text('UPI link copy (${store.shopUpi})'),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: bigBtn,
                  onPressed: () => Navigator.pop(context, _CheckoutResult('cash', discount)),
                  icon: const Icon(Icons.payments_outlined, size: 20),
                  label: const Text('Cash'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: goodC, foregroundColor: paper, minimumSize: const Size.fromHeight(54), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  onPressed: () => Navigator.pop(context, _CheckoutResult('upi', discount)),
                  icon: const Icon(Icons.qr_code_2, size: 20),
                  label: const Text('UPI / Online'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            OutlinedButton(
              style: bigOutline,
              onPressed: () => Navigator.pop(context, _CheckoutResult('credit', discount)),
              child: const Text('Udhaar (customer ke khate mein)'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _QtySheet extends StatefulWidget {
  final Item item;
  final double current;
  const _QtySheet(this.item, this.current);
  @override
  State<_QtySheet> createState() => _QtySheetState();
}

class _QtySheetState extends State<_QtySheet> {
  bool byAmt = false;
  late final ctl = TextEditingController(text: widget.current > 0 ? qty(widget.current) : '');

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  double? get val => double.tryParse(ctl.text.trim().replaceAll(',', '.'));

  double get computedQty {
    final v = val ?? 0;
    if (v <= 0) return 0;
    if (!byAmt) return r3(v);
    if (widget.item.price <= 0) return 0;
    return r3(v / widget.item.price);
  }

  void switchMode(bool amt) {
    if (byAmt == amt) return;
    final q = computedQty;
    setState(() {
      byAmt = amt;
      if (q <= 0) {
        ctl.clear();
      } else if (amt) {
        ctl.text = qty(r2(q * widget.item.price));
      } else {
        ctl.text = qty(q);
      }
    });
  }

  void pickChip(double v) {
    setState(() {
      ctl.text = qty(v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = computedQty;
    final chips = byAmt ? const [10.0, 20.0, 50.0, 100.0, 200.0] : const [0.25, 0.5, 1.0, 2.0, 5.0];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.item.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text('Rate: ${money(widget.item.price)}', style: const TextStyle(color: muted)),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Matra (Qty)')),
                ButtonSegment(value: true, label: Text('Rakam (₹)')),
              ],
              selected: {byAmt},
              onSelectionChanged: (s) => switchMode(s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: deco(byAmt ? 'Kitne rupaye ka?' : 'Kitni matra?'),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in chips)
                ActionChip(
                  label: Text(byAmt ? '₹${qty(v)}' : qty(v)),
                  onPressed: () => pickChip(v),
                ),
            ]),
            if (q > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  byAmt ? '${money(val ?? 0)}  →  ${qty(q)} qty' : '${qty(q)} qty  →  ${money(r2(q * widget.item.price))}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: brand),
                ),
              ),
            const SizedBox(height: 14),
            Row(children: [
              OutlinedButton(
                style: bigOutline,
                onPressed: () => Navigator.pop(context, 0.0),
                child: const Text('Hatao'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: bigBtn,
                  onPressed: () => Navigator.pop(context, q),
                  child: const Text('Save karo'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class TodaySalesPage extends StatelessWidget {
  final DateTime? day;
  const TodaySalesPage({super.key, this.day});

  Future<void> undo(BuildContext context, Sale s) async {
    final ok = await confirm(
      context,
      'Ye bikri hatayein?',
      '${s.summary}\n${money(s.amt)}\n\nStock wapas jud jayega${s.eid != null ? ' aur customer ka udhaar hat jayega' : ''}.',
      ok: 'Hatao',
    );
    if (!ok) return;
    final miss = store.undoSale(s);
    if (!context.mounted) return;
    snack(context, miss > 0 ? 'Bikri hata di. Kuch item nahi mile, unka stock wapas nahi juda.' : 'Bikri hata di. Stock wapas jud gaya.');
  }

  Future<void> openBill(BuildContext context, Sale s) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: paper,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: store,
            builder: (context, _) {
              final cur = store.sales.where((x) => x.id == s.id).firstOrNull;
              if (cur == null) return const SizedBox.shrink();
              return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Bill - ${money(cur.amt)}', style: const TextStyle(fontFamily: serif, fontSize: 24, fontWeight: FontWeight.w800)),
                Text('${timeText(cur.t)}  ${cur.payLabel}', style: const TextStyle(color: muted)),
                const SizedBox(height: 12),
                for (var i = 0; i < cur.lines.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                    child: Row(children: [
                      Expanded(child: Text('${cur.lines[i].name} x${qty(cur.lines[i].q)}')),
                      Text(money(cur.lines[i].amt), style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          final lineName = cur.lines[i].name;
                          final ok = await confirm(
                            context,
                            '$lineName wapas lein?',
                            'Stock wapas jud jayega aur bill amount ghat jayega.',
                            ok: 'Wapas lo',
                          );
                          if (!ok) return;
                          final last = cur.lines.length == 1;
                          final stockOk = store.returnSaleLine(cur, i);
                          if (last && c.mounted) Navigator.pop(c);
                          if (context.mounted) {
                            snack(context, stockOk ? '$lineName wapas ho gaya.' : '$lineName wapas ho gaya (item stock se hat chuka tha).');
                          }
                        },
                        child: const Text('Wapas', style: TextStyle(color: warn)),
                      ),
                    ]),
                  ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => sendBill(context, cur), child: const Text('Bill bhejo'))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: warn, foregroundColor: paper, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                      onPressed: () async {
                        Navigator.pop(c);
                        await undo(context, cur);
                      },
                      child: const Text('Pura undo'),
                    ),
                  ),
                ]),
              ]);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final target = day ?? DateTime.now();
    final isNow = sameDay(DateTime.now().millisecondsSinceEpoch, target);
    final titleText = isNow ? 'Aaj ki bikri' : '${dateText(target.millisecondsSinceEpoch)} ki bikri';
    return Scaffold(
      appBar: AppBar(title: Text(titleText, style: const TextStyle(fontWeight: FontWeight.w700))),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.salesForDay(target).reversed.toList();
          if (list.isEmpty) return Empty(isNow ? 'Aaj abhi koi bikri nahi' : 'Is din koi bikri nahi hui', 'Jo bikri hogi woh yahan dikhegi.');
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
            itemBuilder: (_, k) {
              final s = list[k];
              final cn = store.custName(s.cid);
              final meta = '${timeText(s.t)}  ${s.payLabel}${cn.isEmpty ? '' : ' - $cn'}${s.discount > 0 ? '  |  Chhoot ${money(s.discount)}' : ''}';
              return InkWell(
                onTap: s.lines.isNotEmpty ? () => openBill(context, s) : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(meta, style: TextStyle(color: s.isUpi ? goodC : muted)),
                      ]),
                    ),
                    Text(money(s.amt), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    IconButton(
                      onPressed: () => sendBill(context, s),
                      icon: const Icon(Icons.share_outlined, size: 20, color: brand),
                      tooltip: 'Bill bhejo',
                    ),
                    if (s.canUndo)
                      TextButton(onPressed: () => undo(context, s), child: const Text('Undo', style: TextStyle(color: warn)))
                    else
                      const SizedBox(width: 8),
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

Future<String?> pickCustomer(BuildContext context) =>
    showModalBottomSheet<String>(context: context, isScrollControlled: true, backgroundColor: paper, builder: (c) => const PickCust());

class PickCust extends StatefulWidget {
  const PickCust({super.key});
  @override
  State<PickCust> createState() => _PickCustState();
}

class _PickCustState extends State<PickCust> {
  final name = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = name.text.trim().toLowerCase();
    final list = store.custs.where((c) => q.isEmpty || c.name.toLowerCase().contains(q)).toList();
    final exists = store.custs.any((c) => c.name.toLowerCase() == q);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Select customer', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.words,
              decoration: deco('Type a name to search or add', prefix: const Icon(Icons.search)),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final c in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.name),
                    trailing: Text(money(store.balance(c.id)), style: const TextStyle(color: muted)),
                    onTap: () => Navigator.pop(context, c.id),
                  ),
              ]),
            ),
            if (q.isNotEmpty && !exists) ...[
              const SizedBox(height: 8),
              FilledButton(
                style: bigBtn,
                onPressed: () {
                  final c = store.addCust(name.text.trim(), '');
                  Navigator.pop(context, c.id);
                },
                child: Text('Add "${name.text.trim()}" as new customer'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class KhataPage extends StatefulWidget {
  const KhataPage({super.key});
  @override
  State<KhataPage> createState() => _KhataPageState();
}

class _KhataPageState extends State<KhataPage> {
  String query = '';
  bool onlyDue = false;

  Future<void> add(BuildContext context) async {
    final r = await form(context, 'Naya customer', ['Naam', 'Phone (optional)'], ['', ''], phones: {1});
    if (r == null) return;
    if (r[0].isEmpty) {
      if (context.mounted) snack(context, 'Customer ka naam daalein.');
      return;
    }
    store.addCust(r[0], r[1]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final bals = store.balances();
          double dueSum = 0, advSum = 0;
          for (final c in store.custs) {
            final b = bals[c.id] ?? 0;
            if (b > 0) dueSum += b;
            if (b < 0) advSum += -b;
          }
          dueSum = r2(dueSum);
          advSum = r2(advSum);
          final q = query.trim().toLowerCase();
          final list = store.custs.where((c) {
            if (onlyDue && (bals[c.id] ?? 0) <= 0.004) return false;
            if (q.isEmpty) return true;
            return c.name.toLowerCase().contains(q) || c.phone.contains(q);
          }).toList()
            ..sort((a, b) => (bals[b.id] ?? 0).compareTo(bals[a.id] ?? 0));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header('Khata', trailing: FilledButton.icon(onPressed: () => add(context), icon: const Icon(Icons.add, size: 18), label: const Text('Customer'))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Aapko milega', style: TextStyle(color: muted)),
                  const SizedBox(height: 4),
                  Text(money(dueSum), style: TextStyle(fontFamily: serif, fontSize: 36, fontWeight: FontWeight.w800, color: dueSum > 0 ? warn : ink)),
                  if (advSum > 0.004)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Advance jama: ${money(advSum)}', style: const TextStyle(color: goodC, fontWeight: FontWeight.w600)),
                    ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: bigOutline,
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemindPage())),
                    child: const Text('Yaad dilao'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => matchUpi(context), child: const Text('Match UPI'))),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: bigOutline,
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SuppliersPage())),
                    child: const Text('Thok'),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => query = v),
                    decoration: deco('Customer dhundo', prefix: const Icon(Icons.search)),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Baaki'),
                  selected: onlyDue,
                  onSelected: (v) => setState(() => onlyDue = v),
                ),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? Empty(
                      store.custs.isEmpty ? 'Abhi koi customer nahi' : 'Koi customer nahi mila',
                      store.custs.isEmpty ? 'Customer jodo aur udhaar/jama track karo.' : 'Search ya filter badal kar dekho.',
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox.shrink(),
                      itemBuilder: (_, k) {
                        final c = list[k];
                        final b = bals[c.id] ?? 0;
                        return InkWell(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustPage(c.id))),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
                            child: Row(children: [
                              CircleAvatar(radius: 22, backgroundColor: mist, child: Text(c.name.trim().isEmpty ? '?' : c.name.trim()[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, color: brand, fontSize: 18))),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                  if (c.phone.isNotEmpty) Text(c.phone, style: const TextStyle(color: muted)),
                                ]),
                              ),
                              Text(money(b), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: b > 0 ? warn : (b < 0 ? goodC : muted))),
                              const Icon(Icons.chevron_right, color: muted),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class CustPage extends StatelessWidget {
  final String id;
  const CustPage(this.id, {super.key});

  Future<void> entry(BuildContext context, bool credit) async {
    final r = await form(context, credit ? 'Udhaar diya' : 'Jama hua', ['Rakam (₹)', 'Note (optional)'], ['', ''], nums: {0});
    if (r == null) return;
    final a = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (a <= 0) {
      if (context.mounted) snack(context, 'Sahi rakam daalein.');
      return;
    }
    store.addEntry(id, credit, a, r[1]);
  }

  Future<void> removeEntry(BuildContext context, Entry e) async {
    final ok = await confirm(context, 'Ye entry hatayein?', '${e.credit ? 'Udhaar diya' : 'Jama hua'} ${money(e.amt)}', ok: 'Hatao');
    if (ok) store.deleteEntry(e);
  }

  Future<void> menu(BuildContext context, Cust cu, String v) async {
    if (v == 'edit') {
      final r = await form(context, 'Customer edit karo', ['Naam', 'Phone (optional)'], [cu.name, cu.phone], phones: {1});
      if (r == null) return;
      if (r[0].isEmpty) {
        if (context.mounted) snack(context, 'Naam khali nahi ho sakta.');
        return;
      }
      cu.name = r[0];
      cu.phone = r[1];
      store.save();
    } else if (v == 'remind') {
      await Clipboard.setData(ClipboardData(text: remindText(cu)));
      if (!context.mounted) return;
      snack(context, 'Reminder copy ho gaya. WhatsApp ya SMS mein paste karein.');
    } else if (v == 'stmt') {
      await sendStatement(context, cu);
    } else if (v == 'del') {
      final b = store.balance(cu.id);
      final n = store.ledger.where((e) => e.cid == cu.id).length;
      final ok = await confirm(
        context,
        '${cu.name} ko hatayein?',
        '${b > 0.004 ? 'Inka ${money(b)} baaki hai. ' : ''}Saari $n entries hat jayengi.',
        ok: 'Hatao',
      );
      if (!ok) return;
      store.deleteCust(cu.id);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final found = store.custs.where((x) => x.id == id).toList();
        if (found.isEmpty) return const Scaffold();
        final cu = found.first;
        final bal = store.balance(id);
        final hist = store.ledger.where((e) => e.cid == id).toList()..sort((a, b) => b.t.compareTo(a.t));
        return Scaffold(
          appBar: AppBar(
            title: Text(cu.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => menu(context, cu, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit customer')),
                  const PopupMenuItem(value: 'stmt', child: Text('Pura hisaab bhejo (WhatsApp)')),
                  if (bal > 0) const PopupMenuItem(value: 'remind', child: Text('Reminder copy karo')),
                  const PopupMenuItem(value: 'del', child: Text('Customer hatao')),
                ],
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bal < 0 ? 'Advance jama' : 'Baaki rakam', style: const TextStyle(color: muted)),
                const SizedBox(height: 4),
                Text(money(bal.abs()), style: TextStyle(fontFamily: serif, fontSize: 42, fontWeight: FontWeight.w800, color: bal > 0 ? warn : (bal < 0 ? goodC : ink))),
                if (cu.phone.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(cu.phone, style: const TextStyle(color: muted))),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => entry(context, true), child: const Text('Udhaar diya'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(style: bigBtn, onPressed: () => entry(context, false), child: const Text('Jama hua'))),
            ]),
            if (bal > 0.004 && cu.phone.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => sendReminder(context, cu), child: const Text('WhatsApp yaad dilao'))),
                const SizedBox(width: 10),
                OutlinedButton(style: bigOutline, onPressed: () => sendReminder(context, cu, sms: true), child: const Text('SMS')),
              ]),
            ],
            const SizedBox(height: 24),
            const Text('Hisaab history', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (hist.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Abhi koi entry nahi.', style: TextStyle(color: muted))),
            for (final e in hist)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.credit ? 'Udhaar diya' : 'Jama hua', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(e.note.isEmpty ? dateText(e.t) : '${dateText(e.t)}  ${e.note}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  Text('${e.credit ? '+' : '-'}${money(e.amt)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: e.credit ? warn : goodC)),
                  if (e.sid == null)
                    IconButton(onPressed: () => removeEntry(context, e), icon: const Icon(Icons.close, size: 18, color: muted), tooltip: 'Entry hatao')
                  else
                    const SizedBox(width: 12),
                ]),
              ),
          ]),
        );
      },
    );
  }
}

class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key});
  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  String query = '';

  Future<void> edit(Item? it) async {
    final r = await form(
      context,
      it == null ? 'Naya item' : 'Item edit karo',
      ['Naam', 'Bikri rate (₹)', 'Kharid rate (optional)', 'Stock (khali = nahi ginna)', 'Kam stock alert', 'Unit (kg, gm, ltr, pkt, pcs)'],
      [
        it?.name ?? '',
        it == null ? '' : qty(it.price),
        (it == null || it.cost <= 0) ? '' : qty(it.cost),
        (it == null || !it.track) ? '' : qty(it.stock),
        it == null ? '3' : qty(it.low),
        it?.unit ?? '',
      ],
      nums: {1, 2, 3, 4},
    );
    if (r == null) return;
    if (r[0].isEmpty) {
      if (mounted) snack(context, 'Item ka naam daalein.');
      return;
    }
    double parseN(String s) => double.tryParse(s.replaceAll(',', '.')) ?? 0;
    final price = parseN(r[1]);
    if (price <= 0) {
      if (mounted) snack(context, 'Sahi bikri rate daalein.');
      return;
    }
    final cost = parseN(r[2]).clamp(0.0, double.infinity);
    final tracked = r[3].isNotEmpty;
    final stock = tracked ? parseN(r[3]).clamp(0.0, double.infinity) : 0.0;
    final low = r[4].isEmpty ? 3.0 : parseN(r[4]).clamp(0.0, double.infinity);
    final unit = r[5].trim();
    if (it == null) {
      store.items.add(Item(newId(), r[0], price, cost, stock, track: tracked, low: low, unit: unit));
    } else {
      it.name = r[0];
      it.price = price;
      it.cost = cost;
      it.track = tracked;
      it.stock = stock;
      it.low = low;
      it.unit = unit;
    }
    store.save();
  }

  Future<void> attachCode(Item it) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanPage(
          title: '${it.name} ka barcode scan karein',
          onCode: (code) {
            final other = store.itemByCode(code);
            if (other != null && other.id != it.id) return ScanResult('Ye barcode ${other.name} par pehle se laga hai', false);
            it.code = code;
            store.save();
            return const ScanResult('Save ho gaya', true, close: true);
          },
        ),
      ),
    );
    if (mounted && it.code.isNotEmpty) snack(context, '${it.name} ka barcode save ho gaya.');
  }

  Future<void> restock(Item it) async {
    final r = await form(context, 'Stock jodo - ${it.name}', ['Kitna aaya?${it.unit.isEmpty ? '' : ' (${it.unit})'}'], [''], nums: {0});
    if (r == null) return;
    final n = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (n <= 0) {
      if (mounted) snack(context, 'Sahi matra daalein.');
      return;
    }
    if (!it.track) {
      it.track = true;
      it.stock = 0;
    }
    it.stock = r3(it.stock + n);
    store.save();
  }

  Future<void> remove(Item it) async {
    if (await confirm(context, 'Delete item?', it.name)) {
      store.items.removeWhere((x) => x.id == it.id);
      store.save();
    }
  }

  Future<void> openCatalog() async {
    final n = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => const CatalogPage()));
    if (n != null && n > 0 && mounted) snack(context, '$n items added. You can now sell them from the Sell tab.');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final q = query.trim().toLowerCase();
          final list = store.items.where((i) => q.isEmpty || i.name.toLowerCase().contains(q)).toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header('Stock', trailing: FilledButton.icon(onPressed: () => edit(null), icon: const Icon(Icons.add, size: 18), label: const Text('Item'))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: OutlinedButton.icon(
                style: bigOutline,
                onPressed: openCatalog,
                icon: const Icon(Icons.playlist_add),
                label: const Text('Add from ready list'),
              ),
            ),
            if (store.items.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Item dhundo', prefix: const Icon(Icons.search))),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No items yet', 'Tap "Add from ready list" or add your first product with the Item button.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox.shrink(),
                      itemBuilder: (_, k) {
                        final it = list[k];
                        return Padding(
                          padding: const EdgeInsets.only(left: 20, right: 4, top: 8, bottom: 8),
                          child: Row(children: [
                            AnimEmoji(it.name),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                Text('${money(it.price)}${it.unit.isEmpty ? '' : '/${it.unit}'}  ${it.stockText}', style: TextStyle(color: it.isLow ? warn : muted)),
                                if (it.expiryText.isNotEmpty)
                                  Text(it.expiryText, style: TextStyle(color: it.isExpiringSoon ? warn : muted, fontSize: 12, fontWeight: it.isExpiringSoon ? FontWeight.w700 : FontWeight.normal)),
                                if (it.code.isNotEmpty) Text('Barcode ${it.code}', style: const TextStyle(color: muted, fontSize: 12)),
                              ]),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') edit(it);
                                if (v == 'stock') restock(it);
                                if (v == 'del') remove(it);
                                if (v == 'scan') attachCode(it);
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'stock', child: Text('Add stock')),
                                PopupMenuItem(value: 'scan', child: Text(it.code.isEmpty ? 'Scan barcode' : 'Change barcode')),
                                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                const PopupMenuItem(value: 'del', child: Text('Delete')),
                              ],
                            ),
                          ]),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final ctrls = <String, TextEditingController>{};
  String query = '';

  @override
  void dispose() {
    for (final c in ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController ctrl(String n) => ctrls.putIfAbsent(n, () => TextEditingController());

  void done() {
    final have = <String>{for (final i in store.items) i.name.toLowerCase()};
    var n = 0;
    ctrls.forEach((name, c) {
      final r = double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
      if (r <= 0 || have.contains(name.toLowerCase())) return;
      store.items.add(Item(newId(), name, r, 0, 0, track: false));
      have.add(name.toLowerCase());
      n++;
    });
    if (n == 0) {
      snack(context, 'Type a price next to the items you sell.');
      return;
    }
    store.save();
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) {
    final have = <String>{for (final i in store.items) i.name.toLowerCase()};
    final q = query.trim().toLowerCase();
    final rows = <Widget>[];
    for (final g in catalog) {
      final names = g.items.where((n) => !have.contains(n.toLowerCase()) && (q.isEmpty || n.toLowerCase().contains(q))).toList();
      if (names.isEmpty) continue;
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
        child: Text(g.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ));
      for (final n in names) {
        rows.add(Padding(
          key: ValueKey(n),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(children: [
            AnimEmoji(n, size: 24),
            const SizedBox(width: 8),
            Expanded(child: Text(n, style: const TextStyle(fontSize: 15))),
            SizedBox(
              width: 100,
              child: TextField(
                controller: ctrl(n),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.right,
                decoration: deco('Price'),
              ),
            ),
          ]),
        ));
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Ready list', style: TextStyle(fontWeight: FontWeight.w700))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text('Type the selling price next to every item you sell. Leave the rest empty.', style: const TextStyle(color: muted)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Search', prefix: const Icon(Icons.search))),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Empty('Nothing to show', 'All matching items are already added.')
              : ListView.builder(itemCount: rows.length, itemBuilder: (_, k) => rows[k]),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
            child: FilledButton(style: bigBtn, onPressed: done, child: const Text('Add items with a price')),
          ),
        ),
      ]),
    );
  }
}

class ReportPage extends StatelessWidget {
  const ReportPage({super.key});

  Widget stat(String label, String value, {Color? color}) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color ?? ink)),
          ]),
        ),
      );

  Widget title(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      );

  Future<void> editSettings(BuildContext context) async {
    final r = await form(
      context,
      'Dukaan ki jaankari',
      ['Dukaan ka naam', 'Phone (optional)', 'Address (optional)', 'UPI ID (optional)', 'App PIN (4 digit, khali = off)'],
      [store.shopName, store.shopPhone, store.shopAddress, store.shopUpi, store.appPin],
      phones: {1, 4},
    );
    if (r == null) return;
    final pin = r[4].replaceAll(RegExp(r'[^0-9]'), '');
    if (r[4].isNotEmpty && pin.length != 4) {
      if (context.mounted) snack(context, 'PIN 4 ank (digits) ka hona chahiye, ya khali chhod dein.');
      return;
    }
    store.updateSettings(name: r[0], phone: r[1], address: r[2], upi: r[3], pin: pin);
    if (context.mounted) snack(context, 'Dukaan ki jaankari save ho gayi.');
  }

  Future<void> exportCsv(BuildContext context) async {
    final b = StringBuffer('Type,Date,Details,Payment,Amount,Profit/Note\n');
    String esc(String s) => '"${s.replaceAll('"', '""')}"';
    for (final s in store.sales) {
      b.writeln('Sale,${dateText(s.t)} ${timeText(s.t)},${esc(s.summary)},${s.payLabel},${s.amt.toStringAsFixed(2)},${s.profit.toStringAsFixed(2)}');
    }
    for (final e in store.expenses) {
      b.writeln('Expense,${dateText(e.t)} ${timeText(e.t)},${esc(e.note)},Cash,${e.amt.toStringAsFixed(2)},');
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (context.mounted) snack(context, 'CSV report copy ho gaya. Excel / Google Sheets mein paste karein.');
  }

  Future<void> addExp(BuildContext context) async {
    final r = await form(context, 'Kharcha likhein', ['Rakam (₹)', 'Kis cheez ka? (bijli, kiraya, maal...)'], ['', ''], nums: {0});
    if (r == null) return;
    final a = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (a <= 0) {
      if (context.mounted) snack(context, 'Sahi rakam daalein.');
      return;
    }
    store.addExpense(a, r[1].isEmpty ? 'Kharcha' : r[1]);
  }

  Future<void> removeExp(BuildContext context, Expense e) async {
    final ok = await confirm(context, 'Ye kharcha hatayein?', '${e.note}\n${money(e.amt)}', ok: 'Hatao');
    if (ok) store.deleteExpense(e);
  }

  Future<void> backup(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: store.backupJson()));
    store.markBackup();
    if (!context.mounted) return;
    snack(context, 'Backup copy ho gaya. WhatsApp (apne chat) ya Notes mein paste karein.');
  }

  Future<void> restore(BuildContext context) async {
    final d = await Clipboard.getData('text/plain');
    final txt = d?.text ?? '';
    final s = Snap.tryParse(txt);
    if (!context.mounted) return;
    if (s == null) {
      snack(context, 'Pehle backup text copy karein, phir dobara tap karein.');
      return;
    }
    final ok = await confirm(
      context,
      'Ye backup wapas layein?',
      'Ismein ${s.items.length} item, ${s.custs.length} customer aur ${s.sales.length} bill hain.\n\nAbhi ka data badal jayega. Restore ke baad Undo kar sakte ho.',
      ok: 'Restore',
    );
    if (!ok) return;
    store.restoreSnap(s);
    if (!context.mounted) return;
    snack(context, 'Backup restore ho gaya.');
  }

  Future<void> undoRestore(BuildContext context) async {
    final ok = await confirm(context, 'Restore se pehle wala data wapas layein?', 'Abhi ka data badal jayega.', ok: 'Wapas lao');
    if (!ok) return;
    final err = store.restorePrev();
    if (!context.mounted) return;
    snack(context, err ?? 'Purana data wapas aa gaya.');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final now = DateTime.now();
          final today = store.todaySales;
          final sum = today.fold(0.0, (s, x) => s + x.amt);
          final profit = today.fold(0.0, (s, x) => s + x.profit);
          final cashSales = today.where((x) => !x.isCredit && !x.isUpi).fold(0.0, (s, x) => s + x.amt);
          final upiSales = today.where((x) => !x.isCredit && x.isUpi).fold(0.0, (s, x) => s + x.amt);
          final creditSales = today.where((x) => x.isCredit).fold(0.0, (s, x) => s + x.amt);
          final paid = store.ledger.where((e) => !e.credit && isToday(e.t)).fold(0.0, (s, e) => s + e.amt);
          final manualCredit = store.ledger.where((e) => e.credit && e.sid == null && isToday(e.t)).fold(0.0, (s, e) => s + e.amt);
          final tExps = store.todayExpenses;
          final tExpSum = r2(tExps.fold(0.0, (s, e) => s + e.amt));
          final month = store.sales.where((x) {
            final d = DateTime.fromMillisecondsSinceEpoch(x.t);
            return d.year == now.year && d.month == now.month;
          }).toList();
          final mSum = month.fold(0.0, (s, x) => s + x.amt);
          final mProfit = month.fold(0.0, (s, x) => s + x.profit);
          final mExpSum = r2(store.expenses.where((e) {
            final d = DateTime.fromMillisecondsSinceEpoch(e.t);
            return d.year == now.year && d.month == now.month;
          }).fold(0.0, (s, e) => s + e.amt));
          final days = <MapEntry<DateTime, double>>[];
          for (var i = 0; i < 7; i++) {
            final d = DateTime(now.year, now.month, now.day - i);
            final t = store.salesForDay(d).fold(0.0, (s, x) => s + x.amt);
            days.add(MapEntry(d, t));
          }
          final low = store.items.where((i) => i.isLow).toList()..sort((a, b) => a.stock.compareTo(b.stock));
          final expiring = store.expiringItems;
          final hasData = store.items.isNotEmpty || store.custs.isNotEmpty || store.sales.isNotEmpty;
          final stale = hasData && (store.lastBackup == 0 || now.millisecondsSinceEpoch - store.lastBackup > 7 * 86400000);
          final dueTotal = store.totalDue;
          final advTotal = store.totalAdvance;
          final supDue = store.totalSupDue;
          return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Row(children: [
                const Expanded(child: Text('Hisaab', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700))),
                OutlinedButton.icon(
                  onPressed: () => editSettings(context),
                  icon: const Icon(Icons.store_outlined, size: 18),
                  label: Text(store.shopName.isEmpty ? 'Dukaan' : store.shopName),
                ),
              ]),
            ),
            if (stale)
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(14), border: Border.all(color: warn)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Data ka backup le lo', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(store.lastBackup == 0 ? 'Abhi tak ek bhi backup nahi liya hai.' : 'Pichhla backup 1 hafte se purana hai.', style: const TextStyle(color: muted)),
                  const SizedBox(height: 10),
                  FilledButton(onPressed: () => backup(context), child: const Text('Abhi backup copy karo')),
                ]),
              ),
            title('Aaj'),
            Row(children: [stat('Kul bikri', money(sum)), const SizedBox(width: 10), stat('Munafa', money(profit))]),
            const SizedBox(height: 10),
            Row(children: [stat('Cash (galla)', money(cashSales + paid)), const SizedBox(width: 10), stat('UPI / Online', money(upiSales), color: goodC)]),
            const SizedBox(height: 10),
            Row(children: [stat('Udhaar diya', money(creditSales + manualCredit), color: warn), const SizedBox(width: 10), stat('Kharcha', money(tExpSum))]),
            const SizedBox(height: 10),
            Row(children: [stat('Net bachat (Munafa - Kharcha)', money(r2(profit - tExpSum)), color: (profit - tExpSum) >= 0 ? goodC : warn)]),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Munafa tabhi sahi hai jab item mein kharid rate daala ho.', style: TextStyle(color: muted, fontSize: 12)),
            ),
            Row(children: [
              Expanded(child: title('Aaj ka kharcha')),
              TextButton.icon(onPressed: () => addExp(context), icon: const Icon(Icons.add, size: 18), label: const Text('Kharcha jodo')),
            ]),
            if (tExps.isEmpty) const Text('Aaj koi kharcha nahi likha.', style: TextStyle(color: muted)),
            for (final e in tExps.reversed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(child: Text(e.note.isEmpty ? 'Kharcha' : e.note)),
                  Text(money(e.amt), style: const TextStyle(fontWeight: FontWeight.w700, color: warn)),
                  IconButton(onPressed: () => removeExp(context, e), icon: const Icon(Icons.close, size: 18, color: muted), tooltip: 'Hatao'),
                ]),
              ),
            title('Is mahine'),
            Row(children: [stat('Kul bikri', money(mSum)), const SizedBox(width: 10), stat('Munafa', money(mProfit))]),
            const SizedBox(height: 10),
            Row(children: [stat('Kharcha', money(mExpSum)), const SizedBox(width: 10), stat('Net bachat', money(r2(mProfit - mExpSum)), color: (mProfit - mExpSum) >= 0 ? goodC : warn)]),
            const SizedBox(height: 10),
            Row(children: [
              stat('Kul baaki (khata)', money(dueTotal), color: dueTotal > 0 ? warn : ink),
              if (supDue > 0.004) ...[const SizedBox(width: 10), stat('Thok dena baaki', money(supDue), color: warn)],
              if (advTotal > 0.004 && supDue <= 0.004) ...[const SizedBox(width: 10), stat('Advance jama', money(advTotal), color: goodC)],
            ]),
            if (advTotal > 0.004 && supDue > 0.004) ...[
              const SizedBox(height: 10),
              Row(children: [stat('Advance jama', money(advTotal), color: goodC)]),
            ],
            title('Pichhle 7 din'),
            const Text('Kisi din par tap karke uske bills dekho.', style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 6),
            for (final e in days)
              InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TodaySalesPage(day: e.key))),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                  child: Row(children: [
                    Expanded(child: Text(sameDay(now.millisecondsSinceEpoch, e.key) ? 'Aaj' : dateText(e.key.millisecondsSinceEpoch))),
                    Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, size: 18, color: muted),
                  ]),
                ),
              ),
            if (expiring.isNotEmpty) ...[
              title('Expiry alert'),
              for (final i in expiring)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                  child: Row(children: [
                    Expanded(child: Text(i.name)),
                    Text(i.expiryText, style: const TextStyle(color: warn, fontWeight: FontWeight.w700)),
                  ]),
                ),
            ],
            title('Kam stock'),
            if (low.isEmpty) const Text('Sab stock theek hai.', style: TextStyle(color: muted)),
            for (final i in low)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(child: Text(i.name)),
                  Text(i.stock <= 0 ? 'Khatam' : '${qty(i.stock)}${i.unitSuffix} bacha', style: const TextStyle(color: warn, fontWeight: FontWeight.w700)),
                ]),
              ),
            if (low.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  style: bigOutline,
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReorderPage())),
                  child: const Text('Order list banao'),
                ),
              ),
            title('Backup & Export'),
            Text(
              store.lastBackup == 0 ? 'Abhi tak backup nahi liya.' : 'Pichhla backup: ${dateText(store.lastBackup)}, ${timeText(store.lastBackup)}',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 10),
            FilledButton(style: bigBtn, onPressed: () => backup(context), child: const Text('Backup copy karo')),
            const SizedBox(height: 10),
            OutlinedButton(style: bigOutline, onPressed: () => restore(context), child: const Text('Backup wapas lao (restore)')),
            const SizedBox(height: 10),
            OutlinedButton(style: bigOutline, onPressed: () => exportCsv(context), child: const Text('CSV report copy karo (Excel)')),
            if (store.hasPrev) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: () => undoRestore(context), child: const Text('Pichhla data wapas lao', style: TextStyle(color: warn))),
            ],
          ]);
        },
      ),
    );
  }
}

class PinGate extends StatefulWidget {
  const PinGate({super.key});
  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> {
  final ctl = TextEditingController();
  bool unlocked = false;
  String err = '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void check() {
    if (ctl.text.trim() == store.appPin) {
      setState(() {
        unlocked = true;
        err = '';
      });
    } else {
      setState(() {
        err = 'Galat PIN. Dobara try karein.';
        ctl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (store.appPin.isEmpty || unlocked) return const Home();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(store.shopName.isEmpty ? 'Dukan' : store.shopName,
                textAlign: TextAlign.center, style: const TextStyle(fontFamily: serif, fontSize: 36, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text('App kholne ke liye 4-digit PIN daalein', textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 24),
            TextField(
              controller: ctl,
              obscureText: true,
              maxLength: 4,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              onChanged: (v) {
                if (v.length == 4) check();
              },
              style: const TextStyle(fontSize: 28, letterSpacing: 10, fontWeight: FontWeight.w700),
              decoration: deco('PIN'),
            ),
            if (err.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(err, textAlign: TextAlign.center, style: const TextStyle(color: warn, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            FilledButton(style: bigBtn, onPressed: check, child: const Text('Unlock')),
          ]),
        ),
      ),
    );
  }
}

class SuppliersPage extends StatelessWidget {
  const SuppliersPage({super.key});

  Future<void> add(BuildContext context) async {
    final r = await form(context, 'Naya Supplier (Thok)', ['Naam', 'Phone (optional)'], ['', ''], phones: {1});
    if (r == null) return;
    if (r[0].isEmpty) {
      if (context.mounted) snack(context, 'Supplier ka naam daalein.');
      return;
    }
    store.addSupplier(r[0], r[1]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thok Khata (Suppliers)', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(onPressed: () => add(context), icon: const Icon(Icons.add), tooltip: 'Naya supplier'),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final bals = store.supBalances();
          final list = [...store.suppliers]..sort((a, b) => (bals[b.id] ?? 0).compareTo(bals[a.id] ?? 0));
          final total = store.totalSupDue;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Aapko dena baaki', style: TextStyle(color: muted)),
                  const SizedBox(height: 4),
                  Text(money(total), style: TextStyle(fontFamily: serif, fontSize: 34, fontWeight: FontWeight.w800, color: total > 0 ? warn : ink)),
                ]),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Empty('Abhi koi supplier nahi', 'Upar + button se wholesaler/supplier jodein.')
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, k) {
                        final s = list[k];
                        final b = bals[s.id] ?? 0;
                        return InkWell(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupDetailPage(s.id))),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                            decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
                            child: Row(children: [
                              CircleAvatar(radius: 22, backgroundColor: mist, child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, color: brand, fontSize: 18))),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                  if (s.phone.isNotEmpty) Text(s.phone, style: const TextStyle(color: muted)),
                                ]),
                              ),
                              Text(money(b), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: b > 0 ? warn : (b < 0 ? goodC : muted))),
                              const Icon(Icons.chevron_right, color: muted),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class SupDetailPage extends StatelessWidget {
  final String id;
  const SupDetailPage(this.id, {super.key});

  Future<void> entry(BuildContext context, bool bill) async {
    final r = await form(context, bill ? 'Maal liya (Bill)' : 'Payment diya', ['Rakam (₹)', 'Note (optional)'], ['', ''], nums: {0});
    if (r == null) return;
    final a = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (a <= 0) {
      if (context.mounted) snack(context, 'Sahi rakam daalein.');
      return;
    }
    store.addSupEntry(id, bill, a, r[1]);
  }

  Future<void> removeEntry(BuildContext context, SupEntry e) async {
    final ok = await confirm(context, 'Ye entry hatayein?', '${e.bill ? 'Maal liya' : 'Payment diya'} ${money(e.amt)}', ok: 'Hatao');
    if (ok) store.deleteSupEntry(e);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final found = store.suppliers.where((x) => x.id == id).toList();
        if (found.isEmpty) return const Scaffold();
        final s = found.first;
        final bal = store.supBalance(id);
        final hist = store.supLedger.where((e) => e.supId == id).toList()..sort((a, b) => b.t.compareTo(a.t));
        return Scaffold(
          appBar: AppBar(
            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              IconButton(
                onPressed: () async {
                  final ok = await confirm(context, '${s.name} ko hatayein?', 'Saari entries hat jayengi.', ok: 'Hatao');
                  if (!ok) return;
                  store.deleteSupplier(s.id);
                  if (context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline, color: warn),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bal < 0 ? 'Advance diya' : 'Dena baaki', style: const TextStyle(color: muted)),
                const SizedBox(height: 4),
                Text(money(bal.abs()), style: TextStyle(fontFamily: serif, fontSize: 42, fontWeight: FontWeight.w800, color: bal > 0 ? warn : (bal < 0 ? goodC : ink))),
                if (s.phone.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(s.phone, style: const TextStyle(color: muted))),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => entry(context, true), child: const Text('Maal liya'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(style: bigBtn, onPressed: () => entry(context, false), child: const Text('Payment diya'))),
            ]),
            const SizedBox(height: 24),
            const Text('Hisaab history', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (hist.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Abhi koi entry nahi.', style: TextStyle(color: muted))),
            for (final e in hist)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.bill ? 'Maal liya' : 'Payment diya', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(e.note.isEmpty ? dateText(e.t) : '${dateText(e.t)}  ${e.note}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  Text('${e.bill ? '+' : '-'}${money(e.amt)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: e.bill ? warn : goodC)),
                  IconButton(onPressed: () => removeEntry(context, e), icon: const Icon(Icons.close, size: 18, color: muted), tooltip: 'Hatao'),
                ]),
              ),
          ]),
        );
      },
    );
  }
}
