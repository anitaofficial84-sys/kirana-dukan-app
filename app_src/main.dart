import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ink = Color(0xFF111111);
const paper = Color(0xFFFFFFFF);
const mist = Color(0xFFF4F4F2);
const line = Color(0xFFE6E6E2);
const muted = Color(0xFF7A7A72);
const warn = Color(0xFFB3261E);
const lowStock = 3;

String qty(double d) => d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);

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

bool isToday(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  final n = DateTime.now();
  return d.year == n.year && d.month == n.month && d.day == n.day;
}

String newId() => DateTime.now().microsecondsSinceEpoch.toString();

class Item {
  String id, name;
  double price, cost, stock;
  Item(this.id, this.name, this.price, this.cost, this.stock);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'price': price, 'cost': cost, 'stock': stock};
  factory Item.fromJson(Map<String, dynamic> j) => Item(j['id'], j['name'], (j['price'] as num).toDouble(), (j['cost'] as num).toDouble(), (j['stock'] as num).toDouble());
}

class Cust {
  String id, name, phone;
  Cust(this.id, this.name, this.phone);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone};
  factory Cust.fromJson(Map<String, dynamic> j) => Cust(j['id'], j['name'], j['phone'] ?? '');
}

class Entry {
  String id, cid, note;
  bool credit;
  double amt;
  int t;
  Entry(this.id, this.cid, this.credit, this.amt, this.t, this.note);
  Map<String, dynamic> toJson() => {'id': id, 'cid': cid, 'credit': credit, 'amt': amt, 't': t, 'note': note};
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(j['id'], j['cid'], j['credit'], (j['amt'] as num).toDouble(), j['t'], j['note'] ?? '');
}

class Sale {
  String id, summary;
  int t;
  double amt, profit;
  Sale(this.id, this.t, this.amt, this.profit, this.summary);
  Map<String, dynamic> toJson() => {'id': id, 't': t, 'amt': amt, 'profit': profit, 'summary': summary};
  factory Sale.fromJson(Map<String, dynamic> j) => Sale(j['id'], j['t'], (j['amt'] as num).toDouble(), (j['profit'] as num).toDouble(), j['summary'] ?? '');
}

class Store extends ChangeNotifier {
  List<Item> items = [];
  List<Cust> custs = [];
  List<Entry> ledger = [];
  List<Sale> sales = [];
  SharedPreferences? prefs;

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final raw = prefs!.getString('dukan_v2');
    if (raw != null) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        List<T> read<T>(String k, T Function(Map<String, dynamic>) f) =>
            ((m[k] ?? []) as List).map((e) => f(e as Map<String, dynamic>)).toList();
        items = read('items', Item.fromJson);
        custs = read('custs', Cust.fromJson);
        ledger = read('ledger', Entry.fromJson);
        sales = read('sales', Sale.fromJson);
      } catch (_) {}
    }
    notifyListeners();
  }

  void save() {
    prefs?.setString(
      'dukan_v2',
      jsonEncode({
        'items': items.map((e) => e.toJson()).toList(),
        'custs': custs.map((e) => e.toJson()).toList(),
        'ledger': ledger.map((e) => e.toJson()).toList(),
        'sales': sales.map((e) => e.toJson()).toList(),
      }),
    );
    notifyListeners();
  }

  double balance(String cid) => ledger.where((e) => e.cid == cid).fold(0.0, (s, e) => s + (e.credit ? e.amt : -e.amt));
  double get totalDue => custs.fold(0.0, (s, c) => s + balance(c.id));
  List<Sale> get todaySales => sales.where((s) => isToday(s.t)).toList();

  Cust addCust(String name, String phone) {
    final c = Cust(newId(), name, phone);
    custs.add(c);
    save();
    return c;
  }

  void addEntry(String cid, bool credit, double amt, String note) {
    ledger.add(Entry(newId(), cid, credit, amt, DateTime.now().millisecondsSinceEpoch, note));
    save();
  }

  void recordSale(Map<String, double> cart, String? cid) {
    double amt = 0, profit = 0;
    final parts = <String>[];
    for (final e in cart.entries) {
      for (final i in items) {
        if (i.id == e.key) {
          amt += i.price * e.value;
          if (i.cost > 0) profit += (i.price - i.cost) * e.value;
          i.stock = i.stock - e.value;
          if (i.stock < 0) i.stock = 0;
          parts.add('${i.name} x${qty(e.value)}');
        }
      }
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    sales.add(Sale(newId(), now, amt, profit, parts.join(', ')));
    if (cid != null) ledger.add(Entry(newId(), cid, true, amt, now, parts.join(', ')));
    save();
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
                decoration: deco(labels[i]),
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

Future<bool> confirm(BuildContext ctx, String title, String body) async {
  final r = await showDialog<bool>(
    context: ctx,
    builder: (c) => AlertDialog(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel', style: TextStyle(color: muted))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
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
      body: IndexedStack(index: tab, children: const [SellPage(), KhataPage(), ItemsPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Sell'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Credit'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Items'),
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
      for (final i in store.items) {
        if (i.id == e.key) t += i.price * e.value;
      }
    }
    return t;
  }

  Future<void> setQty(Item it) async {
    final r = await form(context, it.name, ['Quantity'], [qty(cart[it.id] ?? 0)], nums: {0});
    if (r == null || !mounted) return;
    var n = double.tryParse(r[0]) ?? 0;
    if (n > it.stock) n = it.stock;
    setState(() {
      if (n <= 0) {
        cart.remove(it.id);
      } else {
        cart[it.id] = n;
      }
    });
  }

  Widget stepper(Item it) {
    final n = cart[it.id] ?? 0;
    if (n == 0) {
      return IconButton.filled(
        onPressed: it.stock > 0 ? () => setState(() => cart[it.id] = 1) : null,
        icon: const Icon(Icons.add),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.outlined(
        onPressed: () => setState(() {
          if (n <= 1) {
            cart.remove(it.id);
          } else {
            cart[it.id] = n - 1;
          }
        }),
        icon: const Icon(Icons.remove),
      ),
      GestureDetector(
        onTap: () => setQty(it),
        child: SizedBox(width: 44, child: Text(qty(n), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
      ),
      IconButton.filled(
        onPressed: n + 1 <= it.stock ? () => setState(() => cart[it.id] = n + 1) : null,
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
    store.recordSale(cart, cid);
    setState(() => cart.clear());
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sale saved  ${money(t)}'), behavior: SnackBarBehavior.floating, backgroundColor: ink));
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
          final list = store.items.where((i) => i.name.toLowerCase().contains(query.toLowerCase())).toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Today', style: TextStyle(color: muted)),
                Text(money(sum), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700)),
                Text('${today.length} sales${profit > 0 ? '  Profit ${money(profit)}' : ''}', style: const TextStyle(color: muted)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Search items', prefix: const Icon(Icons.search))),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No items yet', 'Add your items in the Items tab, then sell from here.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                      itemBuilder: (_, k) {
                        final it = list[k];
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                Text(it.stock <= 0 ? '${money(it.price)}  Out of stock' : '${money(it.price)}  ${qty(it.stock)} left',
                                    style: TextStyle(color: it.stock <= lowStock ? warn : muted)),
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
                child: FilledButton(style: bigBtn, onPressed: checkout, child: Text('Checkout  ${money(total)}')),
              ),
          ]);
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Select customer', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final c in store.custs)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.name),
                    trailing: Text(money(store.balance(c.id)), style: const TextStyle(color: muted)),
                    onTap: () => Navigator.pop(context, c.id),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: deco('New customer name'))),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () {
                  final n = name.text.trim();
                  if (n.isEmpty) return;
                  final c = store.addCust(n, '');
                  Navigator.pop(context, c.id);
                },
                child: const Text('Add'),
              ),
            ]),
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
    final a = double.tryParse(r[0]) ?? 0;
    if (a <= 0) return;
    store.addEntry(id, credit, a, r[1]);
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
          appBar: AppBar(title: Text(cu.name, style: const TextStyle(fontWeight: FontWeight.w700))),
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
            const SizedBox(height: 24),
            const Text('History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (hist.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('No entries yet.', style: TextStyle(color: muted))),
            for (final e in hist)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.credit ? 'Credit given' : 'Payment received', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(e.note.isEmpty ? dateText(e.t) : '${dateText(e.t)}  ${e.note}', style: const TextStyle(color: muted)),
                    ]),
                  ),
                  Text('${e.credit ? '+' : '-'}${money(e.amt)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: e.credit ? warn : ink)),
                ]),
              ),
          ]),
        );
      },
    );
  }
}

class ItemsPage extends StatelessWidget {
  const ItemsPage({super.key});

  Future<void> edit(BuildContext context, Item? it) async {
    final r = await form(
      context,
      it == null ? 'New item' : 'Edit item',
      ['Name', 'Selling price', 'Cost price (optional)', 'Stock'],
      [it?.name ?? '', it == null ? '' : qty(it.price), (it == null || it.cost <= 0) ? '' : qty(it.cost), it == null ? '' : qty(it.stock)],
      nums: {1, 2, 3},
    );
    if (r == null || r[0].isEmpty) return;
    final price = double.tryParse(r[1]) ?? 0;
    if (price <= 0) return;
    final cost = double.tryParse(r[2]) ?? 0;
    final stock = double.tryParse(r[3]) ?? 0;
    if (it == null) {
      store.items.add(Item(newId(), r[0], price, cost, stock));
    } else {
      it.name = r[0];
      it.price = price;
      it.cost = cost;
      it.stock = stock;
    }
    store.save();
  }

  Future<void> restock(BuildContext context, Item it) async {
    final r = await form(context, 'Add stock  ${it.name}', ['Quantity to add'], [''], nums: {0});
    if (r == null) return;
    final n = double.tryParse(r[0]) ?? 0;
    if (n <= 0) return;
    it.stock += n;
    store.save();
  }

  Future<void> remove(BuildContext context, Item it) async {
    if (await confirm(context, 'Delete item?', it.name)) {
      store.items.remove(it);
      store.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = [...store.items]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header('Items', trailing: FilledButton.icon(onPressed: () => edit(context, null), icon: const Icon(Icons.add, size: 18), label: const Text('Item'))),
            Expanded(
              child: list.isEmpty
                  ? const Empty('No items yet', 'Tap Item to add your first product.')
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                      itemBuilder: (_, k) {
                        final it = list[k];
                        return Padding(
                          padding: const EdgeInsets.only(left: 20, right: 4, top: 8, bottom: 8),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                Text(it.stock <= 0 ? '${money(it.price)}  Out of stock' : '${money(it.price)}  ${qty(it.stock)} in stock',
                                    style: TextStyle(color: it.stock <= lowStock ? warn : muted)),
                              ]),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') edit(context, it);
                                if (v == 'stock') restock(context, it);
                                if (v == 'del') remove(context, it);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'stock', child: Text('Add stock')),
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'del', child: Text('Delete')),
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
