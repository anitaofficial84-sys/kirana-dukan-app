import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'main.dart';
import 'voice_parse.dart';

extension StoreExtras on Store {
  Item? itemByCode(String code) {
    for (final i in items) {
      if (i.code.isNotEmpty && i.code == code) return i;
    }
    return null;
  }

  List<Item> get lowItems {
    final l = items.where((i) => i.isLow).toList();
    l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return l;
  }
}

// ---------------------------------------------------------------- barcode

class ScanResult {
  final String msg;
  final bool ok;
  final bool close;
  const ScanResult(this.msg, this.ok, {this.close = false});
}

class ScanPage extends StatefulWidget {
  final String title;
  final ScanResult Function(String code) onCode;
  const ScanPage({super.key, required this.title, required this.onCode});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final ctrl = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.qrCode,
    ],
  );
  String last = '';
  int lastAt = 0;
  String msg = 'Point the camera at a barcode';
  bool ok = true;
  bool closing = false;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  void onDetect(BarcodeCapture cap) {
    if (closing) return;
    for (final b in cap.barcodes) {
      final v = b.rawValue;
      if (v == null || v.isEmpty) continue;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (v == last && now - lastAt < 1800) return;
      last = v;
      lastAt = now;
      final r = widget.onCode(v);
      if (r.ok) {
        HapticFeedback.mediumImpact();
        SystemSound.play(SystemSoundType.click);
      } else {
        HapticFeedback.heavyImpact();
      }
      if (r.close) {
        closing = true;
        if (mounted) Navigator.pop(context);
        return;
      }
      setState(() {
        msg = r.msg;
        ok = r.ok;
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ink,
      appBar: AppBar(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.title, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(onPressed: () => ctrl.toggleTorch(), icon: const Icon(Icons.flashlight_on_outlined), tooltip: 'Torch'),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: MobileScanner(
            controller: ctrl,
            onDetect: onDetect,
            errorBuilder: (c, e) => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Camera is not available. Allow camera permission for Dukan in the phone settings.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          color: paper,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(msg, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ok ? ink : warn)),
              const SizedBox(height: 12),
              FilledButton(style: bigBtn, onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- low stock

class LowBanner extends StatelessWidget {
  const LowBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final n = store.lowItems.length;
    if (n == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReorderPage())),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, color: warn, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(n == 1 ? '1 item low on stock' : '$n items low on stock',
                  style: const TextStyle(color: warn, fontWeight: FontWeight.w700)),
            ),
            const Text('Reorder list', style: TextStyle(color: muted)),
            const Icon(Icons.chevron_right, color: muted, size: 20),
          ]),
        ),
      ),
    );
  }
}

class ReorderPage extends StatefulWidget {
  const ReorderPage({super.key});
  @override
  State<ReorderPage> createState() => _ReorderPageState();
}

class _ReorderPageState extends State<ReorderPage> {
  final order = <String, double>{};
  final off = <String>{};

  double suggest(Item i) {
    final n = (i.low * 2 - i.stock).ceilToDouble();
    return n < 1 ? 1.0 : n;
  }

  double amount(Item i) => order[i.id] ?? suggest(i);

  Future<void> editQty(Item i) async {
    final r = await form(context, i.name, ['Quantity to order'], [qty(amount(i))], nums: {0});
    if (r == null) return;
    final n = double.tryParse(r[0].replaceAll(',', '.')) ?? 0;
    if (n <= 0) return;
    setState(() => order[i.id] = r3(n));
  }

  Future<void> copy(List<Item> chosen) async {
    final d = DateTime.now();
    final b = StringBuffer('Order list ${d.day}/${d.month}/${d.year}\n');
    var n = 1;
    for (final i in chosen) {
      b.writeln('${n++}. ${i.name} - ${qty(amount(i))}');
    }
    await Clipboard.setData(ClipboardData(text: b.toString().trim()));
    if (mounted) snack(context, 'List copied. Paste it in WhatsApp to send to your supplier.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final low = store.lowItems;
        final chosen = low.where((i) => !off.contains(i.id)).toList();
        return Scaffold(
          backgroundColor: paper,
          appBar: AppBar(backgroundColor: paper, surfaceTintColor: Colors.transparent, title: const Text('Reorder list')),
          body: low.isEmpty
              ? const Empty('Nothing to reorder', 'All tracked items have enough stock.')
              : ListView.separated(
                  itemCount: low.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: line, indent: 20, endIndent: 20),
                  itemBuilder: (_, k) {
                    final it = low[k];
                    final on = !off.contains(it.id);
                    return Padding(
                      padding: const EdgeInsets.only(left: 8, right: 12, top: 4, bottom: 4),
                      child: Row(children: [
                        Checkbox(
                          value: on,
                          activeColor: ink,
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              off.remove(it.id);
                            } else {
                              off.add(it.id);
                            }
                          }),
                        ),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            Text(it.stock <= 0 ? 'Out of stock' : '${qty(it.stock)} left, alert at ${qty(it.low)}',
                                style: const TextStyle(color: warn)),
                          ]),
                        ),
                        OutlinedButton(
                          onPressed: () => editQty(it),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: ink,
                            side: const BorderSide(color: line),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text('Order ${qty(amount(it))}'),
                        ),
                      ]),
                    );
                  },
                ),
          bottomNavigationBar: low.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: FilledButton(
                      style: bigBtn,
                      onPressed: chosen.isEmpty ? null : () => copy(chosen),
                      child: Text('Copy list (${chosen.length})'),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- voice

class VoiceOrder {
  final Map<String, double> lines;
  final bool saved;
  final String msg;
  const VoiceOrder(this.lines, this.saved, this.msg);
}

class VoiceSheet extends StatefulWidget {
  const VoiceSheet({super.key});
  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  final speech = SpeechToText();
  final ctl = TextEditingController();
  bool ready = false;
  bool listening = false;
  String lang = 'hi';
  String err = '';
  VoiceParse parse = const VoiceParse([], null, false);

  @override
  void dispose() {
    speech.cancel();
    ctl.dispose();
    super.dispose();
  }

  VoiceParse run(String text) => parseVoice(
        text,
        [for (final i in store.items) PItem(i.id, i.name)],
        [for (final c in store.custs) PItem(c.id, c.name)],
      );

  String? pick(List<LocaleName> locs, String id) {
    for (final l in locs) {
      if (l.localeId.replaceAll('-', '_').toLowerCase() == id) return l.localeId;
    }
    for (final l in locs) {
      if (l.localeId.toLowerCase().startsWith(id.substring(0, 2))) return l.localeId;
    }
    return null;
  }

  Future<void> start() async {
    setState(() => err = '');
    if (!ready) {
      ready = await speech.initialize(
        onError: (e) {
          if (mounted) {
            setState(() {
              err = 'Voice problem: ${e.errorMsg}. You can also type below.';
              listening = false;
            });
          }
        },
        onStatus: (s) {
          if (mounted && (s == 'done' || s == 'notListening')) setState(() => listening = false);
        },
      );
    }
    if (!mounted) return;
    if (!ready) {
      setState(() => err = 'Voice is not available. Allow microphone permission and turn on Google voice typing, or type below.');
      return;
    }
    final locs = await speech.locales();
    final loc = pick(locs, lang == 'hi' ? 'hi_in' : 'en_in');
    ctl.clear();
    setState(() {
      parse = run('');
      listening = true;
    });
    await speech.listen(
      onResult: (r) {
        if (!mounted) return;
        setState(() {
          ctl.text = r.recognizedWords;
          parse = run(ctl.text);
        });
      },
      listenOptions: SpeechListenOptions(
        localeId: loc,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: true,
      ),
    );
  }

  Future<void> stop() async {
    await speech.stop();
    if (mounted) setState(() => listening = false);
  }

  Map<String, double> get lineMap => {for (final l in parse.lines) l.id: l.q};

  double get total {
    var t = 0.0;
    for (final l in parse.lines) {
      final i = store.itemById(l.id);
      if (i != null) t += i.price * l.q;
    }
    return r2(t);
  }

  @override
  Widget build(BuildContext context) {
    final cust = parse.custId == null ? null : store.custs.where((c) => c.id == parse.custId).firstOrNull;
    final canKhata = parse.credit && cust != null && parse.lines.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Voice entry', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Say for example: "Ramesh ko 2 kilo chawal udhaar"', style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'hi', label: Text('Hindi')),
                ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {lang},
              onSelectionChanged: listening ? null : (s) => setState(() => lang = s.first),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: bigBtn,
              onPressed: listening ? stop : start,
              icon: Icon(listening ? Icons.stop : Icons.mic),
              label: Text(listening ? 'Stop' : 'Tap and speak'),
            ),
            if (err.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(err, style: const TextStyle(color: warn)),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              minLines: 1,
              maxLines: 3,
              onChanged: (v) => setState(() => parse = run(v)),
              decoration: deco('What was said (you can edit)'),
            ),
            const SizedBox(height: 12),
            if (parse.lines.isNotEmpty) ...[
              for (final l in parse.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text(store.itemById(l.id)?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600))),
                    Text('x${qty(l.q)}', style: const TextStyle(color: muted)),
                    SizedBox(
                      width: 84,
                      child: Text(money(r2((store.itemById(l.id)?.price ?? 0) * l.q)), textAlign: TextAlign.right),
                    ),
                  ]),
                ),
              const Divider(color: line),
              Row(children: [
                const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
                Text(money(total), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              if (parse.credit)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(cust != null ? 'Udhaar for ${cust.name}' : 'Udhaar: customer not found. Choose the customer at checkout.',
                      style: const TextStyle(color: muted)),
                ),
              const SizedBox(height: 14),
              if (canKhata) ...[
                FilledButton(
                  style: bigBtn,
                  onPressed: () {
                    final warns = store.recordSale(lineMap, cust.id);
                    final w = warns.isEmpty ? '' : '. Stock was low for ${warns.join(', ')}.';
                    Navigator.pop(context, VoiceOrder(lineMap, true, 'Saved ${money(total)} to ${cust.name}\'s khata$w'));
                  },
                  child: Text('Save as udhaar for ${cust.name}'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: bigOutline,
                  onPressed: () => Navigator.pop(context, VoiceOrder(lineMap, false, 'Added to cart')),
                  child: const Text('Only add to cart'),
                ),
              ] else
                FilledButton(
                  style: bigBtn,
                  onPressed: () => Navigator.pop(context, VoiceOrder(lineMap, false, 'Added to cart')),
                  child: const Text('Add to cart'),
                ),
            ] else if (ctl.text.trim().isNotEmpty)
              const Text('No item matched. Edit the text above using item names like Chawal or Aata.', style: TextStyle(color: muted)),
          ]),
        ),
      ),
    );
  }
}
