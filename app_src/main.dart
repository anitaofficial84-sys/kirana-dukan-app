import 'dart:convert';
import 'package:flutter/material.dart';
import 'phase2.dart';
import 'phase3.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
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
  double price, cost, stock, low, taxRate;
  bool track;
  String code;
  List<Map<String, dynamic>> priceHistory;
  List<Map<String, dynamic>> batches;
  Item(this.id, this.name, this.price, this.cost, this.stock,
      {this.track = true, this.low = 3, this.code = '', this.taxRate = 0, List<Map<String, dynamic>>? priceHistory, List<Map<String, dynamic>>? batches})
      : priceHistory = priceHistory ?? [], batches = batches ?? [];
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'price': price, 'cost': cost, 'stock': stock, 'track': track, 'low': low, 'code': code, 'taxRate': taxRate, 'priceHistory': priceHistory, 'batches': batches};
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
      taxRate: ((j['taxRate'] as num?) ?? 0).toDouble(),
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
  String paymentMethod;
  Entry(this.id, this.cid, this.credit, this.amt, this.t, this.note, {this.sid, this.paymentMethod = ''});
  Map<String, dynamic> toJson() =>
      {'id': id, 'cid': cid, 'credit': credit, 'amt': amt, 't': t, 'note': note, 'sid': sid, 'paymentMethod': paymentMethod};
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        j['id'] as String,
        j['cid'] as String,
        j['credit'] as bool,
        (j['amt'] as num).toDouble(),
        (j['t'] as num).toInt(),
        (j['note'] as String?) ?? '',
        sid: j['sid'] as String?,
        paymentMethod: (j['paymentMethod'] as String?) ?? '',
      );
}

class Line {
  String iid, name;
  double q, amt, ds, unitPrice, taxRate, discountAmt, taxAmt;
  List<Map<String, dynamic>> batchAllocations;
  Line(this.iid, this.name, this.q, this.amt, this.ds,
      {List<Map<String, dynamic>>? batchAllocations, this.unitPrice = 0, this.taxRate = 0, this.discountAmt = 0, this.taxAmt = 0})
      : batchAllocations = batchAllocations ?? [];
  Map<String, dynamic> toJson() => {
        'iid': iid, 'name': name, 'q': q, 'amt': amt, 'ds': ds,
        'batchAllocations': batchAllocations, 'unitPrice': unitPrice,
        'taxRate': taxRate, 'discountAmt': discountAmt, 'taxAmt': taxAmt,
      };
  factory Line.fromJson(Map<String, dynamic> j) => Line(
        j['iid'] as String,
        j['name'] as String,
        (j['q'] as num).toDouble(),
        (j['amt'] as num).toDouble(),
        ((j['ds'] as num?) ?? 0).toDouble(),
        batchAllocations: ((j['batchAllocations'] as List?) ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        unitPrice: ((j['unitPrice'] as num?) ?? 0).toDouble(),
        taxRate: ((j['taxRate'] as num?) ?? 0).toDouble(),
        discountAmt: ((j['discountAmt'] as num?) ?? 0).toDouble(),
        taxAmt: ((j['taxAmt'] as num?) ?? 0).toDouble(),
      );
}

class Sale {
  String id, summary, paymentMethod, billNo, note;
  int t;
  double amt, profit, subtotal, discount, tax, paidAmount, changeAmount;
  List<Line> lines;
  String? cid, eid;
  String status, cancelReason;
  int reversedAt;
  double refundAmount;
  Map<String,double> refundBreakdown;
  Sale(this.id, this.t, this.amt, this.profit, this.summary,
      {this.lines = const [], this.cid, this.eid, this.subtotal = 0, this.discount = 0,
       this.tax = 0, this.paymentMethod = 'cash', this.paidAmount = 0,
       this.changeAmount = 0, this.billNo = '', this.note = '', this.status = 'completed',
       this.cancelReason = '', this.reversedAt = 0, this.refundAmount = 0, Map<String,double>? refundBreakdown}) : refundBreakdown = refundBreakdown ?? {};
  bool get canUndo => lines.isNotEmpty && status == 'completed';
  double get dueAmount => (amt - paidAmount).clamp(0, amt).toDouble();
  Map<String, dynamic> toJson() => {
        'id': id, 't': t, 'amt': amt, 'profit': profit, 'summary': summary,
        'lines': lines.map((e) => e.toJson()).toList(), 'cid': cid, 'eid': eid,
        'subtotal': subtotal, 'discount': discount, 'tax': tax,
        'paymentMethod': paymentMethod, 'paidAmount': paidAmount,
        'changeAmount': changeAmount, 'billNo': billNo, 'note': note,
        'status': status, 'cancelReason': cancelReason, 'reversedAt': reversedAt, 'refundAmount': refundAmount, 'refundBreakdown': refundBreakdown,
      };
  factory Sale.fromJson(Map<String, dynamic> j) {
    final amount = (j['amt'] as num).toDouble();
    final customerId = j['cid'] as String?;
    return Sale(
      j['id'] as String,
      (j['t'] as num).toInt(),
      amount,
      ((j['profit'] as num?) ?? 0).toDouble(),
      (j['summary'] as String?) ?? '',
      lines: ((j['lines'] as List?) ?? const []).map((e) => Line.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      cid: customerId,
      eid: j['eid'] as String?,
      subtotal: ((j['subtotal'] as num?) ?? amount).toDouble(),
      discount: ((j['discount'] as num?) ?? 0).toDouble(),
      tax: ((j['tax'] as num?) ?? 0).toDouble(),
      paymentMethod: (j['paymentMethod'] as String?) ?? (customerId == null ? 'cash' : 'credit'),
      paidAmount: ((j['paidAmount'] as num?) ?? (customerId == null ? amount : 0)).toDouble(),
      changeAmount: ((j['changeAmount'] as num?) ?? 0).toDouble(),
      billNo: (j['billNo'] as String?) ?? '',
      note: (j['note'] as String?) ?? '',
      status: (j['status'] as String?) ?? 'completed',
      cancelReason: (j['cancelReason'] as String?) ?? '',
      reversedAt: ((j['reversedAt'] as num?) ?? 0).toInt(),
      refundAmount: ((j['refundAmount'] as num?) ?? 0).toDouble(),
      refundBreakdown: (j['refundBreakdown'] as Map?)?.map((k,v)=>MapEntry(k.toString(),(v as num).toDouble())) ?? {},
    );
  }
}

class Supplier {
  String id, name, phone, address, note;
  Supplier(this.id, this.name, this.phone, this.address, this.note);
  Map<String, dynamic> toJson() => {'id':id,'name':name,'phone':phone,'address':address,'note':note};
  factory Supplier.fromJson(Map<String,dynamic> j) => Supplier(j['id'] as String,j['name'] as String,(j['phone'] as String?) ?? '',(j['address'] as String?) ?? '',(j['note'] as String?) ?? '');
}
class SupplierEntry {
  String id, supplierId, note, paymentMethod; String? purchaseId; bool payable; double amount; int t;
  SupplierEntry(this.id,this.supplierId,this.payable,this.amount,this.t,this.note,{this.purchaseId,this.paymentMethod='' });
  Map<String,dynamic> toJson()=>{'id':id,'supplierId':supplierId,'payable':payable,'amount':amount,'t':t,'note':note,'purchaseId':purchaseId,'paymentMethod':paymentMethod};
  factory SupplierEntry.fromJson(Map<String,dynamic> j)=>SupplierEntry(j['id'] as String,j['supplierId'] as String,(j['payable'] as bool?) ?? true,((j['amount'] as num?) ?? 0).toDouble(),((j['t'] as num?) ?? 0).toInt(),(j['note'] as String?) ?? '',purchaseId:j['purchaseId'] as String?,paymentMethod:(j['paymentMethod'] as String?) ?? '');
}
class PurchaseLine {
  String itemId,itemName,batchNumber,expiry; double quantity,unitCost,total;
  PurchaseLine(this.itemId,this.itemName,this.quantity,this.unitCost,this.total,{this.batchNumber='',this.expiry=''});
  Map<String,dynamic> toJson()=>{'itemId':itemId,'itemName':itemName,'quantity':quantity,'unitCost':unitCost,'total':total,'batchNumber':batchNumber,'expiry':expiry};
  factory PurchaseLine.fromJson(Map<String,dynamic> j)=>PurchaseLine(j['itemId'] as String,j['itemName'] as String,((j['quantity'] as num?) ?? 0).toDouble(),((j['unitCost'] as num?) ?? 0).toDouble(),((j['total'] as num?) ?? 0).toDouble(),batchNumber:(j['batchNumber'] as String?) ?? '',expiry:(j['expiry'] as String?) ?? '');
}
class Purchase {
  String id,supplierId,billNo,note; int t; double total,paidAmount; List<PurchaseLine> lines;
  Purchase(this.id,this.supplierId,this.t,this.total,this.paidAmount,this.billNo,this.note,this.lines);
  double get dueAmount=>(total-paidAmount).clamp(0,total).toDouble();
  Map<String,dynamic> toJson()=>{'id':id,'supplierId':supplierId,'t':t,'total':total,'paidAmount':paidAmount,'billNo':billNo,'note':note,'lines':lines.map((e)=>e.toJson()).toList()};
  factory Purchase.fromJson(Map<String,dynamic> j)=>Purchase(j['id'] as String,j['supplierId'] as String,((j['t'] as num?) ?? 0).toInt(),((j['total'] as num?) ?? 0).toDouble(),((j['paidAmount'] as num?) ?? 0).toDouble(),(j['billNo'] as String?) ?? '',(j['note'] as String?) ?? '',((j['lines'] as List?) ?? []).whereType<Map>().map((e)=>PurchaseLine.fromJson(Map<String,dynamic>.from(e))).toList());
}
class Expense {
  String id,category,note; double amount; int t;
  Expense(this.id,this.category,this.amount,this.t,this.note);
  Map<String,dynamic> toJson()=>{'id':id,'category':category,'amount':amount,'t':t,'note':note};
  factory Expense.fromJson(Map<String,dynamic> j)=>Expense(j['id'] as String,(j['category'] as String?) ?? 'Other',((j['amount'] as num?) ?? 0).toDouble(),((j['t'] as num?) ?? 0).toInt(),(j['note'] as String?) ?? '');
}

class Snap {
  final List<Item> items;
  final List<Cust> custs;
  final List<Entry> ledger;
  final List<Sale> sales;
  final List<Supplier> suppliers;
  final List<SupplierEntry> supplierLedger;
  final List<Purchase> purchases;
  final List<Expense> expenses;
  Snap(this.items,this.custs,this.ledger,this.sales,{this.suppliers=const [],this.supplierLedger=const [],this.purchases=const [],this.expenses=const []});

  static Snap parse(String raw) {
    final m = jsonDecode(raw);
    if (m is! Map) throw const FormatException('bad backup');
    List<T> read<T>(String k, T Function(Map<String, dynamic>) f) {
      final v = m[k];
      if (v is! List) throw const FormatException('bad backup');
      return v.map((e) => f(Map<String, dynamic>.from(e as Map))).toList();
    }

    List<T> optional<T>(String k,T Function(Map<String,dynamic>) f){final v=m[k];if(v==null)return <T>[];if(v is! List)throw const FormatException('bad backup');return v.map((e)=>f(Map<String,dynamic>.from(e as Map))).toList();}
    return Snap(read('items',Item.fromJson),read('custs',Cust.fromJson),read('ledger',Entry.fromJson),read('sales',Sale.fromJson),suppliers:optional('suppliers',Supplier.fromJson),supplierLedger:optional('supplierLedger',SupplierEntry.fromJson),purchases:optional('purchases',Purchase.fromJson),expenses:optional('expenses',Expense.fromJson));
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
  List<Supplier> suppliers = [];
  List<SupplierEntry> supplierLedger = [];
  List<Purchase> purchases = [];
  List<Expense> expenses = [];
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
    suppliers=s.suppliers; supplierLedger=s.supplierLedger; purchases=s.purchases; expenses=s.expenses;
  }

  Map<String, dynamic> _data() => {
        'items': items.map((e) => e.toJson()).toList(),
        'custs': custs.map((e) => e.toJson()).toList(),
        'ledger': ledger.map((e) => e.toJson()).toList(),
        'sales': sales.map((e) => e.toJson()).toList(),
        'suppliers':suppliers.map((e)=>e.toJson()).toList(),'supplierLedger':supplierLedger.map((e)=>e.toJson()).toList(),
        'purchases':purchases.map((e)=>e.toJson()).toList(),'expenses':expenses.map((e)=>e.toJson()).toList(),
      };

  void save() {
    prefs?.setString(key, jsonEncode(_data()));
    notifyListeners();
  }

  String backupJson() => jsonEncode({'app':'dukan','v':4,..._data()});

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

  double balance(String cid)=>ledger.where((e)=>e.cid==cid).fold(0.0,(s,e)=>s+(e.credit?e.amt:-e.amt));
  double get totalDue=>custs.fold(0.0,(s,c)=>s+balance(c.id));
  List<Sale> get todaySales=>sales.where((s)=>isToday(s.t)).toList();
  double saleDue(Sale sale){
    if(sale.status!='completed')return 0;
    double linkedDue(Sale x){final rows=ledger.where((e)=>e.sid==x.id).toList();if(rows.isEmpty)return x.dueAmount;return rows.fold(0.0,(sum,e)=>sum+(e.credit?e.amt:-e.amt)).clamp(0,x.amt).toDouble();}
    final invoices=sales.where((x)=>x.cid==sale.cid&&x.status=='completed').toList()..sort((a,b)=>a.t.compareTo(b.t));
    final dueById=<String,double>{for(final x in invoices)x.id:linkedDue(x)};
    final oldPayments=ledger.where((e)=>e.cid==sale.cid&&!e.credit&&e.sid==null&&e.paymentMethod!='adjustment').toList()..sort((a,b)=>a.t.compareTo(b.t));
    for(final payment in oldPayments){var remaining=payment.amt;for(final invoice in invoices){if(invoice.t>payment.t||remaining<=0.004)continue;final due=dueById[invoice.id]??0;final take=remaining<due?remaining:due;if(take>0){dueById[invoice.id]=r2(due-take);remaining=r2(remaining-take);}}}
    return (dueById[sale.id]??0).clamp(0,sale.amt).toDouble();
  }
  double salePaid(Sale sale)=>r2((sale.amt-saleDue(sale)).clamp(0,sale.amt).toDouble());
  double supplierBalance(String id)=>supplierLedger.where((e)=>e.supplierId==id).fold(0.0,(sum,e)=>sum+(e.payable?e.amount:-e.amount));
  double get totalSupplierDue=>suppliers.fold(0.0,(sum,x)=>sum+supplierBalance(x.id));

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
        m[l.iid] = (m[l.iid] ?? 0) + l.q.round();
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
    if(sales.any((s)=>s.cid==id)||ledger.any((e)=>e.cid==id)) throw StateError('Customers with billing or khata history cannot be deleted. Edit the customer name instead.');
    custs.removeWhere((c)=>c.id==id); save();
  }

  void addEntry(String cid,bool credit,double amt,String note,{String paymentMethod='cash'}){if(amt<=0||!amt.isFinite)throw StateError('Enter a valid amount.');if(!custs.any((c)=>c.id==cid))throw StateError('Customer not found.');if(!credit){receiveCustomerPayment(cid,amt,note,paymentMethod:paymentMethod);return;}ledger.add(Entry(newId(),cid,true,r2(amt),DateTime.now().millisecondsSinceEpoch,note));save();}
  void receiveCustomerPayment(String cid,double amount,String note,{String paymentMethod='cash'}){final value=r2(amount);final available=balance(cid);if(value<=0||!value.isFinite)throw StateError('Enter a valid payment amount.');if(value>available+0.004)throw StateError('Payment cannot exceed customer balance ${money(available)}.');var remaining=value;final invoices=sales.where((s)=>s.cid==cid&&s.status=='completed'&&saleDue(s)>0.004).toList()..sort((a,b)=>a.t.compareTo(b.t));final now=DateTime.now().millisecondsSinceEpoch;for(final sale in invoices){if(remaining<=0.004)break;final due=saleDue(sale);final take=remaining<due?remaining:due;ledger.add(Entry(newId(),cid,false,r2(take),now,note.isEmpty?'Payment · ${sale.billNo}':note,sid:sale.id,paymentMethod:paymentMethod));remaining=r2(remaining-take);}if(remaining>0.004)ledger.add(Entry(newId(),cid,false,remaining,now,note.isEmpty?'Khata payment':note,paymentMethod:paymentMethod));save();}
  void deleteEntry(Entry e){if(e.sid!=null)throw StateError('Bill-linked entries cannot be deleted. Use a correcting entry.');ledger.removeWhere((x)=>x.id==e.id);save();}
  Supplier addSupplier(String name,String phone,String address,String note){if(name.trim().isEmpty)throw StateError('Supplier name is required.');final x=Supplier(newId(),name.trim(),phone.trim(),address.trim(),note.trim());suppliers.add(x);save();return x;}
  void recordPurchase(String supplierId,String itemId,double quantity,double unitCost,{double paid=0,String billNo='',String note='',String batchNumber='',String expiry=''}){final supplier=suppliers.where((x)=>x.id==supplierId).firstOrNull;final item=itemById(itemId);if(supplier==null||item==null)throw StateError('Choose a valid supplier and product.');if(quantity<=0||unitCost<0||!quantity.isFinite||!unitCost.isFinite)throw StateError('Enter a valid quantity and cost.');final total=r2(quantity*unitCost);if(paid<0||paid>total+0.004)throw StateError('Paid amount must be between zero and purchase total.');DateTime? exp;if(batchNumber.trim().isNotEmpty||expiry.trim().isNotEmpty){exp=DateTime.tryParse(expiry.trim());if(batchNumber.trim().isEmpty||exp==null)throw StateError('Enter both batch number and a valid expiry date.');if(exp.isBefore(DateTime.now()))throw StateError('Expiry date cannot be in the past.');}final oldQty=item.stock,oldCost=item.cost;if(!item.track){item.track=true;item.stock=0;}item.stock=r3(item.stock+quantity);if(oldQty+quantity>0)item.cost=r2((oldCost*oldQty+unitCost*quantity)/(oldQty+quantity));if(exp!=null)item.batches.add({'id':newId(),'number':batchNumber.trim(),'expiry':exp.toIso8601String().substring(0,10),'qty':quantity,'createdAt':DateTime.now().millisecondsSinceEpoch});if(oldCost!=item.cost||item.priceHistory.isEmpty)item.priceHistory.add({'at':DateTime.now().millisecondsSinceEpoch,'price':item.price,'cost':item.cost,'source':'purchase'});if(item.priceHistory.length>50)item.priceHistory.removeRange(0,item.priceHistory.length-50);final id=newId(),now=DateTime.now().millisecondsSinceEpoch;final line=PurchaseLine(item.id,item.name,quantity,unitCost,total,batchNumber:batchNumber.trim(),expiry:expiry.trim());purchases.add(Purchase(id,supplierId,now,total,r2(paid),billNo.trim(),note.trim(),[line]));supplierLedger.add(SupplierEntry(newId(),supplierId,true,total,now,'Purchase ${billNo.trim().isEmpty?id:billNo.trim()}',purchaseId:id));if(paid>0)supplierLedger.add(SupplierEntry(newId(),supplierId,false,r2(paid),now,'Payment for purchase',purchaseId:id,paymentMethod:'cash'));save();}
  double purchaseDue(Purchase p){final rows=supplierLedger.where((e)=>e.purchaseId==p.id).toList();if(rows.isEmpty)return p.dueAmount;return rows.fold(0.0,(sum,e)=>sum+(e.payable?e.amount:-e.amount)).clamp(0,p.total).toDouble();}
  void addSupplierPayment(String supplierId,double amount,{String method='cash',String note=''}){final value=r2(amount),due=supplierBalance(supplierId);if(!suppliers.any((x)=>x.id==supplierId))throw StateError('Supplier not found.');if(value<=0||value>due+0.004)throw StateError('Payment cannot exceed supplier due ${money(due)}.');var remaining=value;final invoices=purchases.where((p)=>p.supplierId==supplierId&&purchaseDue(p)>0.004).toList()..sort((a,b)=>a.t.compareTo(b.t));final now=DateTime.now().millisecondsSinceEpoch;for(final p in invoices){if(remaining<=0.004)break;final take=remaining<purchaseDue(p)?remaining:purchaseDue(p);supplierLedger.add(SupplierEntry(newId(),supplierId,false,r2(take),now,note.isEmpty?'Supplier payment':note,purchaseId:p.id,paymentMethod:method));remaining=r2(remaining-take);}if(remaining>0.004)supplierLedger.add(SupplierEntry(newId(),supplierId,false,remaining,now,note.isEmpty?'Supplier payment':note,paymentMethod:method));save();}
  void addExpense(String category,double amount,String note){if(amount<=0||!amount.isFinite)throw StateError('Enter a valid expense amount.');expenses.add(Expense(newId(),category.trim().isEmpty?'Other':category.trim(),r2(amount),DateTime.now().millisecondsSinceEpoch,note.trim()));save();}
  double expenseTotal({DateTime? from,DateTime? to})=>expenses.where((e){final d=DateTime.fromMillisecondsSinceEpoch(e.t);return(from==null||!d.isBefore(DateTime(from.year,from.month,from.day)))&&(to==null||d.isBefore(DateTime(to.year,to.month,to.day).add(const Duration(days:1))));}).fold(0.0,(sum,e)=>sum+e.amount);
  Map<String,double> unitsSold({int days=30}){final cutoff=DateTime.now().millisecondsSinceEpoch-days*86400000;final m=<String,double>{};for(final sale in sales.where((x)=>x.status=='completed'&&x.t>=cutoff)){for(final l in sale.lines){m[l.iid]=(m[l.iid]??0)+l.q;}}return m;}
  List<String> assistantInsights(){final out=<String>[];final low=items.where((i)=>i.track&&i.sellableStock<=i.low).toList()..sort((a,b)=>a.sellableStock.compareTo(b.sellableStock));if(low.isNotEmpty)out.add('${low.length} product(s) need restocking: ${low.take(3).map((e)=>e.name).join(', ')}.');final expired=items.where((i)=>i.expiredBatchStock>0).toList();if(expired.isNotEmpty)out.add('${expired.length} product(s) have expired batch stock; review and keep it out of sale.');final near=items.where((i)=>i.hasNearExpiryBatch).toList();if(near.isNotEmpty)out.add('${near.length} product(s) have batches expiring within 30 days: ${near.take(3).map((e)=>e.name).join(', ')}.');final dues=custs.where((c)=>balance(c.id)>0.004).toList()..sort((a,b)=>balance(b.id).compareTo(balance(a.id)));if(dues.isNotEmpty){final oldest=ledger.where((e)=>e.credit&&dues.any((c)=>c.id==e.cid)).toList()..sort((a,b)=>a.t.compareTo(b.t));final when=oldest.isEmpty?'': ' Oldest credit entry: ${dateText(oldest.first.t)}.';out.add('${dues.length} customer(s) have pending khata of ${money(totalDue)}. Highest due: ${dues.first.name} (${money(balance(dues.first.id))}).$when');}if(totalSupplierDue>0.004)out.add('Supplier payments pending: ${money(totalSupplierDue)}.');final noCost=items.where((i)=>i.cost<=0).length;if(noCost>0)out.add('$noCost product(s) have no cost price; profit estimates may be incomplete.');if(out.isEmpty)out.add('No urgent stock, expiry, or payment alerts right now.');return out;}

  Sale recordSale(Map<String, double> cart, String? cid,
      {double discount = 0, String paymentMethod = 'cash', double received = 0, String note = ''}) {
    if (cart.isEmpty) throw StateError('Cart is empty.');
    // Validate the entire cart before mutating stock: no partial or over-stock sale.
    for (final e in cart.entries) {
      final it = itemById(e.key);
      if (it == null) throw StateError('A product in the cart no longer exists.');
      if (e.value <= 0) throw StateError('Product quantity must be greater than zero.');
      if (it.track && e.value > it.sellableStock + 0.000001) {
        throw StateError('${it.name}: only ${qty(it.sellableStock)} sellable stock available.');
      }
    }
    final subtotal = r2(cart.entries.fold<double>(0, (sum, e) => sum + ((itemById(e.key)?.price ?? 0) * e.value)));
    if (discount < 0 || discount > subtotal + 0.000001) throw StateError('Discount cannot exceed the subtotal.');
    discount = r2(discount.clamp(0, subtotal).toDouble());
    if (paymentMethod != 'cash' && paymentMethod != 'upi' && paymentMethod != 'credit') throw StateError('Choose a valid payment method.');
    if (received < 0) throw StateError('Received amount cannot be negative.');
    if (paymentMethod == 'credit' && received > 0) throw StateError('Credit sale cannot have an upfront received amount.');
    double projectedTax = 0;
    var projectedDiscount = 0.0;
    final previewEntries = cart.entries.toList();
    for (var index = 0; index < previewEntries.length; index++) {
      final e = previewEntries[index];
      final it = itemById(e.key)!;
      final gross = r2(it.price * e.value);
      final part = index == previewEntries.length - 1 ? r2(discount - projectedDiscount) : (subtotal <= 0 ? 0.0 : r2(discount * gross / subtotal));
      projectedDiscount = r2(projectedDiscount + part);
      projectedTax = r2(projectedTax + r2((gross - part) * it.taxRate / 100));
    }
    final projectedTotal = r2(subtotal - discount + projectedTax);
    if (paymentMethod == 'upi' && received > projectedTotal + 0.000001) throw StateError('UPI received amount cannot exceed the bill total.');
    final projectedPaid = paymentMethod == 'credit' ? 0.0 : r2(received.clamp(0, projectedTotal).toDouble());
    if (projectedTotal - projectedPaid > 0.004 && cid == null) throw StateError('Select a customer to save the remaining balance as credit.');
    final lines = <Line>[];
    double tax = 0, profit = 0, allocatedDiscount = 0, total = 0;
    final entries = cart.entries.toList();
    for (var index = 0; index < entries.length; index++) {
      final e = entries[index];
      final it = itemById(e.key)!;
      final q = e.value;
      final gross = r2(it.price * q);
      final lineDiscount = index == entries.length - 1
          ? r2(discount - allocatedDiscount)
          : (subtotal <= 0 ? 0.0 : r2(discount * gross / subtotal));
      allocatedDiscount = r2(allocatedDiscount + lineDiscount);
      final taxable = (gross - lineDiscount).clamp(0, gross).toDouble();
      final lineTax = r2(taxable * it.taxRate / 100);
      final lineTotal = r2(taxable + lineTax);
      tax = r2(tax + lineTax);
      total = r2(total + lineTotal);
      if (it.cost > 0) profit += (it.price - it.cost) * q - lineDiscount;
      var ds = 0.0;
      final allocations = <Map<String, dynamic>>[];
      if (it.track) {
        ds = q;
        var remaining = ds;
        final batches = it.activeBatches.where((batch) => !(DateTime.tryParse((batch['expiry'] ?? '').toString())?.isBefore(DateTime.now()) ?? false)).toList()
          ..sort((a, b) => (DateTime.tryParse((a['expiry'] ?? '').toString()) ?? DateTime(9999)).compareTo(DateTime.tryParse((b['expiry'] ?? '').toString()) ?? DateTime(9999)));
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
      lines.add(Line(it.id, it.name, q, lineTotal, ds,
          batchAllocations: allocations, unitPrice: it.price, taxRate: it.taxRate,
          discountAmt: lineDiscount, taxAmt: lineTax));
    }
    total = r2(total);
    tax = r2(tax);
    profit = r2(profit);
    final paid = projectedPaid;
    final change = paymentMethod == 'cash' ? r2((received - total).clamp(0, double.infinity).toDouble()) : 0.0;
    final due = r2(total - paid);
    final now = DateTime.now().millisecondsSinceEpoch;
    final sid = newId();
    final billNo = 'DK-${sid.substring(sid.length - 10)}';
    final summary = lines.map((l) => '${l.name} x${qty(l.q)}').join(', ');
    String? eid;
    if (cid != null && due > 0.004) {
      eid = newId();
      ledger.add(Entry(eid, cid, true, due, now, 'Bill $billNo · $summary', sid: sid));
    }
    final sale = Sale(sid, now, total, profit, summary, lines: lines, cid: cid, eid: eid,
        subtotal: subtotal, discount: discount, tax: tax, paymentMethod: paymentMethod,
        paidAmount: paid, changeAmount: change, billNo: billNo, note: note);
    sales.add(sale);
    save();
    return sale;
  }

  int cancelSale(Sale s,{String reason='Cancelled / returned'}){if(s.status!='completed')return -1;final paidBefore=salePaid(s);final breakdown=<String,double>{};if(s.paidAmount>0&&s.paymentMethod!='credit')breakdown[s.paymentMethod]=r2(s.paidAmount);for(final e in ledger.where((e)=>e.sid==s.id&&!e.credit&&e.paymentMethod!='adjustment')){final method=e.paymentMethod.isEmpty?'unspecified':e.paymentMethod;breakdown[method]=r2((breakdown[method]??0)+e.amt);}final known=breakdown.values.fold(0.0,(a,b)=>a+b);if(paidBefore>known+0.004)breakdown['unspecified']=r2(paidBefore-known);var missing=0;for(final l in s.lines){final it=itemById(l.iid);if(it==null){if(l.ds>0)missing++;continue;}if(it.track){it.stock=r3(it.stock+l.ds);for(final a in l.batchAllocations){final bid=a['batchId']?.toString();Map<String,dynamic>? b;for(final candidate in it.batches){if(candidate['id']?.toString()==bid){b=candidate;break;}}if(b!=null)b['qty']=r3(((b['qty'] as num?)??0).toDouble()+((a['qty'] as num?)??0).toDouble());}}}final outstanding=saleDue(s);if(outstanding>0.004&&s.cid!=null)ledger.add(Entry(newId(),s.cid!,false,r2(outstanding),DateTime.now().millisecondsSinceEpoch,'Cancellation adjustment · ${s.billNo}',sid:s.id,paymentMethod:'adjustment'));s.refundAmount=paidBefore;s.refundBreakdown=breakdown;s.status='cancelled';s.cancelReason=reason;s.reversedAt=DateTime.now().millisecondsSinceEpoch;save();return missing;}
  int undoSale(Sale s)=>cancelSale(s);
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
      body: IndexedStack(index: tab, children: const [SellPage(), KhataPage(), ItemsPage(), ReportPage(), BusinessPage()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Sell'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Credit'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Items'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Report'),
        NavigationDestination(icon: Icon(Icons.business_center_outlined), selectedIcon: Icon(Icons.business_center), label: 'Business'),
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
  bool checkoutBusy = false;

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
    if (it.track && n > it.sellableStock + 0.000001) { snack(context, 'Only ${qty(it.sellableStock)} sellable stock available.'); return; }
    setState(() {
      if (n <= 0) { cart.remove(it.id); } else { cart[it.id] = r3(n); }
    });
  }

  Widget stepper(Item it) {
    final n = cart[it.id] ?? 0;
    if (n == 0) {
      return IconButton.filled(
        onPressed: it.track && it.sellableStock <= 0 ? null : () => setState(() => cart[it.id] = it.track && it.sellableStock < 1 ? it.sellableStock : 1),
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
        onPressed: it.track && n + 1 > it.sellableStock + 0.000001 ? null : () => setState(() => cart[it.id] = r3(n + 1)),
        icon: const Icon(Icons.add),
      ),
    ]);
  }

  Future<void> checkout() async {
    if (checkoutBusy || cart.isEmpty) return;
    checkoutBusy = true;
    try {
      final config = await showModalBottomSheet<CheckoutConfig>(
        context: context, isScrollControlled: true, backgroundColor: paper,
        builder: (_) => CheckoutSheet(cart: Map<String, double>.from(cart)),
      );
      if (config == null || !mounted) return;
      try {
        final sale = store.recordSale(cart, config.customerId, discount: config.discount, paymentMethod: config.paymentMethod, received: config.received, note: config.note);
        setState(() => cart.clear());
        if (!mounted) return;
        await showSaleReceipt(context, sale);
      } on StateError catch (e) {
        if (mounted) snack(context, e.message ?? 'Could not save this bill.');
      } catch (_) {
        if (mounted) snack(context, 'Bill could not be saved. Your cart is still available.');
      }
    } finally { checkoutBusy = false; }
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
            if (it.track && (cart[it.id] ?? 0) + 1 > it.sellableStock + 0.000001) return ScanResult('Not enough sellable stock for ${it.name}.', false);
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
          final list = store.items.where((i) => i.name.toLowerCase().contains(query.toLowerCase()) || (i.code.isNotEmpty && i.code.toLowerCase().contains(query.toLowerCase()))).toList()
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
                Expanded(child: TextField(onChanged: (v) => setState(() => query = v), decoration: deco('Search name or barcode', prefix: const Icon(Icons.search)))),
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
                                Text('${money(it.price)}${it.taxRate > 0 ? ' · GST ${qty(it.taxRate)}%' : ''}  ${it.track ? it.stockText : ''}',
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
                  Expanded(child: FilledButton(style: bigBtn, onPressed: checkout, child: Text('Bill & pay  ${money(total)}'))),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}


class CheckoutConfig {
  final double discount, received;
  final String paymentMethod, note;
  final String? customerId;
  const CheckoutConfig({required this.discount, required this.received, required this.paymentMethod, required this.customerId, required this.note});
}

class BillTotals {
  final double subtotal, discount, tax, total;
  const BillTotals(this.subtotal, this.discount, this.tax, this.total);
}

BillTotals calculateBillTotals(Map<String, double> cart, double discount) {
  var subtotal = 0.0;
  for (final e in cart.entries) {
    final item = store.itemById(e.key);
    if (item != null) subtotal += item.price * e.value;
  }
  subtotal = r2(subtotal);
  final safeDiscount = discount.clamp(0, subtotal).toDouble();
  var allocated = 0.0;
  var tax = 0.0;
  final entries = cart.entries.toList();
  for (var index = 0; index < entries.length; index++) {
    final e = entries[index];
    final item = store.itemById(e.key);
    if (item == null) continue;
    final gross = r2(item.price * e.value);
    final part = index == entries.length - 1 ? r2(safeDiscount - allocated) : (subtotal <= 0 ? 0 : r2(safeDiscount * gross / subtotal));
    allocated = r2(allocated + part);
    tax = r2(tax + r2((gross - part) * item.taxRate / 100));
  }
  return BillTotals(subtotal, safeDiscount, tax, r2(subtotal - safeDiscount + tax));
}

class CheckoutSheet extends StatefulWidget {
  final Map<String, double> cart;
  const CheckoutSheet({super.key, required this.cart});
  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  final discountController = TextEditingController(text: '0');
  final receivedController = TextEditingController();
  final noteController = TextEditingController();
  String discountMode = '₹';
  String paymentMethod = 'cash';
  String? customerId;
  bool receivedTouched = false;

  double get subtotal => calculateBillTotals(widget.cart, 0).subtotal;
  double get discountInput => double.tryParse(discountController.text.trim().replaceAll(',', '.')) ?? 0;
  double get discountAmount => discountMode == '%' ? subtotal * discountInput / 100 : discountInput;
  BillTotals get totals => calculateBillTotals(widget.cart, discountAmount.clamp(0, subtotal).toDouble());

  @override
  void initState() {
    super.initState();
    receivedController.text = calculateBillTotals(widget.cart, 0).total.toStringAsFixed(2);
  }

  @override
  void dispose() {
    discountController.dispose();
    receivedController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> chooseCustomer() async {
    final id = await pickCustomer(context);
    if (id != null && mounted) setState(() => customerId = id);
  }

  void submit() {
    if (discountController.text.trim().isNotEmpty && double.tryParse(discountController.text.trim().replaceAll(',', '.')) == null) { snack(context, 'Enter a valid discount.'); return; }
    final rawDiscount = discountInput;
    if (rawDiscount < 0 || (discountMode == '%' && rawDiscount > 100) || (discountMode == '₹' && rawDiscount > subtotal)) {
      snack(context, discountMode == '%' ? 'Discount must be between 0 and 100%.' : 'Discount cannot exceed subtotal.');
      return;
    }
    final total = totals.total;
    final received = paymentMethod == 'credit' ? 0.0 : (double.tryParse(receivedController.text.trim().replaceAll(',', '.')) ?? -1);
    if (received < 0) { snack(context, 'Enter a valid received amount.'); return; }
    if (paymentMethod == 'upi' && received > total + 0.000001) { snack(context, 'UPI amount cannot exceed the bill total.'); return; }
    final due = (total - received.clamp(0, total)).clamp(0, total).toDouble();
    if (due > 0.004 && customerId == null) { snack(context, 'Select a customer to save the remaining balance as credit.'); return; }
    Navigator.pop(context, CheckoutConfig(
      discount: r2(discountAmount), received: received,
      paymentMethod: paymentMethod, customerId: customerId, note: noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = totals;
    final received = paymentMethod == 'credit' ? 0.0 : (double.tryParse(receivedController.text.trim().replaceAll(',', '.')) ?? 0.0);
    final due = (t.total - received.clamp(0, t.total)).clamp(0, t.total).toDouble();
    final change = paymentMethod == 'cash' ? (received - t.total).clamp(0, double.infinity).toDouble() : 0.0;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const Text('Checkout & payment', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Row(children: [
                const Expanded(child: Text('Discount', style: TextStyle(fontWeight: FontWeight.w600))),
                SizedBox(width: 100, child: TextField(controller: discountController, textAlign: TextAlign.end,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: deco('0').copyWith(isDense: true),
                  onChanged: (_) { setState(() { if (!receivedTouched) receivedController.text = totals.total.toStringAsFixed(2); }); })),
                const SizedBox(width: 8),
                DropdownButton<String>(value: discountMode, items: const [DropdownMenuItem(value: '₹', child: Text('₹')), DropdownMenuItem(value: '%', child: Text('%'))],
                  onChanged: (v) { if (v != null) setState(() { discountMode = v; if (!receivedTouched) receivedController.text = totals.total.toStringAsFixed(2); }); }),
              ]),
              const SizedBox(height: 14),
              const Text('Payment method', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final m in const [('cash','Cash'),('upi','UPI'),('credit','Credit')])
                  ChoiceChip(label: Text(m.$2), selected: paymentMethod == m.$1, onSelected: (_) => setState(() {
                    paymentMethod = m.$1;
                    if (paymentMethod != 'credit' && !receivedTouched) receivedController.text = totals.total.toStringAsFixed(2);
                  })),
              ]),
              if (paymentMethod != 'credit') ...[
                const SizedBox(height: 12),
                TextField(controller: receivedController, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: deco(paymentMethod == 'cash' ? 'Cash received' : 'UPI amount received'),
                  onChanged: (_) => setState(() => receivedTouched = true)),
              ] else ...[
                const SizedBox(height: 8),
                const Text('The full bill amount will be added to the selected customer’s credit.', style: TextStyle(color: muted)),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: chooseCustomer, icon: const Icon(Icons.person_outline),
                label: Text(customerId == null ? 'Select customer (required for any due)' : 'Customer: ${store.custName(customerId)}')),
              const SizedBox(height: 10),
              TextField(controller: noteController, decoration: deco('Bill note (optional)'), textCapitalization: TextCapitalization.sentences),
              const Divider(height: 26),
              _totalRow('Subtotal', money(t.subtotal)),
              _totalRow('Discount', '-${money(t.discount)}'),
              _totalRow('GST (product rates)', money(t.tax)),
              const Divider(height: 18),
              _totalRow('Bill total', money(t.total), strong: true),
              _totalRow('Received', money(paymentMethod == 'credit' ? 0 : received.clamp(0, t.total).toDouble())),
              if (due > 0.004) _totalRow('Customer due', money(due)),
              if (change > 0.004) _totalRow('Change to return', money(change)),
              const SizedBox(height: 14),
              FilledButton(style: bigBtn, onPressed: submit, child: Text('Save bill · ${money(t.total)}')),
            ]),
          ),
        ),
      ),
    );
  }
}

Widget _totalRow(String label, String value, {bool strong = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(children: [Expanded(child: Text(label, style: TextStyle(fontWeight: strong ? FontWeight.w700 : FontWeight.w400))),
    Text(value, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w500, fontSize: strong ? 19 : 14))]),
);

String saleReceiptText(Sale s) {
  final bill = s.billNo.isEmpty ? s.id : s.billNo;
  final rows = <String>[
    'DUKAN · BILL RECEIPT', 'Bill: $bill', 'Date: ${DateTime.fromMillisecondsSinceEpoch(s.t).day}/${DateTime.fromMillisecondsSinceEpoch(s.t).month}/${DateTime.fromMillisecondsSinceEpoch(s.t).year} ${timeText(s.t)}',
    if (s.status == 'cancelled') 'STATUS: CANCELLED / RETURNED · Refund to process: ${money(s.refundAmount)}',
    if (store.custName(s.cid).isNotEmpty) 'Customer: ${store.custName(s.cid)}',
    '--------------------------------',
    for (final l in s.lines) '${l.name}  x${qty(l.q)}  ${money(l.amt)}',
    '--------------------------------',
    'Subtotal: ${money(s.subtotal)}', 'Discount: -${money(s.discount)}', 'GST: ${money(s.tax)}',
    'TOTAL: ${money(s.amt)}', 'Paid via ${s.paymentMethod.toUpperCase()}: ${money(s.paidAmount)}',
    if (store.saleDue(s) > 0.004) 'Due: ${money(store.saleDue(s))}',
    if (s.changeAmount > 0.004) 'Change: ${money(s.changeAmount)}',
    if (s.note.isNotEmpty) 'Note: ${s.note}', 'Thank you for shopping!'
  ];
  return rows.join('\n');
}

Future<void> shareSaleReceipt(BuildContext context, Sale s) async {
  try {
    await Share.share(saleReceiptText(s), subject: 'Dukan bill ${s.billNo.isEmpty ? s.id : s.billNo}');
  } catch (_) {
    if (context.mounted) snack(context, 'Could not open the share sheet.');
  }
}

Future<void> printSaleReceipt(BuildContext context, Sale s) async {
  try {
    final doc = pw.Document();
    final widgets = <pw.Widget>[
      pw.Center(child: pw.Text('DUKAN', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
      pw.Center(child: pw.Text('BILL RECEIPT')),
      pw.SizedBox(height: 8),
      pw.Text('Bill: ${s.billNo.isEmpty ? s.id : s.billNo}'),
      pw.Text('Date: ${dateText(s.t)} ${timeText(s.t)}'),
      if (store.custName(s.cid).isNotEmpty) pw.Text('Customer: ${store.custName(s.cid)}'),
      pw.Divider(),
      for (final l in s.lines) pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Row(children: [
        pw.Expanded(child: pw.Text('${l.name} x${qty(l.q)}')),
        pw.Text('Rs ${l.amt.toStringAsFixed(2)}'),
      ])),
      pw.Divider(),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('Subtotal'), pw.Text('Rs ${s.subtotal.toStringAsFixed(2)}')]),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('Discount'), pw.Text('- Rs ${s.discount.toStringAsFixed(2)}')]),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('GST'), pw.Text('Rs ${s.tax.toStringAsFixed(2)}')]),
      pw.SizedBox(height: 5),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('TOTAL', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)), pw.Text('Rs ${s.amt.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))]),
      pw.Text('Paid (${s.paymentMethod.toUpperCase()}): Rs ${s.paidAmount.toStringAsFixed(2)}'),
      if (store.saleDue(s) > 0.004) pw.Text('Due: Rs ${s.dueAmount.toStringAsFixed(2)}'),
      if (s.changeAmount > 0.004) pw.Text('Change: Rs ${s.changeAmount.toStringAsFixed(2)}'),
      if (s.note.isNotEmpty) pw.Text('Note: ${s.note}'),
      pw.SizedBox(height: 10), pw.Center(child: pw.Text('Thank you for shopping!')),
    ];
    doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.roll80, margin: const pw.EdgeInsets.all(12), build: (_) => widgets));
    await Printing.layoutPdf(name: '${s.billNo.isEmpty ? 'dukan-bill' : s.billNo}.pdf', onLayout: (_) async => doc.save());
  } catch (_) {
    if (context.mounted) snack(context, 'Could not prepare the printable bill.');
  }
}

Future<void> showSaleReceipt(BuildContext context, Sale s) async {
  await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
    backgroundColor: paper,
    title: Text('Bill ${s.billNo.isEmpty ? s.id : s.billNo}', style: const TextStyle(fontWeight: FontWeight.w700)),
    content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('${dateText(s.t)} · ${timeText(s.t)}', style: const TextStyle(color: muted)),
      if (store.custName(s.cid).isNotEmpty) Text('Customer: ${store.custName(s.cid)}'),
      const Divider(height: 20),
      for (final l in s.lines) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
        Expanded(child: Text('${l.name}  × ${qty(l.q)}')),
        Text(money(l.amt), style: const TextStyle(fontWeight: FontWeight.w600)),
      ])),
      const Divider(height: 20),
      _totalRow('Subtotal', money(s.subtotal)),
      _totalRow('Discount', '-${money(s.discount)}'),
      _totalRow('GST', money(s.tax)),
      _totalRow('Total', money(s.amt), strong: true),
      _totalRow('Paid · ${s.paymentMethod.toUpperCase()}', money(s.paidAmount)),
      if (store.saleDue(s) > 0.004) _totalRow('Due', money(s.dueAmount)),
      if (s.changeAmount > 0.004) _totalRow('Change', money(s.changeAmount)),
      if (s.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Note: ${s.note}')),
    ]))),
    actions: [
      TextButton.icon(onPressed: () => shareSaleReceipt(dialogContext, s), icon: const Icon(Icons.share_outlined), label: const Text('Share')),
      TextButton.icon(onPressed: () => printSaleReceipt(dialogContext, s), icon: const Icon(Icons.print_outlined), label: const Text('Print')),
      TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
    ],
  ));
}

class TodaySalesPage extends StatelessWidget {
  const TodaySalesPage({super.key});

  Future<void> undo(BuildContext context, Sale s) async {
    final ok = await confirm(
      context,
      'Cancel / return this bill?',
      '${s.summary}\n${money(s.amt)}\n\nStock will be restored. Any remaining customer due will be reversed. If money was received, refund ${money(store.salePaid(s))} outside the app and confirm it separately.',
      ok: 'Confirm return',
    );
    if (!ok) return;
    final miss = store.undoSale(s);
    if (!context.mounted) return;
    snack(context, miss < 0 ? 'This bill was already cancelled.' : miss > 0 ? 'Bill cancelled. Some deleted products could not be restored.' : 'Bill cancelled and stock restored. Process any refund separately.');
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
                      Text('${timeText(s.t)}  ${s.status == 'cancelled' ? 'CANCELLED · Refund ${money(s.refundAmount)}' : store.saleDue(s) > 0.004 ? 'Due ${money(store.saleDue(s))}${cn.isEmpty ? '' : ' · $cn'}' : 'Paid · ${s.paymentMethod.toUpperCase()}'}', style: TextStyle(color: s.status == 'cancelled' ? warn : muted)),
                    ]),
                  ),
                  Text(money(s.amt), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  TextButton(onPressed: () => showSaleReceipt(context, s), child: const Text('Bill')),
                  if (s.canUndo)
                    TextButton(onPressed: () => undo(context, s), child: const Text('Cancel / Return', style: TextStyle(color: warn)))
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

  Future<void> entry(BuildContext context,bool credit) async {
    final r=await form(context,credit?'Gave credit':'Payment received',credit?['Amount','Note (optional)']:['Amount','Note (optional)','Method: cash / upi / bank'],credit?['','']:['','','cash'],nums:{0});
    if(r==null)return;final a=double.tryParse(r[0].replaceAll(',','.'))??0;if(a<=0)return;final method=credit?'':(r.length>2?r[2].trim().toLowerCase():'cash');
    if(!credit&&!['cash','upi','bank'].contains(method)){snack(context,'Choose cash, upi, or bank as the payment method.');return;}
    try{store.addEntry(id,credit,a,r[1],paymentMethod:method);}on StateError catch(e){snack(context,e.message??'Could not save entry.');}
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
      try{store.deleteCust(cu.id);}on StateError catch(e){if(context.mounted)snack(context,e.message??'Customer cannot be deleted.');return;}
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
                      Text('${dateText(e.t)}${e.paymentMethod.isEmpty ? '' : ' · ${e.paymentMethod.toUpperCase()}'}${e.note.isEmpty ? '' : '  ${e.note}'}', style: const TextStyle(color: muted)),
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
      ['Name', 'Selling price', 'Cost price (optional)', 'Stock (leave empty to not track)', 'Low stock alert at', 'GST rate % (0 if none)'],
      [
        it?.name ?? '',
        it == null ? '' : qty(it.price),
        (it == null || it.cost <= 0) ? '' : qty(it.cost),
        (it == null || !it.track) ? '' : qty(it.stock),
        it == null ? '3' : qty(it.low),
        it == null ? '0' : qty(it.taxRate),
      ],
      nums: {1, 2, 3, 4, 5},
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
    final taxRate = r[5].isEmpty ? 0.0 : parseN(r[5]);
    if (taxRate < 0 || taxRate > 100) { if (mounted) snack(context, 'GST rate must be between 0 and 100%.'); return; }
    if (it == null) {
      final created = Item(newId(), r[0], price, cost, stock, track: tracked, low: low, taxRate: taxRate);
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
      it.taxRate = taxRate;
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
                                Text('${money(it.price)}  ${it.stockText}${it.taxRate > 0 ? '  · GST ${qty(it.taxRate)}%' : ''}', style: TextStyle(color: it.isLow ? warn : muted)),
                                if (it.hasExpiredBatch) Text('Expired batch: ${qty(it.expiredBatchStock)} · excluded from sales', style: const TextStyle(color: warn, fontSize: 11, fontWeight: FontWeight.w600)),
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
  final taxCtrls = <String, TextEditingController>{};
  String query = '';

  @override
  void dispose() {
    for (final c in [...priceCtrls.values, ...costCtrls.values, ...stockCtrls.values, ...taxCtrls.values]) {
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
        final tax = _number(taxCtrls[name]?.text ?? '');
        if (cost < 0 || stock < 0 || tax < 0 || tax > 100) {
          snack(context, 'Cost/stock cannot be negative and GST must be 0–100%.');
          return;
        }
        store.items.add(Item(newId(), name, price, cost, stock, track: stockText.isNotEmpty, taxRate: tax));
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
              const SizedBox(width: 7),
              _field(_ctrl(taxCtrls, name), 'GST %'),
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

class BusinessPage extends StatelessWidget {
  const BusinessPage({super.key});

  Future<void> addSupplier(BuildContext context) async {
    final r=await form(context,'Add supplier',['Supplier name','Phone','Address','Note'],['','','','']);
    if(r==null)return;
    try{store.addSupplier(r[0],r[1],r[2],r[3]);snack(context,'Supplier saved.');}on StateError catch(e){snack(context,e.message??'Could not save supplier.');}
  }

  Future<void> addExpense(BuildContext context) async {
    final r=await form(context,'Record business expense',['Category','Amount','Note'],['Other','',''],nums:{1});
    if(r==null)return;final a=double.tryParse(r[1].replaceAll(',','.'))??0;
    try{store.addExpense(r[0],a,r[2]);snack(context,'Expense saved.');}on StateError catch(e){snack(context,e.message??'Could not save expense.');}
  }

  Future<void> addPurchase(BuildContext context) async {
    if(store.suppliers.isEmpty){snack(context,'Add a supplier first.');return;}
    if(store.items.isEmpty){snack(context,'Add products before recording a purchase.');return;}
    String supplierId=store.suppliers.first.id,itemId=store.items.first.id;
    final qtyC=TextEditingController(text:'1'),costC=TextEditingController(text:store.items.first.cost.toStringAsFixed(2)),paidC=TextEditingController(text:'0'),billC=TextEditingController(),batchC=TextEditingController(),expiryC=TextEditingController(),noteC=TextEditingController();
    try {
      await showDialog<void>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
        title:const Text('Record purchase'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          DropdownButtonFormField<String>(value:supplierId,decoration:deco('Supplier'),items:[for(final x in store.suppliers) DropdownMenuItem(value:x.id,child:Text(x.name))],onChanged:(v){if(v!=null)setDialog((){supplierId=v;});}),
          const SizedBox(height:10),DropdownButtonFormField<String>(value:itemId,decoration:deco('Product'),items:[for(final x in store.items) DropdownMenuItem(value:x.id,child:Text(x.name))],onChanged:(v){if(v!=null)setDialog((){itemId=v;costC.text=store.itemById(v)?.cost.toStringAsFixed(2)??'0';});}),
          const SizedBox(height:10),TextField(controller:qtyC,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:deco('Quantity')),
          const SizedBox(height:10),TextField(controller:costC,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:deco('Purchase cost per unit')),
          const SizedBox(height:10),TextField(controller:paidC,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:deco('Paid now')),
          const SizedBox(height:10),TextField(controller:billC,decoration:deco('Supplier bill number')),
          const SizedBox(height:10),TextField(controller:batchC,decoration:deco('Batch number (optional)')),
          const SizedBox(height:10),TextField(controller:expiryC,decoration:deco('Expiry YYYY-MM-DD (optional)')),
          const SizedBox(height:10),TextField(controller:noteC,decoration:deco('Note (optional)')),
          const Padding(padding:EdgeInsets.only(top:8),child:Text('This entry records one product line. Use the same supplier bill number for additional products on that invoice.',style:TextStyle(color:muted,fontSize:12))),
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialogContext),child:const Text('Cancel')),FilledButton(onPressed:(){final q=double.tryParse(qtyC.text.replaceAll(',','.'))??0,c=double.tryParse(costC.text.replaceAll(',','.'))??-1,p=double.tryParse(paidC.text.replaceAll(',','.'))??0;try{store.recordPurchase(supplierId,itemId,q,c,paid:p,billNo:billC.text,note:noteC.text,batchNumber:batchC.text,expiry:expiryC.text);Navigator.pop(dialogContext);snack(context,'Purchase saved and stock updated.');}on StateError catch(e){snack(context,e.message??'Purchase could not be saved.');}},child:const Text('Save purchase'))])));
    } finally {qtyC.dispose();costC.dispose();paidC.dispose();billC.dispose();batchC.dispose();expiryC.dispose();noteC.dispose();}
  }

  Future<void> supplierList(BuildContext context) async {
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>const SupplierListPage()));
  }

  Future<void> assistant(BuildContext context) async {
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>const AssistantPage()));
  }

  @override Widget build(BuildContext context)=>SafeArea(child:ListenableBuilder(listenable:store,builder:(context,_){
    final recent=store.purchases.toList()..sort((a,b)=>b.t.compareTo(a.t));
    final recentExpenses=store.expenses.toList()..sort((a,b)=>b.t.compareTo(a.t));
    return ListView(padding:const EdgeInsets.fromLTRB(20,18,20,24),children:[
      const Text('Business',style:TextStyle(fontSize:28,fontWeight:FontWeight.w700)),
      const SizedBox(height:14),Row(children:[Expanded(child:statCard('Supplier due',money(store.totalSupplierDue))),const SizedBox(width:10),Expanded(child:statCard('Customers due',money(store.totalDue)))]),
      const SizedBox(height:18),const Text('Business tools',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
      const SizedBox(height:8),FilledButton.icon(style:bigBtn,onPressed:()=>addPurchase(context),icon:const Icon(Icons.add_shopping_cart),label:const Text('Record purchase & update stock')),
      const SizedBox(height:8),OutlinedButton.icon(style:bigOutline,onPressed:()=>addSupplier(context),icon:const Icon(Icons.person_add_alt_1),label:const Text('Add supplier')),
      const SizedBox(height:8),OutlinedButton.icon(style:bigOutline,onPressed:()=>supplierList(context),icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('Supplier ledger & payments')),
      const SizedBox(height:8),OutlinedButton.icon(style:bigOutline,onPressed:()=>addExpense(context),icon:const Icon(Icons.receipt_long_outlined),label:const Text('Record expense')),
      const SizedBox(height:8),OutlinedButton.icon(style:bigOutline,onPressed:()=>assistant(context),icon:const Icon(Icons.lightbulb_outline),label:const Text('Smart business assistant')),
      const SizedBox(height:20),const Text('Recent purchases',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
      if(recent.isEmpty)const Padding(padding:EdgeInsets.only(top:8),child:Text('No purchases recorded yet.',style:TextStyle(color:muted))),
      for(final p in recent.take(5))ListTile(contentPadding:EdgeInsets.zero,title:Text(p.lines.map((e)=>e.itemName).join(', ')),subtitle:Text('${store.suppliers.where((x)=>x.id==p.supplierId).firstOrNull?.name??'Supplier'} · ${dateText(p.t)}'),trailing:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.end,children:[Text(money(p.total),style:const TextStyle(fontWeight:FontWeight.w700)),Text('Due ${money(store.purchaseDue(p))}',style:const TextStyle(color:muted,fontSize:12))])),
      const SizedBox(height:12),const Text('Recent expenses',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),
      if(recentExpenses.isEmpty)const Padding(padding:EdgeInsets.only(top:8),child:Text('No expenses recorded yet.',style:TextStyle(color:muted))),
      for(final e in recentExpenses.take(5))ListTile(contentPadding:EdgeInsets.zero,title:Text(e.category),subtitle:Text('${dateText(e.t)}${e.note.isEmpty?'':' · ${e.note}'}'),trailing:Text(money(e.amount),style:const TextStyle(fontWeight:FontWeight.w700))),
    ]);
  }));
}

Widget statCard(String label,String value)=>Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:mist,borderRadius:BorderRadius.circular(16)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label,style:const TextStyle(color:muted,fontSize:13)),const SizedBox(height:5),Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w700))]));

class SupplierListPage extends StatelessWidget {
  const SupplierListPage({super.key});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Suppliers')),body:ListenableBuilder(listenable:store,builder:(context,_){final list=[...store.suppliers]..sort((a,b)=>store.supplierBalance(b.id).compareTo(store.supplierBalance(a.id)));if(list.isEmpty)return const Empty('No suppliers yet','Add suppliers from the Business tab.');return ListView.separated(itemCount:list.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(context,i){final x=list[i];return ListTile(title:Text(x.name,style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text(x.phone.isEmpty?'Supplier ledger':x.phone),trailing:Text(money(store.supplierBalance(x.id)),style:TextStyle(fontWeight:FontWeight.w700,color:store.supplierBalance(x.id)>0?warn:ink)),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SupplierDetailPage(x.id))));});}}));
}

class SupplierDetailPage extends StatelessWidget {
  final String id; const SupplierDetailPage(this.id,{super.key});
  Future<void> payment(BuildContext context)async{final r=await form(context,'Pay supplier',['Amount','Method: cash / upi / bank','Note'],['','cash',''],nums:{0});if(r==null)return;final a=double.tryParse(r[0].replaceAll(',','.'))??0;final m=r[1].trim().toLowerCase();if(!['cash','upi','bank'].contains(m)){snack(context,'Choose cash, upi, or bank.');return;}try{store.addSupplierPayment(id,a,method:m,note:r[2]);}on StateError catch(e){snack(context,e.message??'Payment failed.');}}
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_){final found=store.suppliers.where((x)=>x.id==id).toList();if(found.isEmpty)return const Scaffold();final supplier=found.first;final entries=store.supplierLedger.where((e)=>e.supplierId==id).toList()..sort((a,b)=>b.t.compareTo(a.t));final purchases=store.purchases.where((p)=>p.supplierId==id).toList()..sort((a,b)=>b.t.compareTo(a.t));return Scaffold(appBar:AppBar(title:Text(supplier.name)),body:ListView(padding:const EdgeInsets.all(20),children:[Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:mist,borderRadius:BorderRadius.circular(16)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Outstanding payable',style:TextStyle(color:muted)),Text(money(store.supplierBalance(id)),style:const TextStyle(fontSize:34,fontWeight:FontWeight.w700)),if(supplier.phone.isNotEmpty)Text(supplier.phone)])),const SizedBox(height:12),FilledButton(style:bigBtn,onPressed:store.supplierBalance(id)>0?()=>payment(context):null,child:const Text('Record payment')),const SizedBox(height:20),const Text('Purchase invoices',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),for(final p in purchases)ListTile(contentPadding:EdgeInsets.zero,title:Text(p.billNo.isEmpty?'Purchase ${p.id.substring(0,6)}':p.billNo),subtitle:Text('${dateText(p.t)} · ${p.lines.map((x)=>x.itemName).join(', ')}'),trailing:Text('Due ${money(store.purchaseDue(p))}')),const SizedBox(height:12),const Text('Supplier ledger',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),for(final e in entries)ListTile(contentPadding:EdgeInsets.zero,title:Text(e.payable?'Purchase payable':'Payment made'),subtitle:Text('${dateText(e.t)}${e.paymentMethod.isEmpty?'':' · ${e.paymentMethod.toUpperCase()}'} · ${e.note}'),trailing:Text('${e.payable?'+':'-'}${money(e.amount)}',style:TextStyle(fontWeight:FontWeight.w700,color:e.payable?warn:ink))) ]));});
}

class AssistantPage extends StatelessWidget {
  const AssistantPage({super.key});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Smart business assistant')),body:ListenableBuilder(listenable:store,builder:(context,_){final insights=store.assistantInsights();return ListView(padding:const EdgeInsets.all(20),children:[const Text('Business alerts',style:TextStyle(fontSize:22,fontWeight:FontWeight.w700)),const SizedBox(height:6),const Text('These suggestions are calculated from your saved stock, expiry, customer, supplier and cost data. They are rule-based insights, not predictions.',style:TextStyle(color:muted)),const SizedBox(height:16),for(var i=0;i<insights.length;i++)Container(margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:mist,borderRadius:BorderRadius.circular(14)),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(i==0?Icons.notifications_active_outlined:Icons.lightbulb_outline,color:ink),const SizedBox(width:10),Expanded(child:Text(insights[i],style:const TextStyle(fontWeight:FontWeight.w500)))])),const SizedBox(height:8),OutlinedButton(onPressed:()=>Navigator.pop(context),child:const Text('Back to Business'))]);}));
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
          final today = store.todaySales.where((x)=>x.status=='completed').toList();
          final sum = today.fold(0.0, (s, x) => s + x.amt);
          final profit = today.fold(0.0, (s, x) => s + x.profit);
          final todayPayments=store.ledger.where((e)=>!e.credit&&e.paymentMethod!='adjustment'&&isToday(e.t));
          final cashSales = today.where((x) => x.paymentMethod == 'cash').fold(0.0, (s, x) => s + x.paidAmount) + store.sales.where((x)=>x.status=='cancelled'&&isToday(x.reversedAt)&&isToday(x.t)&&x.paymentMethod=='cash').fold(0.0,(s,x)=>s+x.paidAmount) + todayPayments.where((e)=>e.paymentMethod=='cash').fold(0.0,(s,e)=>s+e.amt) - store.sales.where((x)=>x.status=='cancelled'&&isToday(x.reversedAt)).fold(0.0,(s,x)=>s+(x.refundBreakdown['cash']??0));
          final upiSales = today.where((x) => x.paymentMethod == 'upi').fold(0.0, (s, x) => s + x.paidAmount) + store.sales.where((x)=>x.status=='cancelled'&&isToday(x.reversedAt)&&isToday(x.t)&&x.paymentMethod=='upi').fold(0.0,(s,x)=>s+x.paidAmount) + todayPayments.where((e)=>e.paymentMethod=='upi').fold(0.0,(s,e)=>s+e.amt) - store.sales.where((x)=>x.status=='cancelled'&&isToday(x.reversedAt)).fold(0.0,(s,x)=>s+(x.refundBreakdown['upi']??0));
          final creditSales = today.fold(0.0, (s, x) => s + store.saleDue(x));
          final paid = todayPayments.fold(0.0,(s,e)=>s+e.amt);
          final manualCredit = store.ledger.where((e) => e.credit && e.sid == null && isToday(e.t)).fold(0.0, (s, e) => s + e.amt);
          final month = store.sales.where((x) {
            if(x.status!='completed') return false;
            final d = DateTime.fromMillisecondsSinceEpoch(x.t);
            return d.year == now.year && d.month == now.month;
          }).toList();
          final mSum = month.fold(0.0, (s, x) => s + x.amt);
          final mProfit = month.fold(0.0, (s, x) => s + x.profit);
          final todayExpense=store.expenseTotal(from:DateTime(now.year,now.month,now.day),to:DateTime(now.year,now.month,now.day));
          final monthExpense=store.expenseTotal(from:DateTime(now.year,now.month,1),to:DateTime(now.year,now.month+1,0));
          final velocity=store.unitsSold(days:30).entries.toList()..sort((a,b)=>b.value.compareTo(a.value));
          final days = <MapEntry<DateTime, double>>[];
          for (var i = 0; i < 7; i++) {
            final d = DateTime(now.year, now.month, now.day - i);
            final t = store.sales.where((x) => x.status=='completed' && sameDay(x.t, d)).fold(0.0, (s, x) => s + x.amt);
            days.add(MapEntry(d, t));
          }
          final low = store.items.where((i) => i.track && i.sellableStock <= i.low).toList()..sort((a, b) => a.sellableStock.compareTo(b.sellableStock));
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
            Row(children: [stat('Cash received', money(cashSales)), const SizedBox(width: 10), stat('UPI received', money(upiSales))]),
            const SizedBox(height: 10),
            Row(children:[stat('Khata payments',money(paid)),const SizedBox(width:10),stat('Refunds',money(store.sales.where((x)=>x.status=='cancelled'&&isToday(x.reversedAt)).fold(0.0,(a,x)=>a+x.refundAmount)),color:warn)]),
             const SizedBox(height: 10),
             Row(children: [stat('Credit due', money(creditSales + manualCredit)), const SizedBox(width: 10), stat('Khata payments', money(paid))]),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Profit counts only items that have a cost price.', style: TextStyle(color: muted, fontSize: 12)),
            ),
            title('This month'),
            Row(children: [stat('Total sales', money(mSum)), const SizedBox(width: 10), stat('Gross profit*', money(mProfit))]),
            const SizedBox(height: 10),
            Row(children: [stat('Expenses',money(monthExpense),color:warn),const SizedBox(width:10),stat('Est. net',money(mProfit-monthExpense))]),
            const Padding(padding:EdgeInsets.only(top:6),child:Text('*Profit is an estimate based on saved item cost at sale time; missing cost prices are excluded.',style:TextStyle(color:muted,fontSize:12))),
            const SizedBox(height: 10),
            Row(children: [stat('To collect (credit)', money(store.totalDue), color: store.totalDue > 0 ? warn : ink),const SizedBox(width:10),stat('Supplier due',money(store.totalSupplierDue),color:store.totalSupplierDue>0?warn:ink)]),
            title('Expenses today'),
            Row(children:[stat('Today',money(todayExpense)),const SizedBox(width:10),stat('This month',money(monthExpense))]),
            title('Product movement · last 30 days'),
            if(velocity.isEmpty) const Text('Sales data will appear here after bills are recorded.',style:TextStyle(color:muted)),
            for(final e in velocity.take(5)) Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[Expanded(child:Text(store.itemById(e.key)?.name??'Deleted product')),Text('${qty(e.value)} sold',style:const TextStyle(fontWeight:FontWeight.w700))])),
            if(velocity.length>5) Padding(padding:const EdgeInsets.only(top:6),child:Text('Slow / no sales: ${store.items.where((i)=>!velocity.take(5).any((e)=>e.key==i.id)).take(5).map((i)=>i.name).join(', ')}',style:const TextStyle(color:muted,fontSize:12))),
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
