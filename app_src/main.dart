import 'dart:convert';
import 'package:flutter/material.dart';
import 'phase2.dart';
import 'phase3.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'catalog.dart';
import 'emoji.dart';

const ink = Color(0xFF111111);
const paper = Color(0xFFFFFFFF);
const mist = Color(0xFFF4F4F2);
const line = Color(0xFFE6E6E2);
const muted = Color(0xFF7A7A72);
const warn = Color(0xFFB3261E);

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
  String code;
  List<Map<String, dynamic>> priceHistory;
  List<Map<String, dynamic>> batches;
  Item(this.id, this.name, this.price, this.cost, this.stock,
      {this.track = true, this.low = 3, this.code = '', List<Map<String, dynamic>>? priceHistory, List<Map<String, dynamic>>? batches})
      : priceHistory = priceHistory ?? [], batches = batches ?? [];
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'price': price, 'cost': cost, 'stock': stock, 'track': track, 'low': low, 'code': code, 'priceHistory': priceHistory, 'batches': batches};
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
      priceHistory: ((j['priceHistory'] as List?) ?? [])
          .whereType<Map>()
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList(),
      batches: ((j['batches'] as List?) ?? [])
          .whereType<Map>()
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList(),
    );
  }
  double get batchStock => batches.fold<double>(0, (sum, b) => sum + ((b['qty'] as num?) ?? 0).toDouble());
  double get expiredBatchStock => activeBatches.where((b) => DateTime.tryParse((b['expiry'] ?? '').toString())?.isBefore(DateTime.now()) ?? false).fold<double>(0, (sum, b) => sum + ((b['qty'] as num?) ?? 0).toDouble());
  double get sellableStock => (stock - expiredBatchStock).clamp(0, stock).toDouble();
  List<Map<String, dynamic>> get activeBatches => batches.where((b) => ((b['qty'] as num?) ?? 0).toDouble() > 0).toList();
  bool get hasExpiredBatch => activeBatches.any((b) => DateTime.tryParse((b['expiry'] ?? '').toString())?.isBefore(DateTime.now()) ?? false);
  bool get hasNearExpiryBatch => activeBatches.any((b) { final d = DateTime.tryParse((b['expiry'] ?? '').toString()); return d != null && !d.isBefore(DateTime.now()) && d.isBefore(DateTime.now().add(const Duration(days: 31))); });
  bool get isLow => track && stock <= low;
  String get stockText => !track ? 'Stock not tracked' : (stock <= 0 ? 'Out of stock' : '${qty(stock)} in stock');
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
  List<Map<String, dynamic>> batchAllocations;
  Line(this.iid, this.name, this.q, this.amt, this.ds, {List<Map<String, dynamic>>? batchAllocations}) : batchAllocations = batchAllocations ?? [];
  Map<String, dynamic> toJson() => {'iid': iid, 'name': name, 'q': q, 'amt': amt, 'ds': ds, 'batchAllocations': batchAllocations};
  factory Line.fromJson(Map<String, dynamic> j) => Line(
        j['iid'] as String,
        j['name'] as String,
        (j['q'] as num).toDouble(),
        (j['amt'] as num).toDouble(),
        ((j['ds'] as num?) ?? 0).toDouble(),
        batchAllocations: ((j['batchAllocations'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
}

class Sale {
  String id, summary;
  int t;
  double amt, profit;
  List<Line> lines;
  String? cid, eid;
  Sale(this.id, this.t, this.amt, this.profit, this.summary, {this.lines = const [], this.cid, this.eid});
  bool get canUndo => lines.isNotEmpty;
  Map<String, dynamic> toJson() => {
        'id': id,
        't': t,
        'amt': amt,
        'profit': profit,
        'summary': summary,
        'lines': lines.map((e) => e.toJson()).toList(),
        'cid': cid,
        'eid': eid,
      };
  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
        j['id'] as String,
        (j['t'] as num).toInt(),
        (j['amt'] as num).toDouble(),
        ((j['profit'] as num?) ?? 0).toDouble(),
        (j['summary'] as String?) ?? '',
        lines: ((j['lines'] as List?) ?? const []).map((e) => Line.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        cid: j['cid'] as String?,
        eid: j['eid'] as String?,
      );
}

class Snap {
  final List<Item> items;
  final List<Cust> custs;
  final List<Entry> ledger;
  final List<Sale> sales;
  Snap(this.items, this.custs, this.ledger, this.sales);

  static Snap parse(String raw) {
    final m = jsonDecode(raw);
    if (m is! Map) throw const FormatException('bad backup');
    List<T> read<T>(String k, T Function(Map<String, dynamic>) f) {
      final v = m[k];
      if (v is! List) throw const FormatException('bad backup');
      return v.map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    }

    return Snap(read('items', Item.fromJson), read('custs', Cust.fromJson), read('ledger', Entry.fromJson), read('sales', Sale.fromJson));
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
  SharedPreferences? prefs;

  static const key = 'dukan_v2';
  static const prevKey = 'dukan_v2_prev';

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
  }

  Map<String, dynamic> _data() => {
        'items': items.map((e) => e.toJson()).toList(),
        'custs': custs.map((e) => e.toJson()).toList(),
        'ledger': ledger.map((e) => e.toJson()).toList(),
        'sales': sales.map((e) => e.toJson()).toList(),
      };

  void save() {
    prefs?.setString(key, jsonEncode(_data()));
    notifyListeners();
  }

  String backupJson() => jsonEncode({'app': 'dukan', 'v': 3, ..._data()});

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
    if (p == null) return 'Nothing to undo.';
    final s = Snap.tryParse(p);
    if (s == null) return 'Previous data could not be read.';
    restoreSnap(s);
    return null;
  }

  double balance(String cid) => ledger.where((e) => e.cid == cid).fold(0.0, (s, e) => s + (e.credit ? e.amt : -e.amt));
  double get totalDue => custs.fold(0.0, (s, c) => s + balance(c.id));
  List<Sale> get todaySales => sales.where((s) => isToday(s.t)).toList();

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
        m[l.iid] = (m[l.iid] ?? 0) + 1;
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

  List<String> recordSale(Map<String, double> cart, String? cid) {
    final warns = <String>[];
    final lines = <Line>[];
    double amt = 0, profit = 0;
    for (final e in cart.entries) {
      final it = itemById(e.key);
      if (it == null) continue;
      final q = e.value;
      final a = r2(it.price * q);
      var ds = 0.0;
      final allocations = <Map<String, dynamic>>[];
      if (it.track) {
        final availableToSell = it.sellableStock;
        ds = q < availableToSell ? q : availableToSell;
        if (q > availableToSell) warns.add(it.name);
        var remaining = ds;
        final batches = it.activeBatches.where((batch) => !(DateTime.tryParse((batch['expiry'] ?? '').toString())?.isBefore(DateTime.now()) ?? false)).toList()..sort((a, b) =>
            (DateTime.tryParse((a['expiry'] ?? '').toString()) ?? DateTime(9999)).compareTo(
            DateTime.tryParse((b['expiry'] ?? '').toString()) ?? DateTime(9999)));
        for (final batch in batches) {
          if (remaining <= 0) break;
          final available = ((batch['qty'] as num?) ?? 0).toDouble();
          final take = remaining < available ? remaining : available;
          if (take <= 0) continue;
          batch['qty'] = r3(available - take);
          allocations.add({'batchId': batch['id'], 'qty': take});
          remaining = r3(remaining - take);
        }
        it.stock = r3(it.stock - ds);
      }
      if (it.cost > 0) profit += (it.price - it.cost) * q;
      amt += a;
      lines.add(Line(it.id, it.name, q, a, ds, batchAllocations: allocations));
    }
    if (lines.isEmpty) return warns;
    amt = r2(amt);
    profit = r2(profit);
    final now = DateTime.now().millisecondsSinceEpoch;
    final sid = newId();
    final summary = lines.map((l) => '${l.name} x${qty(l.q)}').join(', ');
    String? eid;
    if (cid != null) {
      eid = newId();
      ledger.add(Entry(eid, cid, true, amt, now, summary, sid: sid));
    }
    sales.add(Sale(sid, now, amt, profit, summary, lines: lines, cid: cid, eid: eid));
    save();
    return warns;
  }

  int undoSale(Sale s) {
    var missing = 0;
    for (final l in s.lines) {
      final it = itemById(l.iid);
      if (it == null) {
        if (l.ds > 0) missing++;
        continue;
      }
      if (it.track) {
        it.stock = r3(it.stock + l.ds);
        for (final allocation in l.batchAllocations) {
          final batchId = allocation['batchId']?.toString();
          Map<String, dynamic>? batch;
          for (final candidate in it.batches) { if (candidate['id']?.toString() == batchId) { batch = candidate; break; } }
          if (batch != null) {
            batch['qty'] = r3(((batch['qty'] as num?) ?? 0).toDouble() + ((allocation['qty'] as num?) ?? 0).toDouble());
          }
        }
      }
    }
    if (s.eid != null) ledger.removeWhere((e) => e.id == s.eid);
    sales.removeWhere((x) => x.id == s.id);
    save();
    return missing;
  }
}

final store = Store();

final bigBtn = FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
);

final bigOutline = OutlinedButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  foregroundColor: ink,
  side: const BorderSide(color: line),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
);

InputDecoration deco(String label, {Widget? prefix}) => InputDecoration(
      labelText: label,
      prefixIcon: prefix,
      filled: true,
      fillColor: mist,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    );

void snack(BuildContext c, String m) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating, backgroundColor: ink));
}

Future<List<String>?> form(BuildContext ctx, String title, List<String> labels, List<String> init, {Set<int> nums = const {}}) {
  final cs = [for (var i = 0; i < labels.length; i++) TextEditingController(text: init[i])];
  return showDialog<List<String>>(
    context: ctx,
    builder: (c) => AlertDialog(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: cs[i],
                autofocus: i == 0,
                textCapitalization: nums.contains(i) ? TextCapitalization.none : TextCapitalization.words,
                keyboardType: nums.contains(i) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                decoration: deco(labels[i]).copyWith(
                  suffixIcon: nums.contains(i) ? IconButton(
                    tooltip: 'Choose with number wheel', icon: const Icon(Icons.unfold_more),
                    onPressed: () => showNumberWheel(c, cs[i], labels[i]),
                  ) : null,
                ),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel', style: TextStyle(color: muted))),
        FilledButton(onPressed: () => Navigator.pop(c, cs.map((e) => e.text.trim()).toList()), child: const Text('Save')),
      ],
    ),
  );
}

Future<void> showNumberWheel(BuildContext context, TextEditingController controller, String label) async {
  final current = double.tryParse(controller.text.trim().replaceAll(',', '.')) ?? 0;
  final start = current.round().clamp(0, 1000000).toInt();
  final picked = await showModalBottomSheet<int>(
    context: context, backgroundColor: paper, isScrollControlled: true,
    builder: (sheetContext) {
      var selected = start;
      return SafeArea(child: SizedBox(height: 330, child: StatefulBuilder(
        builder: (context, setSheetState) => Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 16, 12, 8), child: Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            TextButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(sheetContext, selected), child: const Text('Use value')),
          ])),
          const Divider(height: 1),
          Expanded(child: ListWheelScrollView.useDelegate(
            controller: FixedExtentScrollController(initialItem: start), itemExtent: 58,
            perspective: 0.003, diameterRatio: 1.8, physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (value) => setSheetState(() => selected = value),
            childDelegate: ListWheelChildBuilderDelegate(childCount: 1000001, builder: (context, index) => Center(
              child: Text(index.toString(), style: TextStyle(fontSize: index == selected ? 30 : 22,
                fontWeight: index == selected ? FontWeight.w700 : FontWeight.w400,
                color: index == selected ? ink : muted.withOpacity(0.55))),
            )),
          )),
          const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('Scroll to choose a number', style: TextStyle(color: muted))),
        ]),
      )));
    },
  );
  if (picked != null) {
    controller.text = picked.toString();
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
  }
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
        Expanded(child: Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700))),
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
          primary: ink,
          onPrimary: paper,
          secondary: ink,
          onSecondary: paper,
          surface: paper,
          onSurface: ink,
          outline: line,
          error: warn,
        ),
        scaffoldBackgroundColor: paper,
        appBarTheme: const AppBarTheme(backgroundColor: paper, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: paper, indicatorColor: mist, elevation: 0),
      ),
      home: const Home(),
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
          NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Sell'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Credit'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Items'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Report'),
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
  String query = '';

  double get total {
    double t = 0;
    for (final e in cart.entries) {
      final i = store.itemById(e.key);
      if (i != null) t += i.price * e.value;
    }
    return r2(t);
  }

  Future<void> setQty(Item it) async {
    final r = await form(context, it.name, ['Quantity'], [qty(cart[it.id] ?? 0)], nums: {0});
    if (r == null || !mounted) return;
    final n = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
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
      return IconButton.filled(
        onPressed: () => setState(() => cart[it.id] = 1),
        icon: const Icon(Icons.add),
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

  Future<void> checkout() async {
    final t = total;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: paper,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Total', style: TextStyle(color: muted)),
            Text(money(t), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
            const SizedBox(height: 20),
            FilledButton(style: bigBtn, onPressed: () => Navigator.pop(c, 'cash'), child: const Text('Paid')),
            const SizedBox(height: 10),
            OutlinedButton(style: bigOutline, onPressed: () => Navigator.pop(c, 'credit'), child: const Text('Add to customer credit')),
          ]),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    String? cid;
    if (choice == 'credit') {
      cid = await pickCustomer(context);
      if (cid == null || !mounted) return;
    }
    final warns = store.recordSale(cart, cid);
    setState(() => cart.clear());
    snack(context, 'Sale saved  ${money(t)}${warns.isEmpty ? '' : '. Stock was low for ${warns.join(', ')}. Please update stock.'}');
  }

  Future<void> scanSell() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanPage(
          title: 'Scan items to sell',
          onCode: (code) {
            final it = store.itemByCode(code);
            if (it == null) return ScanResult('Unknown barcode $code. Attach it from Items, menu, Scan barcode.', false);
            setState(() => cart[it.id] = r3((cart[it.id] ?? 0) + 1));
            return ScanResult('${it.name} added (${qty(cart[it.id]!)}).  Total ${money(total)}', true);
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
          final list = store.items.where((i) => i.name.toLowerCase().contains(query.toLowerCase())).toList()
            ..sort((a, b) {
              final c = (fq[b.id] ?? 0).compareTo(fq[a.id] ?? 0);
              return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TodaySalesPage())),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Today', style: TextStyle(color: muted)),
                      Text(money(sum), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700)),
                      Text('${today.length} sales${profit > 0 ? '  Profit ${money(profit)}' : ''}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: muted),
                ]),
              ),
            ),
            const LowBanner(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                Expanded(child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Search items', prefix: const Icon(Icons.search)))),
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: scanSell,
                  tooltip: 'Scan barcode',
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52), side: const BorderSide(color: line)),
                  icon: const Icon(Icons.qr_code_scanner),
                ),
                const SizedBox(width: 4),
                IconButton.outlined(
                  onPressed: voiceSell,
                  tooltip: 'Voice entry',
                  style: IconButton.styleFrom(minimumSize: const Size(52, 52), side: const BorderSide(color: line)),
                  icon: const Icon(Icons.mic_none),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No items yet', 'Go to the Items tab and add items from the ready list, then sell from here.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                      itemBuilder: (_, k) {
                        final it = list[k];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: Row(children: [
                            AnimEmoji(it.name),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                Text(it.track ? '${money(it.price)}  ${it.stockText}' : money(it.price),
                                    style: TextStyle(color: it.isLow ? warn : muted)),
                              ]),
                            ),
                            stepper(it),
                          ]),
                        );
                      },
                    ),
            ),
            if (cart.isNotEmpty)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(color: paper, border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  IconButton(onPressed: () => setState(() => cart.clear()), icon: const Icon(Icons.close), tooltip: 'Clear'),
                  const SizedBox(width: 6),
                  Expanded(child: FilledButton(style: bigBtn, onPressed: checkout, child: Text('Checkout  ${money(total)}'))),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class TodaySalesPage extends StatelessWidget {
  const TodaySalesPage({super.key});

  Future<void> undo(BuildContext context, Sale s) async {
    final ok = await confirm(
      context,
      'Undo this sale?',
      '${s.summary}\n${money(s.amt)}\n\nStock will be added back${s.eid != null ? ' and the customer credit will be removed' : ''}.',
      ok: 'Undo sale',
    );
    if (!ok) return;
    final miss = store.undoSale(s);
    if (!context.mounted) return;
    snack(context, miss > 0 ? 'Sale removed. Some items no longer exist, so their stock was not restored.' : 'Sale removed. Stock restored.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Today's sales", style: TextStyle(fontWeight: FontWeight.w700))),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.todaySales.reversed.toList();
          if (list.isEmpty) return const Empty('No sales yet today', 'Sales you make will show up here.');
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
            itemBuilder: (_, k) {
              final s = list[k];
              final cn = store.custName(s.cid);
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${timeText(s.t)}  ${s.cid != null ? 'Credit${cn.isEmpty ? '' : ' - $cn'}' : 'Paid'}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  Text(money(s.amt), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  if (s.canUndo)
                    TextButton(onPressed: () => undo(context, s), child: const Text('Undo', style: TextStyle(color: warn)))
                  else
                    const SizedBox(width: 12),
                ]),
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

class KhataPage extends StatelessWidget {
  const KhataPage({super.key});

  Future<void> add(BuildContext context) async {
    final r = await form(context, 'New customer', ['Name', 'Phone (optional)'], ['', ''], nums: {1});
    if (r == null || r[0].isEmpty) return;
    store.addCust(r[0], r[1]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = [...store.custs]..sort((a, b) => store.balance(b.id).compareTo(store.balance(a.id)));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header('Credit', trailing: FilledButton.icon(onPressed: () => add(context), icon: const Icon(Icons.add, size: 18), label: const Text('Customer'))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('To collect', style: TextStyle(color: muted)),
                  const SizedBox(height: 4),
                  Text(money(store.totalDue), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: bigOutline,
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemindPage())),
                    child: const Text('Reminders'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => matchUpi(context), child: const Text('Match UPI'))),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No customers yet', 'Add a customer to start tracking credit.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                      itemBuilder: (_, k) {
                        final c = list[k];
                        final b = store.balance(c.id);
                        return InkWell(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustPage(c.id))),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            child: Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                  if (c.phone.isNotEmpty) Text(c.phone, style: const TextStyle(color: muted)),
                                ]),
                              ),
                              Text(money(b), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: b > 0 ? warn : ink)),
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
    final r = await form(context, credit ? 'Gave credit' : 'Payment received', ['Amount', 'Note (optional)'], ['', ''], nums: {0});
    if (r == null) return;
    final a = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (a <= 0) return;
    store.addEntry(id, credit, a, r[1]);
  }

  Future<void> removeEntry(BuildContext context, Entry e) async {
    final ok = await confirm(context, 'Remove this entry?', '${e.credit ? 'Credit given' : 'Payment received'} ${money(e.amt)}');
    if (ok) store.deleteEntry(e);
  }

  Future<void> menu(BuildContext context, Cust cu, String v) async {
    if (v == 'edit') {
      final r = await form(context, 'Edit customer', ['Name', 'Phone (optional)'], [cu.name, cu.phone], nums: {1});
      if (r == null || r[0].isEmpty) return;
      cu.name = r[0];
      cu.phone = r[1];
      store.save();
    } else if (v == 'remind') {
      final b = store.balance(cu.id);
      await Clipboard.setData(ClipboardData(text: 'Hello ${cu.name}, your pending balance at our shop is ${money(b)}. Please pay when you can. Thank you.'));
      if (!context.mounted) return;
      snack(context, 'Reminder copied. Paste it in WhatsApp or SMS.');
    } else if (v == 'del') {
      final b = store.balance(cu.id);
      final n = store.ledger.where((e) => e.cid == cu.id).length;
      final ok = await confirm(
        context,
        'Delete ${cu.name}?',
        '${b > 0.004 ? 'They still owe ${money(b)}. ' : ''}All $n credit entries will be removed.',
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
                  if (bal > 0) const PopupMenuItem(value: 'remind', child: Text('Copy reminder message')),
                  const PopupMenuItem(value: 'del', child: Text('Delete customer')),
                ],
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Balance due', style: TextStyle(color: muted)),
                const SizedBox(height: 4),
                Text(money(bal), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700)),
                if (cu.phone.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(cu.phone, style: const TextStyle(color: muted))),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => entry(context, true), child: const Text('Gave credit'))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(style: bigBtn, onPressed: () => entry(context, false), child: const Text('Received'))),
            ]),
            if (bal > 0.004 && cu.phone.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(style: bigOutline, onPressed: () => sendReminder(context, cu), child: const Text('WhatsApp reminder'))),
                const SizedBox(width: 10),
                OutlinedButton(style: bigOutline, onPressed: () => sendReminder(context, cu, sms: true), child: const Text('SMS')),
              ]),
            ],
            const SizedBox(height: 24),
            const Text('History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (hist.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('No entries yet.', style: TextStyle(color: muted))),
            for (final e in hist)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.credit ? 'Credit given' : 'Payment received', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(e.note.isEmpty ? dateText(e.t) : '${dateText(e.t)}  ${e.note}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  Text('${e.credit ? '+' : '-'}${money(e.amt)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: e.credit ? warn : ink)),
                  if (e.sid == null)
                    IconButton(onPressed: () => removeEntry(context, e), icon: const Icon(Icons.close, size: 18, color: muted), tooltip: 'Remove entry')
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
      it == null ? 'New item' : 'Edit item',
      ['Name', 'Selling price', 'Cost price (optional)', 'Stock (leave empty to not track)', 'Low stock alert at'],
      [
        it?.name ?? '',
        it == null ? '' : qty(it.price),
        (it == null || it.cost <= 0) ? '' : qty(it.cost),
        (it == null || !it.track) ? '' : qty(it.stock),
        it == null ? '3' : qty(it.low),
      ],
      nums: {1, 2, 3, 4},
    );
    if (r == null || r[0].isEmpty) return;
    double parseN(String s) => double.tryParse(s.replaceAll(',', '.')) ?? 0;
    final price = parseN(r[1]);
    if (price <= 0) {
      if (mounted) snack(context, 'Enter a selling price.');
      return;
    }
    final cost = parseN(r[2]);
    final tracked = r[3].isNotEmpty;
    final stock = tracked ? parseN(r[3]) : 0.0;
    final low = r[4].isEmpty ? 3.0 : parseN(r[4]);
    if (it == null) {
      final created = Item(newId(), r[0], price, cost, stock, track: tracked, low: low);
      created.priceHistory.add({'at': DateTime.now().millisecondsSinceEpoch, 'price': price, 'cost': cost});
      store.items.add(created);
    } else {
      if (it.price != price || it.cost != cost) {
        it.priceHistory.add({'at': DateTime.now().millisecondsSinceEpoch, 'price': price, 'cost': cost});
        if (it.priceHistory.length > 50) it.priceHistory.removeAt(0);
      }
      it.name = r[0];
      it.price = price;
      it.cost = cost;
      it.track = tracked;
      it.stock = stock;
      it.low = low;
    }
    store.save();
  }

  Future<void> showPriceHistory(Item it) async {
    final history = [...it.priceHistory]..sort((a, b) =>
        ((b['at'] as num?) ?? 0).compareTo((a['at'] as num?) ?? 0));
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Price history · ${it.name}'),
        content: SizedBox(
          width: double.maxFinite,
          child: history.isEmpty
              ? const Text('No price changes recorded yet.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: history.length,
                  separatorBuilder: (_, __) => const Divider(height: 12),
                  itemBuilder: (_, index) {
                    final entry = history[index];
                    final at = ((entry['at'] as num?) ?? 0).toInt();
                    final price = ((entry['price'] as num?) ?? 0).toDouble();
                    final cost = ((entry['cost'] as num?) ?? 0).toDouble();
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(dateText(at), style: const TextStyle(color: muted, fontSize: 12)),
                      const SizedBox(height: 3),
                      Text('Sell ${money(price)}  ·  Cost ${money(cost)}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]);
                  },
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }

  Future<void> attachCode(Item it) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanPage(
          title: 'Scan barcode for ${it.name}',
          onCode: (code) {
            final other = store.itemByCode(code);
            if (other != null && other.id != it.id) return ScanResult('Already used by ${other.name}', false);
            it.code = code;
            store.save();
            return const ScanResult('Saved', true, close: true);
          },
        ),
      ),
    );
    if (mounted && it.code.isNotEmpty) snack(context, 'Barcode saved for ${it.name}');
  }

  Future<void> restock(Item it) async {
    final r = await form(context, 'Add stock  ${it.name}',
        ['Quantity to add', 'Batch number (optional)', 'Expiry date (YYYY-MM-DD, optional)'], ['', '', ''], nums: {0});
    if (r == null) return;
    final n = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (n <= 0) return;
    final batchNo = r[1].trim();
    final expiryText = r[2].trim();
    DateTime? expiry;
    if (expiryText.isNotEmpty) {
      expiry = DateTime.tryParse(expiryText);
      if (expiry == null) { if (mounted) snack(context, 'Use expiry format YYYY-MM-DD.'); return; }
    }
    if (batchNo.isNotEmpty || expiry != null) {
      if (expiry == null || batchNo.isEmpty) { if (mounted) snack(context, 'Enter both batch number and expiry date.'); return; }
      it.batches.add({'id': newId(), 'number': batchNo, 'expiry': expiry.toIso8601String().substring(0, 10), 'qty': n, 'createdAt': DateTime.now().millisecondsSinceEpoch});
    }
    if (!it.track) { it.track = true; it.stock = 0; }
    it.stock = r3(it.stock + n);
    store.save();
    if (mounted) snack(context, batchNo.isEmpty ? 'Stock updated.' : 'Batch $batchNo added.');
  }

  Future<void> showBatches(Item it) async {
    final batches = [...it.batches]..sort((a, b) =>
        (DateTime.tryParse((a['expiry'] ?? '').toString()) ?? DateTime(9999)).compareTo(
        DateTime.tryParse((b['expiry'] ?? '').toString()) ?? DateTime(9999)));
    await showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: Text('Batches · ${it.name}'),
      content: SizedBox(width: double.maxFinite, child: batches.isEmpty
        ? const Text('No batch details recorded. Existing stock remains available as unbatched stock.')
        : ListView.separated(shrinkWrap: true, itemCount: batches.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (_, i) { final b = batches[i]; final expiry = DateTime.tryParse((b['expiry'] ?? '').toString());
            final expired = expiry != null && expiry.isBefore(DateTime.now());
            return ListTile(contentPadding: EdgeInsets.zero, title: Text('Batch ${b['number'] ?? '-'}'),
              subtitle: Text('Expiry: ${b['expiry'] ?? 'Unknown'}${expired ? ' · EXPIRED' : ''}'),
              trailing: Text(qty(((b['qty'] as num?) ?? 0).toDouble())));
          })),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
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
            header('Items', trailing: FilledButton.icon(onPressed: () => edit(null), icon: const Icon(Icons.add, size: 18), label: const Text('Item'))),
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
                child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Search items', prefix: const Icon(Icons.search))),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No items yet', 'Tap "Add from ready list" or add your first product with the Item button.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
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
                                Text('${money(it.price)}  ${it.stockText}', style: TextStyle(color: it.isLow ? warn : muted)),
                                if (it.hasExpiredBatch) Text('Expired batch: ${qty(it.expiredBatchStock)} · excluded from sales', style: const TextStyle(color: danger, fontSize: 11, fontWeight: FontWeight.w600)),
                                if (!it.hasExpiredBatch && it.hasNearExpiryBatch) const Text('Expiry approaching within 30 days', style: TextStyle(color: warn, fontSize: 11)),
                                if (it.code.isNotEmpty) Text('Barcode ${it.code}', style: const TextStyle(color: muted, fontSize: 12)),
                              ]),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') edit(it);
                                if (v == 'stock') restock(it);
                                if (v == 'del') remove(it);
                                if (v == 'scan') attachCode(it);
                                if (v == 'history') showPriceHistory(it);
                                if (v == 'batches') showBatches(it);
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'stock', child: Text('Add stock')),
                                PopupMenuItem(value: 'scan', child: Text(it.code.isEmpty ? 'Scan barcode' : 'Change barcode')),
                                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                                const PopupMenuItem(value: 'history', child: Text('Price history')),
                                const PopupMenuItem(value: 'batches', child: Text('View batches / expiry')),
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
  final priceCtrls = <String, TextEditingController>{};
  final costCtrls = <String, TextEditingController>{};
  final stockCtrls = <String, TextEditingController>{};
  String query = '';

  @override
  void dispose() {
    for (final c in [...priceCtrls.values, ...costCtrls.values, ...stockCtrls.values]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrl(Map<String, TextEditingController> map, String name) =>
      map.putIfAbsent(name, () => TextEditingController());

  double _number(String value) => double.tryParse(value.trim().replaceAll(',', '.')) ?? 0;

  void done() {
    final have = <String>{for (final i in store.items) i.name.trim().toLowerCase()};
    var added = 0;
    for (final group in catalog) {
      for (final name in group.items) {
        final key = name.trim().toLowerCase();
        if (have.contains(key)) continue;
        final price = _number(priceCtrls[name]?.text ?? '');
        if (price <= 0) continue;
        final cost = _number(costCtrls[name]?.text ?? '');
        final stockText = stockCtrls[name]?.text.trim() ?? '';
        final stock = _number(stockText);
        if (cost < 0 || stock < 0) {
          snack(context, 'Cost and stock cannot be negative.');
          return;
        }
        store.items.add(Item(newId(), name, price, cost, stock, track: stockText.isNotEmpty));
        have.add(key);
        added++;
      }
    }
    if (added == 0) {
      snack(context, 'Enter a selling price for at least one new product.');
      return;
    }
    store.save();
    Navigator.pop(context, added);
  }

  Widget _field(TextEditingController controller, String label) => Expanded(
        child: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.center,
          decoration: deco(label).copyWith(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            suffixIcon: IconButton(
              tooltip: 'Choose with number wheel', padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 36),
              icon: const Icon(Icons.unfold_more, size: 19),
              onPressed: () => showNumberWheel(context, controller, label),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final have = <String>{for (final i in store.items) i.name.trim().toLowerCase()};
    final q = query.trim().toLowerCase();
    final rows = <Widget>[];
    for (final group in catalog) {
      final names = group.items.where((name) =>
          !have.contains(name.trim().toLowerCase()) &&
          (q.isEmpty || name.toLowerCase().contains(q))).toList();
      if (names.isEmpty) continue;
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
        child: Text(group.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ));
      for (final name in names) {
        rows.add(Container(
          key: ValueKey(name),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AnimEmoji(name, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 9),
            Row(children: [
              _field(_ctrl(priceCtrls, name), 'Sell ₹'),
              const SizedBox(width: 7),
              _field(_ctrl(costCtrls, name), 'Cost ₹'),
              const SizedBox(width: 7),
              _field(_ctrl(stockCtrls, name), 'Stock'),
            ]),
          ]),
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bulk product entry', style: TextStyle(fontWeight: FontWeight.w700))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            'Selling price is required. Cost and opening stock are optional. Leave products you do not sell empty.',
            style: const TextStyle(color: muted),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: deco('Search products', prefix: const Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Empty('Nothing to show', 'All matching products are already added.')
              : ListView.builder(itemCount: rows.length, itemBuilder: (_, index) => rows[index]),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
            child: FilledButton(style: bigBtn, onPressed: done, child: const Text('Add products')),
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

  Future<void> backup(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: store.backupJson()));
    store.markBackup();
    if (!context.mounted) return;
    snack(context, 'Backup copied. Paste it in a WhatsApp chat with yourself or in Notes.');
  }

  Future<void> restore(BuildContext context) async {
    final d = await Clipboard.getData('text/plain');
    final txt = d?.text ?? '';
    final s = Snap.tryParse(txt);
    if (!context.mounted) return;
    if (s == null) {
      snack(context, 'Copy your backup text first, then tap this again.');
      return;
    }
    final ok = await confirm(
      context,
      'Restore this backup?',
      'It has ${s.items.length} items, ${s.custs.length} customers and ${s.sales.length} sales.\n\nYour current data will be replaced. You can undo this right after.',
      ok: 'Restore',
    );
    if (!ok) return;
    store.restoreSnap(s);
    if (!context.mounted) return;
    snack(context, 'Backup restored.');
  }

  Future<void> undoRestore(BuildContext context) async {
    final ok = await confirm(context, 'Go back to the data from before the restore?', 'The data you have now will be replaced.', ok: 'Go back');
    if (!ok) return;
    final err = store.restorePrev();
    if (!context.mounted) return;
    snack(context, err ?? 'Previous data is back.');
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
          final cashSales = today.where((x) => x.cid == null).fold(0.0, (s, x) => s + x.amt);
          final creditSales = today.where((x) => x.cid != null).fold(0.0, (s, x) => s + x.amt);
          final paid = store.ledger.where((e) => !e.credit && isToday(e.t)).fold(0.0, (s, e) => s + e.amt);
          final manualCredit = store.ledger.where((e) => e.credit && e.sid == null && isToday(e.t)).fold(0.0, (s, e) => s + e.amt);
          final month = store.sales.where((x) {
            final d = DateTime.fromMillisecondsSinceEpoch(x.t);
            return d.year == now.year && d.month == now.month;
          }).toList();
          final mSum = month.fold(0.0, (s, x) => s + x.amt);
          final mProfit = month.fold(0.0, (s, x) => s + x.profit);
          final days = <MapEntry<DateTime, double>>[];
          for (var i = 0; i < 7; i++) {
            final d = DateTime(now.year, now.month, now.day - i);
            final t = store.sales.where((x) => sameDay(x.t, d)).fold(0.0, (s, x) => s + x.amt);
            days.add(MapEntry(d, t));
          }
          final low = store.items.where((i) => i.isLow).toList()..sort((a, b) => a.stock.compareTo(b.stock));
          final hasData = store.items.isNotEmpty || store.custs.isNotEmpty || store.sales.isNotEmpty;
          final stale = hasData && (store.lastBackup == 0 || now.millisecondsSinceEpoch - store.lastBackup > 7 * 86400000);
          return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Padding(padding: const EdgeInsets.only(top: 20), child: const Text('Report', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700))),
            if (stale)
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(14), border: Border.all(color: warn)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Back up your data', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(store.lastBackup == 0 ? 'You have never made a backup.' : 'Your last backup is more than a week old.', style: const TextStyle(color: muted)),
                  const SizedBox(height: 10),
                  FilledButton(onPressed: () => backup(context), child: const Text('Copy backup now')),
                ]),
              ),
            title('Today'),
            Row(children: [stat('Total sales', money(sum)), const SizedBox(width: 10), stat('Profit', money(profit))]),
            const SizedBox(height: 10),
            Row(children: [stat('Cash received', money(cashSales + paid)), const SizedBox(width: 10), stat('Credit given', money(creditSales + manualCredit))]),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Profit counts only items that have a cost price.', style: TextStyle(color: muted, fontSize: 12)),
            ),
            title('This month'),
            Row(children: [stat('Total sales', money(mSum)), const SizedBox(width: 10), stat('Profit', money(mProfit))]),
            const SizedBox(height: 10),
            Row(children: [stat('To collect (credit)', money(store.totalDue), color: store.totalDue > 0 ? warn : ink)]),
            title('Last 7 days'),
            for (final e in days)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(child: Text(sameDay(now.millisecondsSinceEpoch, e.key) ? 'Today' : dateText(e.key.millisecondsSinceEpoch))),
                  Text(money(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
            title('Low stock'),
            if (low.isEmpty) const Text('All tracked items have enough stock.', style: TextStyle(color: muted)),
            for (final i in low)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(child: Text(i.name)),
                  Text(i.stock <= 0 ? 'Out of stock' : '${qty(i.stock)} left', style: const TextStyle(color: warn, fontWeight: FontWeight.w700)),
                ]),
              ),
            if (low.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  style: bigOutline,
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReorderPage())),
                  child: const Text('Make reorder list'),
                ),
              ),
            title('Backup'),
            Text(
              store.lastBackup == 0 ? 'Not backed up yet.' : 'Last backup: ${dateText(store.lastBackup)}, ${timeText(store.lastBackup)}',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 10),
            FilledButton(style: bigBtn, onPressed: () => backup(context), child: const Text('Copy backup')),
            const SizedBox(height: 10),
            OutlinedButton(style: bigOutline, onPressed: () => restore(context), child: const Text('Restore from clipboard')),
            if (store.hasPrev) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: () => undoRestore(context), child: const Text('Undo last restore', style: TextStyle(color: warn))),
            ],
          ]);
        },
      ),
    );
  }
}
