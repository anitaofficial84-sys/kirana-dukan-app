import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'main.dart';
import 'payment_parse.dart';
import 'voice_parse.dart';

// ---------------------------------------------------------------- reminders

/// Phone number as digits with country code (India by default), or null.
String? waNumber(String raw) {
  var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (d.length == 10) return '91$d';
  if (d.length >= 11 && d.length <= 15) return d;
  return null;
}

String remindText(Cust c) {
  final b = store.balance(c.id);
  final shop = store.shopName.isEmpty ? 'hamari dukaan' : store.shopName;
  final upi = store.shopUpi.isEmpty ? '' : '\nUPI: ${store.shopUpi}';
  return 'Namaste ${c.name} ji, aapka ${money(b)} ka udhaar $shop par baaki hai. Jab bhi ho sake, de dijiye. Dhanyavaad!$upi';
}

Future<void> sendReminder(BuildContext context, Cust c, {bool sms = false}) async {
  final n = waNumber(c.phone);
  if (n == null) {
    snack(context, '${c.name} ka sahi phone number pehle jodein.');
    return;
  }
  final msg = remindText(c);
  final uri = sms
      ? Uri.parse('sms:+$n?body=${Uri.encodeComponent(msg)}')
      : Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(msg)}');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (ok) {
    c.remindedAt = DateTime.now().millisecondsSinceEpoch;
    store.save();
  } else {
    await Clipboard.setData(ClipboardData(text: msg));
    if (context.mounted) snack(context, '${sms ? 'SMS' : 'WhatsApp'} nahi khula. Reminder copy ho gaya, chat mein paste karein.');
  }
}

String billText(Sale s) {
  final cn = store.custName(s.cid);
  final status = s.isCredit ? 'Udhaar${cn.isEmpty ? '' : ' - $cn'}' : s.payLabel;
  final title = store.shopName.isEmpty ? 'Dukan Bill' : store.shopName;
  final b = StringBuffer('*$title*\n');
  if (store.shopAddress.isNotEmpty) b.writeln(store.shopAddress);
  if (store.shopPhone.isNotEmpty) b.writeln('Ph: ${store.shopPhone}');
  b.writeln('${dateText(s.t)}, ${timeText(s.t)}');
  if (s.lines.isNotEmpty) {
    for (final l in s.lines) {
      b.writeln('${l.name} x${qty(l.q)} = ${money(l.amt)}');
    }
  } else if (s.summary.isNotEmpty) {
    b.writeln(s.summary);
  }
  if (s.discount > 0) b.writeln('Chhoot: -${money(s.discount)}');
  b.writeln('Total: ${money(s.amt)} ($status)');
  if (store.shopUpi.isNotEmpty && s.isCredit) b.writeln('UPI: ${store.shopUpi}');
  b.write('Dhanyavaad!');
  return b.toString();
}

Future<void> sendBill(BuildContext context, Sale s) async {
  final msg = billText(s);
  Cust? cu;
  if (s.cid != null) {
    for (final c in store.custs) {
      if (c.id == s.cid) {
        cu = c;
        break;
      }
    }
  }
  final n = cu == null ? null : waNumber(cu.phone);
  if (n != null) {
    final uri = Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(msg)}');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (ok) return;
  }
  await Clipboard.setData(ClipboardData(text: msg));
  if (context.mounted) snack(context, 'Bill copy ho gaya. WhatsApp mein paste karein.');
}

String statementText(Cust c) {
  final shop = store.shopName.isEmpty ? 'Dukan' : store.shopName;
  final hist = store.ledger.where((e) => e.cid == c.id).toList()..sort((a, b) => a.t.compareTo(b.t));
  final recent = hist.length > 20 ? hist.sublist(hist.length - 20) : hist;
  final b = StringBuffer('*$shop - Hisaab*\nCustomer: ${c.name}\n');
  if (hist.length > 20) b.writeln('(Pichhli 20 entries)');
  for (final e in recent) {
    final tag = e.credit ? 'Udhaar +' : 'Jama -';
    final note = e.note.isEmpty ? '' : ' (${e.note})';
    b.writeln('${dateText(e.t)}: $tag${money(e.amt)}$note');
  }
  final bal = store.balance(c.id);
  if (bal > 0.004) {
    b.writeln('Kul baaki: ${money(bal)}');
    if (store.shopUpi.isNotEmpty) b.writeln('UPI: ${store.shopUpi}');
  } else if (bal < -0.004) {
    b.writeln('Advance jama: ${money(bal.abs())}');
  } else {
    b.writeln('Hisaab barabar (₹0)');
  }
  b.write('Dhanyavaad!');
  return b.toString();
}

Future<void> sendStatement(BuildContext context, Cust c) async {
  final msg = statementText(c);
  final n = waNumber(c.phone);
  if (n != null) {
    final uri = Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(msg)}');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (ok) return;
  }
  await Clipboard.setData(ClipboardData(text: msg));
  if (context.mounted) snack(context, 'Pura hisaab copy ho gaya. WhatsApp mein paste karein.');
}

class RemindPage extends StatelessWidget {
  const RemindPage({super.key});

  String when(int t) {
    if (t == 0) return 'Not reminded yet';
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)).inDays;
    if (d <= 0) return 'Reminded today';
    return 'Reminded $d day${d == 1 ? '' : 's'} ago';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = store.custs.where((c) => store.balance(c.id) > 0.004).toList()
          ..sort((a, b) => store.balance(b.id).compareTo(store.balance(a.id)));
        return Scaffold(
          backgroundColor: paper,
          appBar: AppBar(backgroundColor: paper, surfaceTintColor: Colors.transparent, title: const Text('Payment reminders')),
          body: list.isEmpty
              ? const Empty('Nobody owes you', 'No pending credit right now.')
              : ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                  itemBuilder: (_, k) {
                    final c = list[k];
                    final has = waNumber(c.phone) != null;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            Text(money(store.balance(c.id)), style: const TextStyle(color: warn, fontWeight: FontWeight.w700)),
                            Text(has ? when(c.remindedAt) : 'No phone number', style: const TextStyle(color: muted, fontSize: 12)),
                          ]),
                        ),
                        if (!has)
                          TextButton(
                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustPage(c.id))),
                            child: const Text('Add phone'),
                          )
                        else ...[
                          IconButton.outlined(
                            onPressed: () => sendReminder(context, c, sms: true),
                            tooltip: 'SMS',
                            style: IconButton.styleFrom(side: const BorderSide(color: line)),
                            icon: const Icon(Icons.sms_outlined),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: () => sendReminder(context, c),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                            child: const Text('WhatsApp'),
                          ),
                        ],
                      ]),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- UPI match

Future<void> matchUpi(BuildContext context) async {
  final data = await Clipboard.getData('text/plain');
  final text = (data?.text ?? '').trim();
  if (!context.mounted) return;
  final p = text.isEmpty ? null : parsePayment(text);
  if (p == null) {
    snack(context, 'First copy the payment SMS or the PhonePe / GPay / Paytm notification text, then tap Match UPI.');
    return;
  }
  if (!p.incoming) {
    snack(context, 'This looks like a payment you made, not one you received.');
    return;
  }
  final ranked = rankCustomers(p, [for (final c in store.custs) PItem(c.id, c.name)]);
  final msg = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: paper,
    builder: (_) => PaySheet(p, ranked),
  );
  if (msg != null && context.mounted) snack(context, msg);
}

class PaySheet extends StatefulWidget {
  final PayParse p;
  final List<MapEntry<String, int>> ranked;
  const PaySheet(this.p, this.ranked, {super.key});
  @override
  State<PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<PaySheet> {
  late final TextEditingController amt = TextEditingController(text: qty(widget.p.amount));
  String? sel;
  late final List<Cust> order;
  late final Set<String> likely;

  @override
  void initState() {
    super.initState();
    final top = widget.ranked.isEmpty ? 0 : widget.ranked.first.value;
    final tops = widget.ranked.where((e) => e.value == top).toList();
    if (top > 0 && tops.length == 1) sel = tops.first.key;
    likely = {for (final e in widget.ranked) e.key};
    final first = <Cust>[];
    for (final e in widget.ranked) {
      first.addAll(store.custs.where((c) => c.id == e.key));
    }
    final rest = store.custs.where((c) => !likely.contains(c.id)).toList()
      ..sort((a, b) => store.balance(b.id).compareTo(store.balance(a.id)));
    order = [...first, ...rest];
  }

  @override
  void dispose() {
    amt.dispose();
    super.dispose();
  }

  void save() {
    final a = double.tryParse(amt.text.replaceAll(',', '.')) ?? 0;
    final id = sel;
    if (a <= 0 || id == null) return;
    final c = store.custs.firstWhere((x) => x.id == id);
    store.addEntry(id, false, a, 'UPI');
    Navigator.pop(context, 'Added ${money(a)} payment to ${c.name}\'s khata');
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.p.names.isEmpty ? '' : widget.p.names.first;
    final selCust = sel == null ? null : store.custs.where((x) => x.id == sel).firstOrNull;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('UPI payment received', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              if (from.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('From: $from', style: const TextStyle(color: muted))),
              const SizedBox(height: 14),
              TextField(controller: amt, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: deco('Amount')),
              const SizedBox(height: 14),
              const Text('Who paid?', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              if (order.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Add customers in the Credit tab first.', style: TextStyle(color: muted)))
              else
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (final c in order)
                      InkWell(
                        onTap: () => setState(() => sel = c.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                                Text(store.balance(c.id) > 0.004 ? 'Owes ${money(store.balance(c.id))}' : 'No balance due',
                                    style: const TextStyle(color: muted, fontSize: 12)),
                              ]),
                            ),
                            if (likely.contains(c.id)) const Padding(padding: EdgeInsets.only(right: 8), child: Text('Likely', style: TextStyle(color: muted))),
                            Icon(sel == c.id ? Icons.check_circle : Icons.circle_outlined, color: ink),
                          ]),
                        ),
                      ),
                  ]),
                ),
              const SizedBox(height: 12),
              FilledButton(
                style: bigBtn,
                onPressed: selCust == null ? null : save,
                child: Text(selCust == null ? 'Choose who paid' : 'Add to ${selCust.name}\'s khata'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
