import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:sqflite/sqflite.dart';

String fmtMoney(double amount) {
  if (amount.abs() < 0.005) return '₦0.00';
  if (amount < 0) return '-₦${NumberFormat('#,##0.00').format(amount.abs())}';
  return '₦${NumberFormat('#,##0.00').format(amount)}';
}

String fmtPlainMoney(double amount) {
  if (amount.abs() < 0.005) return '0.00';
  if (amount < 0) return '-${NumberFormat('#,##0.00').format(amount.abs())}';
  return NumberFormat('#,##0.00').format(amount);
}

String fmtQty(double q) => q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);
double parseNum(String s) => double.tryParse(s.trim().replaceAll(',', '')) ?? 0.0;

const availableDateFormats = [
  'dd/MM/yyyy HH:mm',
  'dd-MM-yyyy hh:mm a',
  'yyyy-MM-dd HH:mm',
  'dd MMM yyyy, hh:mm a',
];

String formatAppDate(DateTime dt, [String pattern = 'dd/MM/yyyy HH:mm']) {
  try {
    return DateFormat(pattern).format(dt);
  } catch (_) {
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }
}

String formatAppIso(String iso, [String pattern = 'dd/MM/yyyy HH:mm']) {
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  return formatAppDate(dt, pattern);
}

class AmanaMath {
  static double computeWac({
    required double currentQty,
    required double currentWac,
    required double addedQty,
    required double unitCost,
  }) {
    if (addedQty <= 0) return currentWac;
    final safeQty = currentQty < 0 ? 0.0 : currentQty;
    final totalQty = safeQty + addedQty;
    if (totalQty <= 0) return unitCost;
    return ((safeQty * currentWac) + (addedQty * unitCost)) / totalQty;
  }

  static String hashPin(String pin) {
    final bytes = utf8.encode('amana_bm_v1:${pin.trim()}');
    return sha256.convert(bytes).toString();
  }
}

enum StaffRole {
  admin,
  manager,
  cashier;

  String get label => switch (this) {
        StaffRole.admin => 'Admin',
        StaffRole.manager => 'Manager',
        StaffRole.cashier => 'Cashier',
      };

  static StaffRole fromString(String value) => StaffRole.values.firstWhere(
        (e) => e.name == value.toLowerCase(),
        orElse: () => StaffRole.cashier,
      );
}

class StaffUser {
  final int? id;
  final String name;
  final StaffRole role;
  final String pinHash;
  final bool active;
  final String createdAt;
  StaffUser({this.id, required this.name, required this.role, required this.pinHash, this.active = true, required this.createdAt});
  factory StaffUser.fromMap(Map<String, dynamic> m) => StaffUser(
        id: m['id'] as int?,
        name: m['name'] as String,
        role: StaffRole.fromString(m['role'] as String),
        pinHash: m['pin_hash'] as String,
        active: (m['active'] as int? ?? 1) == 1,
        createdAt: m['created_at'] as String,
      );
}

class Product {
  final int? id;
  final String sku;
  final String name;
  final String unit;
  final double stockQty;
  final double wacCost;
  final double sellPrice;
  final double minSellPrice;
  final double reorderLevel;
  final String updatedAt;
  Product({this.id, required this.sku, required this.name, required this.unit, required this.stockQty, required this.wacCost, required this.sellPrice, this.minSellPrice = 0, this.reorderLevel = 5, required this.updatedAt});
  factory Product.fromMap(Map<String, dynamic> m) => Product(
        id: m['id'] as int?,
        sku: m['sku'] as String,
        name: m['name'] as String,
        unit: m['unit'] as String,
        stockQty: (m['stock_qty'] as num).toDouble(),
        wacCost: (m['wac_cost'] as num).toDouble(),
        sellPrice: (m['sell_price'] as num).toDouble(),
        minSellPrice: (m['min_sell_price'] as num?)?.toDouble() ?? 0.0,
        reorderLevel: (m['reorder_level'] as num?)?.toDouble() ?? 5.0,
        updatedAt: m['updated_at'] as String,
      );
  Map<String, dynamic> toMap() => {'id': id, 'sku': sku, 'name': name, 'unit': unit, 'stock_qty': stockQty, 'wac_cost': wacCost, 'sell_price': sellPrice, 'min_sell_price': minSellPrice, 'reorder_level': reorderLevel, 'updated_at': updatedAt};
}

class Customer {
  final int? id;
  final String name;
  final String phone;
  final String address;
  final double balanceDue;
  final String createdAt;
  Customer({this.id, required this.name, required this.phone, required this.address, this.balanceDue = 0, required this.createdAt});
  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String? ?? '',
        address: m['address'] as String? ?? '',
        balanceDue: (m['balance_due'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['created_at'] as String,
      );
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'phone': phone, 'address': address, 'balance_due': balanceDue, 'created_at': createdAt};
}

class Supplier {
  final int? id;
  final String name;
  final String phone;
  final String address;
  final double balanceOwed;
  final String createdAt;
  Supplier({this.id, required this.name, required this.phone, required this.address, this.balanceOwed = 0, required this.createdAt});
  factory Supplier.fromMap(Map<String, dynamic> m) => Supplier(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String? ?? '',
        address: m['address'] as String? ?? '',
        balanceOwed: (m['balance_owed'] as num?)?.toDouble() ?? 0.0,
        createdAt: m['created_at'] as String,
      );
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'phone': phone, 'address': address, 'balance_owed': balanceOwed, 'created_at': createdAt};
}

class CartLine {
  final Product product;
  double qty;
  double unitPrice;
  double unitCost;
  bool preSale;
  CartLine({required this.product, required this.qty, required this.unitPrice, required this.unitCost, this.preSale = false});
  double get lineTotal => qty * unitPrice;
  double get lineCostTotal => qty * unitCost;
}

class SaleRecord {
  final int? id;
  final String receiptNo;
  final int? customerId;
  final String customerName;
  final int? staffId;
  final String staffName;
  final String paymentMethod;
  final double subtotal;
  final double discount;
  final double total;
  final double oldBalance;
  final double amountPaid;
  final double balanceAdded;
  final double totalCost;
  final String status;
  final String? refundedBy;
  final String createdAt;
  SaleRecord({this.id, required this.receiptNo, this.customerId, required this.customerName, this.staffId, required this.staffName, required this.paymentMethod, required this.subtotal, required this.discount, required this.total, this.oldBalance = 0, required this.amountPaid, required this.balanceAdded, required this.totalCost, required this.status, this.refundedBy, required this.createdAt});
  double get grandPayable => total + oldBalance;
  factory SaleRecord.fromMap(Map<String, dynamic> m) => SaleRecord(
        id: m['id'] as int?,
        receiptNo: m['receipt_no'] as String,
        customerId: m['customer_id'] as int?,
        customerName: m['customer_name'] as String? ?? 'Walk-in',
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String? ?? '',
        paymentMethod: m['payment_method'] as String,
        subtotal: (m['subtotal'] as num).toDouble(),
        discount: (m['discount'] as num).toDouble(),
        total: (m['total'] as num).toDouble(),
        oldBalance: (m['old_balance'] as num?)?.toDouble() ?? 0.0,
        amountPaid: (m['amount_paid'] as num).toDouble(),
        balanceAdded: (m['balance_added'] as num).toDouble(),
        totalCost: (m['total_cost'] as num).toDouble(),
        status: m['status'] as String,
        refundedBy: m['refunded_by'] as String?,
        createdAt: m['created_at'] as String,
      );
}

class SaleItemRecord {
  final int? id;
  final int saleId;
  final int productId;
  final String productName;
  final double qty;
  final double unitPrice;
  final double unitCost;
  SaleItemRecord({this.id, required this.saleId, required this.productId, required this.productName, required this.qty, required this.unitPrice, required this.unitCost});
  factory SaleItemRecord.fromMap(Map<String, dynamic> m) => SaleItemRecord(
        id: m['id'] as int?,
        saleId: m['sale_id'] as int,
        productId: m['product_id'] as int,
        productName: m['product_name'] as String,
        qty: (m['qty'] as num).toDouble(),
        unitPrice: (m['unit_price'] as num).toDouble(),
        unitCost: (m['unit_cost'] as num).toDouble(),
      );
}

class DebtPaymentRecord {
  final int? id;
  final int customerId;
  final String customerName;
  final double amount;
  final String method;
  final String note;
  final String staffName;
  final String createdAt;
  DebtPaymentRecord({this.id, required this.customerId, required this.customerName, required this.amount, required this.method, required this.note, required this.staffName, required this.createdAt});
  factory DebtPaymentRecord.fromMap(Map<String, dynamic> m) => DebtPaymentRecord(
        id: m['id'] as int?,
        customerId: m['customer_id'] as int,
        customerName: m['customer_name'] as String,
        amount: (m['amount'] as num).toDouble(),
        method: m['method'] as String,
        note: m['note'] as String? ?? '',
        staffName: m['staff_name'] as String,
        createdAt: m['created_at'] as String,
      );
}

class SupplierPaymentRecord {
  final int? id;
  final int supplierId;
  final String supplierName;
  final double amount;
  final String method;
  final String note;
  final String staffName;
  final String createdAt;
  SupplierPaymentRecord({this.id, required this.supplierId, required this.supplierName, required this.amount, required this.method, required this.note, required this.staffName, required this.createdAt});
  factory SupplierPaymentRecord.fromMap(Map<String, dynamic> m) => SupplierPaymentRecord(
        id: m['id'] as int?,
        supplierId: m['supplier_id'] as int,
        supplierName: m['supplier_name'] as String,
        amount: (m['amount'] as num).toDouble(),
        method: m['method'] as String,
        note: m['note'] as String? ?? '',
        staffName: m['staff_name'] as String,
        createdAt: m['created_at'] as String,
      );
}

class PurchaseOrderRecord {
  final int? id;
  final String poNumber;
  final int supplierId;
  final String supplierName;
  final String status;
  final double totalAmount;
  final double oldBalance;
  final double amountPaid;
  final String createdAt;
  PurchaseOrderRecord({this.id, required this.poNumber, required this.supplierId, required this.supplierName, required this.status, required this.totalAmount, this.oldBalance = 0, required this.amountPaid, required this.createdAt});
  double get grandPayable => totalAmount + oldBalance;
  factory PurchaseOrderRecord.fromMap(Map<String, dynamic> m) => PurchaseOrderRecord(
        id: m['id'] as int?,
        poNumber: m['po_number'] as String,
        supplierId: m['supplier_id'] as int,
        supplierName: m['supplier_name'] as String,
        status: m['status'] as String,
        totalAmount: (m['total_amount'] as num).toDouble(),
        oldBalance: (m['old_balance'] as num?)?.toDouble() ?? 0.0,
        amountPaid: (m['amount_paid'] as num).toDouble(),
        createdAt: m['created_at'] as String,
      );
}

class PurchaseOrderItemRecord {
  final int? id;
  final int poId;
  final int productId;
  final String productName;
  final double qty;
  final double unitCost;
  PurchaseOrderItemRecord({this.id, required this.poId, required this.productId, required this.productName, required this.qty, required this.unitCost});
  factory PurchaseOrderItemRecord.fromMap(Map<String, dynamic> m) => PurchaseOrderItemRecord(
        id: m['id'] as int?,
        poId: m['po_id'] as int,
        productId: m['product_id'] as int,
        productName: m['product_name'] as String,
        qty: (m['qty'] as num).toDouble(),
        unitCost: (m['unit_cost'] as num).toDouble(),
      );
}

class ExpenseRecord {
  final int? id;
  final String category;
  final String description;
  final double amount;
  final String staffName;
  final String createdAt;
  ExpenseRecord({this.id, required this.category, required this.description, required this.amount, required this.staffName, required this.createdAt});
  factory ExpenseRecord.fromMap(Map<String, dynamic> m) => ExpenseRecord(
        id: m['id'] as int?,
        category: m['category'] as String,
        description: m['description'] as String,
        amount: (m['amount'] as num).toDouble(),
        staffName: m['staff_name'] as String,
        createdAt: m['created_at'] as String,
      );
}

class AuditLogRecord {
  final int? id;
  final String actorName;
  final String actorRole;
  final String action;
  final String details;
  final String createdAt;
  AuditLogRecord({this.id, required this.actorName, required this.actorRole, required this.action, required this.details, required this.createdAt});
  factory AuditLogRecord.fromMap(Map<String, dynamic> m) => AuditLogRecord(
        id: m['id'] as int?,
        actorName: m['actor_name'] as String,
        actorRole: m['actor_role'] as String,
        action: m['action'] as String,
        details: m['details'] as String,
        createdAt: m['created_at'] as String,
      );
}

class SyncOutboxRecord {
  final int? id;
  final String entityType;
  final String entityId;
  final String operation;
  final String payloadJson;
  final bool synced;
  final String createdAt;
  SyncOutboxRecord({this.id, required this.entityType, required this.entityId, required this.operation, required this.payloadJson, required this.synced, required this.createdAt});
  factory SyncOutboxRecord.fromMap(Map<String, dynamic> m) => SyncOutboxRecord(
        id: m['id'] as int?,
        entityType: m['entity_type'] as String,
        entityId: m['entity_id'] as String,
        operation: m['operation'] as String,
        payloadJson: m['payload_json'] as String,
        synced: (m['synced'] as int? ?? 0) == 1,
        createdAt: m['created_at'] as String,
      );
}

class DashboardSummary {
  final double todaySales;
  final double todayProfit;
  final double todayExpenses;
  final double totalReceivables;
  final double totalPayables;
  final int lowStockCount;
  final int pendingSyncCount;
  DashboardSummary({required this.todaySales, required this.todayProfit, required this.todayExpenses, required this.totalReceivables, required this.totalPayables, required this.lowStockCount, required this.pendingSyncCount});
}

class ProfitLossSummary {
  final double sales;
  final double cogs;
  final double expenses;
  final double purchases;
  final double grossProfit;
  final double netProfit;
  ProfitLossSummary({required this.sales, required this.cogs, required this.expenses, required this.purchases, required this.grossProfit, required this.netProfit});
}

class OpenCloseItemRow {
  final String name;
  final String unit;
  final double openQty;
  final double inQty;
  final double outQty;
  final double closeQty;
  final double price;
  double get openAmount => openQty * price;
  double get closeAmount => closeQty * price;
  OpenCloseItemRow({required this.name, required this.unit, required this.openQty, required this.inQty, required this.outQty, required this.closeQty, required this.price});
}

class OpenCloseReport {
  final List<OpenCloseItemRow> items;
  final double totalOpenAmount;
  final double totalCloseAmount;
  final double salesIn;
  final double debtIn;
  final double purchaseOut;
  final double expenseOut;
  double get totalOpenQty => items.fold(0, (s, i) => s + i.openQty);
  double get totalInQty => items.fold(0, (s, i) => s + i.inQty);
  double get totalOutQty => items.fold(0, (s, i) => s + i.outQty);
  double get totalCloseQty => items.fold(0, (s, i) => s + i.closeQty);
  double get amountIn => salesIn + debtIn;
  double get amountOut => purchaseOut + expenseOut;
  double get netCash => amountIn - amountOut;
  OpenCloseReport({required this.items, required this.totalOpenAmount, required this.totalCloseAmount, required this.salesIn, required this.debtIn, required this.purchaseOut, required this.expenseOut});
}

class AmanaDb {
  AmanaDb._();
  static final AmanaDb instance = AmanaDb._();
  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbDir, 'amana_business_manager.db'),
      version: 3,
      onCreate: _onCreate,
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 2) {
          final cols = await db.rawQuery('PRAGMA table_info(products)');
          if (!cols.any((c) => c['name'] == 'min_sell_price')) {
            await db.execute('ALTER TABLE products ADD COLUMN min_sell_price REAL NOT NULL DEFAULT 0');
          }
        }
        if (oldV < 3) {
          final sCols = await db.rawQuery('PRAGMA table_info(sales)');
          if (!sCols.any((c) => c['name'] == 'old_balance')) {
            await db.execute('ALTER TABLE sales ADD COLUMN old_balance REAL NOT NULL DEFAULT 0');
          }
          final pCols = await db.rawQuery('PRAGMA table_info(purchase_orders)');
          if (!pCols.any((c) => c['name'] == 'old_balance')) {
            await db.execute('ALTER TABLE purchase_orders ADD COLUMN old_balance REAL NOT NULL DEFAULT 0');
          }
          await db.execute('''CREATE TABLE IF NOT EXISTS supplier_payments (
            id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL, supplier_name TEXT NOT NULL,
            amount REAL NOT NULL, method TEXT NOT NULL, note TEXT, staff_name TEXT NOT NULL, created_at TEXT NOT NULL)''');
        }
      },
    );
    return _db!;
  }

  String _now() => DateTime.now().toIso8601String();
  String _todayPrefix() => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''CREATE TABLE staff_users (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, role TEXT NOT NULL, pin_hash TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE products (id INTEGER PRIMARY KEY AUTOINCREMENT, sku TEXT NOT NULL, name TEXT NOT NULL, unit TEXT NOT NULL, stock_qty REAL NOT NULL DEFAULT 0, wac_cost REAL NOT NULL DEFAULT 0, sell_price REAL NOT NULL DEFAULT 0, min_sell_price REAL NOT NULL DEFAULT 0, reorder_level REAL NOT NULL DEFAULT 5, updated_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE customers (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT, address TEXT, balance_due REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE suppliers (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT, address TEXT, balance_owed REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE sales (id INTEGER PRIMARY KEY AUTOINCREMENT, receipt_no TEXT NOT NULL, customer_id INTEGER, customer_name TEXT, staff_id INTEGER, staff_name TEXT, payment_method TEXT NOT NULL, subtotal REAL NOT NULL, discount REAL NOT NULL DEFAULT 0, total REAL NOT NULL, old_balance REAL NOT NULL DEFAULT 0, amount_paid REAL NOT NULL, balance_added REAL NOT NULL DEFAULT 0, total_cost REAL NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'completed', refunded_by TEXT, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE sale_items (id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER NOT NULL, product_name TEXT NOT NULL, qty REAL NOT NULL, unit_price REAL NOT NULL, unit_cost REAL NOT NULL)''');
    await db.execute('''CREATE TABLE debt_payments (id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL, customer_name TEXT NOT NULL, amount REAL NOT NULL, method TEXT NOT NULL, note TEXT, staff_name TEXT NOT NULL, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE supplier_payments (id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL, supplier_name TEXT NOT NULL, amount REAL NOT NULL, method TEXT NOT NULL, note TEXT, staff_name TEXT NOT NULL, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE purchase_orders (id INTEGER PRIMARY KEY AUTOINCREMENT, po_number TEXT NOT NULL, supplier_id INTEGER NOT NULL, supplier_name TEXT NOT NULL, status TEXT NOT NULL, total_amount REAL NOT NULL, old_balance REAL NOT NULL DEFAULT 0, amount_paid REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL, received_at TEXT)''');
    await db.execute('''CREATE TABLE purchase_order_items (id INTEGER PRIMARY KEY AUTOINCREMENT, po_id INTEGER NOT NULL, product_id INTEGER NOT NULL, product_name TEXT NOT NULL, qty REAL NOT NULL, unit_cost REAL NOT NULL)''');
    await db.execute('''CREATE TABLE expenses (id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL, description TEXT NOT NULL, amount REAL NOT NULL, staff_name TEXT NOT NULL, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE audit_logs (id INTEGER PRIMARY KEY AUTOINCREMENT, actor_name TEXT NOT NULL, actor_role TEXT NOT NULL, action TEXT NOT NULL, details TEXT NOT NULL, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE sync_outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, payload_json TEXT NOT NULL, synced INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)''');

    await db.insert('staff_users', {'name': 'Babban Admin', 'role': 'admin', 'pin_hash': AmanaMath.hashPin('1234'), 'active': 1, 'created_at': _now()});
    await db.insert('app_settings', {'key': 'shop_name', 'value': 'AMANA BUSINESS MANAGER'});
    await db.insert('app_settings', {'key': 'shop_phone', 'value': '0800-000-0000'});
    await db.insert('app_settings', {'key': 'shop_address', 'value': 'Kasuwar Sabon Gari'});
    await db.insert('app_settings', {'key': 'sync_url', 'value': ''});
    await db.insert('app_settings', {'key': 'date_format', 'value': 'dd/MM/yyyy HH:mm'});
    await db.insert('app_settings', {'key': 'date_mode', 'value': 'auto'});
    await db.insert('app_settings', {'key': 'fingerprint_enabled', 'value': '0'});
    await db.insert('app_settings', {'key': 'fingerprint_staff_id', 'value': '1'});
    await db.insert('app_settings', {'key': 'next_sale_inv', 'value': '1'});
    await db.insert('app_settings', {'key': 'next_purchase_inv', 'value': '1'});
  }

  Future<void> _logAndQueue(DatabaseExecutor txn, {required String actorName, required String actorRole, required String action, required String details, required String entityType, required String entityId, required String operation, required Map<String, dynamic> payload}) async {
    final now = _now();
    await txn.insert('audit_logs', {'actor_name': actorName, 'actor_role': actorRole, 'action': action, 'details': details, 'created_at': now});
    await txn.insert('sync_outbox', {'entity_type': entityType, 'entity_id': entityId, 'operation': operation, 'payload_json': jsonEncode(payload), 'synced': 0, 'created_at': now});
  }

  Future<Map<String, String>> getShopSettings() async {
    final db = await database;
    return {for (final r in await db.query('app_settings')) r['key'] as String: r['value'] as String};
  }

  Future<void> setSettingRaw(String key, String value) async {
    final db = await database;
    await db.insert('app_settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveShopSettings(Map<String, String> values, StaffUser actor) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final e in values.entries) {
        await txn.insert('app_settings', {'key': e.key, 'value': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'UPDATE_SETTINGS', details: 'An sabunta bayanan shago/logo', entityType: 'settings', entityId: 'shop', operation: 'UPSERT', payload: {'updated': true});
    });
  }

  Future<int> _peekNextSeq(DatabaseExecutor db, {required bool isSale}) async {
    final key = isSale ? 'next_sale_inv' : 'next_purchase_inv';
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isNotEmpty) {
      final parsed = int.tryParse(rows.first['value'] as String);
      if (parsed != null && parsed >= 1) return parsed;
    }
    final tbl = isSale ? 'sales' : 'purchase_orders';
    final cnt = ((await db.rawQuery('SELECT COUNT(*) AS c FROM $tbl')).first['c'] as num).toInt();
    return cnt + 1;
  }

  Future<String> getNextInvoiceNo({required bool isSale}) async {
    final db = await database;
    final n = await _peekNextSeq(db, isSale: isSale);
    return '${isSale ? "INV" : "PINV"}-${n.toString().padLeft(4, '0')}';
  }

  Future<double> lookupClientBalanceByName(String name) async {
    final n = name.trim().toLowerCase();
    if (n.isEmpty) return 0;
    final db = await database;
    final rows = await db.query('customers', where: 'LOWER(name) = ?', whereArgs: [n], limit: 1);
    if (rows.isEmpty) return 0;
    return (rows.first['balance_due'] as num?)?.toDouble() ?? 0.0;
  }

  Future<double> lookupSupplierBalanceByName(String name) async {
    final n = name.trim().toLowerCase();
    if (n.isEmpty) return 0;
    final db = await database;
    final rows = await db.query('suppliers', where: 'LOWER(name) = ?', whereArgs: [n], limit: 1);
    if (rows.isEmpty) return 0;
    return (rows.first['balance_owed'] as num?)?.toDouble() ?? 0.0;
  }

  Future<StaffUser?> authenticatePin(String pin) async {
    final db = await database;
    final rows = await db.query('staff_users', where: 'pin_hash = ? AND active = 1', whereArgs: [AmanaMath.hashPin(pin)], limit: 1);
    return rows.isEmpty ? null : StaffUser.fromMap(rows.first);
  }

  Future<StaffUser?> getFingerprintUser() async {
    final db = await database;
    final s = await getShopSettings();
    final id = int.tryParse(s['fingerprint_staff_id'] ?? '1') ?? 1;
    var rows = await db.query('staff_users', where: 'id = ? AND active = 1', whereArgs: [id], limit: 1);
    if (rows.isEmpty) {
      rows = await db.query('staff_users', where: 'role = ? AND active = 1', whereArgs: ['admin'], limit: 1);
    }
    return rows.isEmpty ? null : StaffUser.fromMap(rows.first);
  }

  Future<StaffUser?> verifyAdminPin(String pin) async {
    final db = await database;
    final rows = await db.query('staff_users', where: 'pin_hash = ? AND role = ? AND active = 1', whereArgs: [AmanaMath.hashPin(pin), 'admin'], limit: 1);
    return rows.isEmpty ? null : StaffUser.fromMap(rows.first);
  }

  Future<List<StaffUser>> getStaff() async => (await (await database).query('staff_users', orderBy: 'id ASC')).map(StaffUser.fromMap).toList();

  Future<void> addStaff({required String name, required StaffRole role, required String pin, required StaffUser actor}) async {
    final db = await database;
    final pinHash = AmanaMath.hashPin(pin);
    if ((await db.query('staff_users', where: 'pin_hash = ? AND active = 1', whereArgs: [pinHash])).isNotEmpty) {
      throw Exception('Wannan PIN ɗin yana hannun wani ma\'aikaci.');
    }
    await db.transaction((txn) async {
      final id = await txn.insert('staff_users', {'name': name.trim(), 'role': role.name, 'pin_hash': pinHash, 'active': 1, 'created_at': _now()});
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'ADD_STAFF', details: 'An ƙara ma\'aikaci: $name (${role.label})', entityType: 'staff', entityId: '$id', operation: 'INSERT', payload: {'id': id, 'name': name, 'role': role.name});
    });
  }

  Future<void> updateStaff({required int staffId, required String name, required StaffRole role, String? newPin, required StaffUser actor}) async {
    final db = await database;
    await db.transaction((txn) async {
      final map = <String, dynamic>{'name': name.trim(), 'role': role.name};
      if (newPin != null && newPin.trim().length >= 4) map['pin_hash'] = AmanaMath.hashPin(newPin);
      await txn.update('staff_users', map, where: 'id = ?', whereArgs: [staffId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_STAFF', details: 'An gyara ma\'aikaci: $name (${role.label})', entityType: 'staff', entityId: '$staffId', operation: 'UPDATE', payload: {'id': staffId, 'name': name, 'role': role.name});
    });
  }

  Future<void> deleteStaff({required int staffId, required StaffUser actor}) async {
    if (staffId == actor.id) throw Exception('Ba za ka iya goge kanka ba!');
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('staff_users', where: 'id = ?', whereArgs: [staffId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'DELETE_STAFF', details: 'An goge ma\'aikaci #$staffId', entityType: 'staff', entityId: '$staffId', operation: 'DELETE', payload: {'id': staffId});
    });
  }

  Future<void> toggleStaffActive(int staffId, bool active, StaffUser actor) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('staff_users', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [staffId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'TOGGLE_STAFF', details: 'An ${active ? "kunna" : "kashe"} ma\'aikaci #$staffId', entityType: 'staff', entityId: '$staffId', operation: 'UPDATE', payload: {'id': staffId, 'active': active});
    });
  }

  Future<List<Product>> getProducts({String query = ''}) async {
    final db = await database;
    final q = query.trim();
    final rows = q.isEmpty ? await db.query('products', orderBy: 'name ASC') : await db.query('products', where: 'name LIKE ? OR sku LIKE ?', whereArgs: ['%$q%', '%$q%'], orderBy: 'name ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<List<Product>> getLowStockProducts() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT * FROM products WHERE stock_qty <= reorder_level ORDER BY stock_qty ASC');
    return rows.map(Product.fromMap).toList();
  }

  Future<void> saveProduct(Product product, StaffUser actor) async {
    final db = await database;
    await db.transaction((txn) async {
      final now = _now();
      if (product.id == null) {
        final id = await txn.insert('products', {'sku': product.sku, 'name': product.name, 'unit': product.unit, 'stock_qty': product.stockQty, 'wac_cost': product.wacCost, 'sell_price': product.sellPrice, 'min_sell_price': product.minSellPrice, 'reorder_level': product.reorderLevel, 'updated_at': now});
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'ADD_PRODUCT', details: 'Sabon kaya: ${product.name}', entityType: 'product', entityId: '$id', operation: 'INSERT', payload: product.toMap()..['id'] = id);
      } else {
        await txn.update('products', {'sku': product.sku, 'name': product.name, 'unit': product.unit, 'stock_qty': product.stockQty, 'wac_cost': product.wacCost, 'sell_price': product.sellPrice, 'min_sell_price': product.minSellPrice, 'reorder_level': product.reorderLevel, 'updated_at': now}, where: 'id = ?', whereArgs: [product.id]);
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_PRODUCT', details: 'An gyara ${product.name}', entityType: 'product', entityId: '${product.id}', operation: 'UPDATE', payload: product.toMap());
      }
    });
  }

  Future<void> deleteProduct({required int productId, required StaffUser actor}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('products', where: 'id = ?', whereArgs: [productId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'DELETE_PRODUCT', details: 'An goge kaya #$productId', entityType: 'product', entityId: '$productId', operation: 'DELETE', payload: {'id': productId});
    });
  }

  Future<List<Customer>> getCustomers({String query = ''}) async {
    final db = await database;
    final q = query.trim();
    final rows = q.isEmpty ? await db.query('customers', orderBy: 'balance_due DESC, name ASC') : await db.query('customers', where: 'name LIKE ? OR phone LIKE ?', whereArgs: ['%$q%', '%$q%'], orderBy: 'balance_due DESC, name ASC');
    return rows.map(Customer.fromMap).toList();
  }

  Future<int> saveCustomer(Customer c, StaffUser actor) async {
    final db = await database;
    int id = c.id ?? 0;
    await db.transaction((txn) async {
      if (c.id == null) {
        id = await txn.insert('customers', {'name': c.name.trim(), 'phone': c.phone.trim(), 'address': c.address.trim(), 'balance_due': c.balanceDue, 'created_at': _now()});
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'ADD_CUSTOMER', details: 'Sabon kwastoma: ${c.name}', entityType: 'customer', entityId: '$id', operation: 'INSERT', payload: c.toMap()..['id'] = id);
      } else {
        await txn.update('customers', {'name': c.name.trim(), 'phone': c.phone.trim(), 'address': c.address.trim(), 'balance_due': c.balanceDue}, where: 'id = ?', whereArgs: [c.id]);
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_CUSTOMER', details: 'An gyara kwastoma: ${c.name}', entityType: 'customer', entityId: '${c.id}', operation: 'UPDATE', payload: c.toMap());
      }
    });
    return id;
  }

  Future<void> deleteCustomer({required int customerId, required StaffUser actor}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('customers', where: 'id = ?', whereArgs: [customerId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'DELETE_CUSTOMER', details: 'An goge kwastoma #$customerId', entityType: 'customer', entityId: '$customerId', operation: 'DELETE', payload: {'id': customerId});
    });
  }

  Future<void> recordDebtPayment({required int customerId, required double amount, required String method, required String note, required StaffUser actor}) async {
    if (amount <= 0) throw Exception('Kuɗin dole su fi 0');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('customers', where: 'id = ?', whereArgs: [customerId]);
      if (rows.isEmpty) throw Exception('Ba a sami kwastoma ba');
      final cust = Customer.fromMap(rows.first);
      final nextBal = (cust.balanceDue - amount) < 0 ? 0.0 : (cust.balanceDue - amount);
      await txn.update('customers', {'balance_due': nextBal}, where: 'id = ?', whereArgs: [customerId]);
      final payId = await txn.insert('debt_payments', {'customer_id': customerId, 'customer_name': cust.name, 'amount': amount, 'method': method, 'note': note, 'staff_name': actor.name, 'created_at': _now()});
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'DEBT_PAYMENT', details: '${cust.name} ya biya bashi: $amount', entityType: 'debt_payment', entityId: '$payId', operation: 'INSERT', payload: {'customer_id': customerId, 'amount': amount});
    });
  }

  Future<List<DebtPaymentRecord>> getDebtPayments() async => (await (await database).query('debt_payments', orderBy: 'id DESC', limit: 150)).map(DebtPaymentRecord.fromMap).toList();

  Future<List<Supplier>> getSuppliers({String query = ''}) async {
    final db = await database;
    final q = query.trim();
    final rows = q.isEmpty ? await db.query('suppliers', orderBy: 'balance_owed DESC, name ASC') : await db.query('suppliers', where: 'name LIKE ? OR phone LIKE ?', whereArgs: ['%$q%', '%$q%'], orderBy: 'balance_owed DESC, name ASC');
    return rows.map(Supplier.fromMap).toList();
  }

  Future<int> saveSupplier(Supplier s, StaffUser actor) async {
    final db = await database;
    int id = s.id ?? 0;
    await db.transaction((txn) async {
      if (s.id == null) {
        id = await txn.insert('suppliers', {'name': s.name.trim(), 'phone': s.phone.trim(), 'address': s.address.trim(), 'balance_owed': s.balanceOwed, 'created_at': _now()});
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'ADD_SUPPLIER', details: 'Sabon Supplier: ${s.name}', entityType: 'supplier', entityId: '$id', operation: 'INSERT', payload: s.toMap()..['id'] = id);
      } else {
        await txn.update('suppliers', {'name': s.name.trim(), 'phone': s.phone.trim(), 'address': s.address.trim(), 'balance_owed': s.balanceOwed}, where: 'id = ?', whereArgs: [s.id]);
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_SUPPLIER', details: 'An gyara Supplier: ${s.name}', entityType: 'supplier', entityId: '${s.id}', operation: 'UPDATE', payload: s.toMap());
      }
    });
    return id;
  }

  Future<void> deleteSupplier({required int supplierId, required StaffUser actor}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('suppliers', where: 'id = ?', whereArgs: [supplierId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'DELETE_SUPPLIER', details: 'An goge Supplier #$supplierId', entityType: 'supplier', entityId: '$supplierId', operation: 'DELETE', payload: {'id': supplierId});
    });
  }

  Future<void> paySupplier({required int supplierId, required double amount, String method = 'Cash', String note = '', required StaffUser actor}) async {
    if (amount <= 0) throw Exception('Kuɗin dole su fi 0');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('suppliers', where: 'id = ?', whereArgs: [supplierId]);
      if (rows.isEmpty) throw Exception('Ba a sami supplier ba');
      final sup = Supplier.fromMap(rows.first);
      final next = (sup.balanceOwed - amount) < 0 ? 0.0 : (sup.balanceOwed - amount);
      await txn.update('suppliers', {'balance_owed': next}, where: 'id = ?', whereArgs: [supplierId]);
      final payId = await txn.insert('supplier_payments', {'supplier_id': supplierId, 'supplier_name': sup.name, 'amount': amount, 'method': method, 'note': note, 'staff_name': actor.name, 'created_at': _now()});
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'PAY_SUPPLIER', details: 'An biya ${sup.name}: $amount', entityType: 'supplier_payment', entityId: '$payId', operation: 'PAYMENT', payload: {'supplier_id': supplierId, 'amount': amount});
    });
  }

  Future<List<SupplierPaymentRecord>> getSupplierPayments() async => (await (await database).query('supplier_payments', orderBy: 'id DESC', limit: 150)).map(SupplierPaymentRecord.fromMap).toList();

  Future<List<PurchaseOrderRecord>> getPurchaseOrders({String query = '', DateTime? from, DateTime? to}) async {
    final db = await database;
    final where = <String>[];
    final args = <Object>[];
    final q = query.trim();
    if (q.isNotEmpty) {
      final like = '%$q%';
      where.add('(po_number LIKE ? OR supplier_name LIKE ? OR created_at LIKE ? OR id IN (SELECT po_id FROM purchase_order_items WHERE product_name LIKE ?))');
      args.addAll([like, like, like, like]);
    }
    if (from != null) { where.add('created_at >= ?'); args.add(from.toIso8601String()); }
    if (to != null) { where.add('created_at <= ?'); args.add(to.toIso8601String()); }
    final sql = 'SELECT * FROM purchase_orders${where.isEmpty ? "" : " WHERE ${where.join(" AND ")}"} ORDER BY id DESC LIMIT 300';
    return (await db.rawQuery(sql, args)).map(PurchaseOrderRecord.fromMap).toList();
  }

  Future<List<PurchaseOrderItemRecord>> getPurchaseOrderItems(int poId) async =>
      (await (await database).query('purchase_order_items', where: 'po_id = ?', whereArgs: [poId])).map(PurchaseOrderItemRecord.fromMap).toList();

  Future<({PurchaseOrderRecord po, List<PurchaseOrderItemRecord> items})> createPurchaseOrder({
    Supplier? supplier,
    String? supplierName,
    required List<CartLine> items,
    required double amountPaid,
    required bool receiveNow,
    DateTime? purchaseDate,
    String? invoiceNo,
    required StaffUser actor,
  }) async {
    if (items.isEmpty) throw Exception('Saka aƙalla kaya guda ɗaya a Saye');
    final db = await database;
    late PurchaseOrderRecord createdPo;
    final createdItems = <PurchaseOrderItemRecord>[];
    await db.transaction((txn) async {
      final when = (purchaseDate ?? DateTime.now()).toIso8601String();
      final totalAmount = items.fold<double>(0, (s, l) => s + (l.qty * l.unitCost));
      final seq = await _peekNextSeq(txn, isSale: false);
      final poNumber = (invoiceNo != null && invoiceNo.trim().isNotEmpty) ? invoiceNo.trim() : 'PINV-${seq.toString().padLeft(4, '0')}';

      int supId = supplier?.id ?? 0;
      String supName = supplier?.name ?? (supplierName?.trim().isNotEmpty == true ? supplierName!.trim() : '');
      double oldBal = supplier?.balanceOwed ?? 0.0;
      if (supName.isEmpty) throw Exception('Dole ne a shigar da sunan Supplier!');
      if (supId == 0) {
        final existingSup = await txn.query('suppliers', where: 'LOWER(name) = ?', whereArgs: [supName.toLowerCase()], limit: 1);
        if (existingSup.isNotEmpty) {
          supId = existingSup.first['id'] as int;
          supName = existingSup.first['name'] as String;
          oldBal = (existingSup.first['balance_owed'] as num?)?.toDouble() ?? 0.0;
        } else {
          supId = await txn.insert('suppliers', {'name': supName, 'phone': '', 'address': '', 'balance_owed': 0.0, 'created_at': when});
        }
      } else {
        final sRows = await txn.query('suppliers', where: 'id = ?', whereArgs: [supId]);
        if (sRows.isNotEmpty) oldBal = (sRows.first['balance_owed'] as num?)?.toDouble() ?? 0.0;
      }

      final poId = await txn.insert('purchase_orders', {'po_number': poNumber, 'supplier_id': supId, 'supplier_name': supName, 'status': receiveNow ? 'received' : 'pending', 'total_amount': totalAmount, 'old_balance': oldBal, 'amount_paid': amountPaid, 'created_at': when, 'received_at': receiveNow ? when : null});
      await txn.insert('app_settings', {'key': 'next_purchase_inv', 'value': '${seq + 1}'}, conflictAlgorithm: ConflictAlgorithm.replace);

      for (final item in items) {
        int prodId = item.product.id ?? 0;
        if (prodId == 0) {
          final existingProd = await txn.query('products', where: 'LOWER(name) = ?', whereArgs: [item.product.name.trim().toLowerCase()], limit: 1);
          if (existingProd.isNotEmpty) {
            prodId = existingProd.first['id'] as int;
          } else {
            prodId = await txn.insert('products', {'sku': 'SKU-${DateTime.now().millisecondsSinceEpoch % 100000}', 'name': item.product.name.trim(), 'unit': 'pcs', 'stock_qty': 0.0, 'wac_cost': item.unitCost, 'sell_price': item.unitPrice > 0 ? item.unitPrice : item.unitCost, 'min_sell_price': 0.0, 'reorder_level': 5.0, 'updated_at': when});
          }
        }
        final m = {'po_id': poId, 'product_id': prodId, 'product_name': item.product.name.trim(), 'qty': item.qty, 'unit_cost': item.unitCost};
        final itemId = await txn.insert('purchase_order_items', m);
        createdItems.add(PurchaseOrderItemRecord.fromMap({...m, 'id': itemId}));
      }

      if (receiveNow) {
        await _applyPoReceiptTxn(txn, poId, supId, totalAmount, oldBal, amountPaid, when, actor);
      } else {
        await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'CREATE_PO', details: 'An buɗe $poNumber ($supName)', entityType: 'purchase_order', entityId: '$poId', operation: 'INSERT', payload: {'po_number': poNumber, 'total': totalAmount});
      }
      createdPo = PurchaseOrderRecord(id: poId, poNumber: poNumber, supplierId: supId, supplierName: supName, status: receiveNow ? 'received' : 'pending', totalAmount: totalAmount, oldBalance: oldBal, amountPaid: amountPaid, createdAt: when);
    });
    return (po: createdPo, items: createdItems);
  }

  Future<void> receivePurchaseOrder(int poId, StaffUser actor) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('purchase_orders', where: 'id = ?', whereArgs: [poId]);
      if (rows.isEmpty) throw Exception('Ba a sami PO ba');
      final po = PurchaseOrderRecord.fromMap(rows.first);
      if (po.status == 'received') throw Exception('An riga an karɓi PO ɗin');
      final now = _now();
      await txn.update('purchase_orders', {'status': 'received', 'received_at': now}, where: 'id = ?', whereArgs: [poId]);
      await _applyPoReceiptTxn(txn, poId, po.supplierId, po.totalAmount, po.oldBalance, po.amountPaid, now, actor);
    });
  }

  Future<void> _applyPoReceiptTxn(Transaction txn, int poId, int supplierId, double totalAmount, double oldBal, double amountPaid, String when, StaffUser actor) async {
    for (final row in await txn.query('purchase_order_items', where: 'po_id = ?', whereArgs: [poId])) {
      final prodId = row['product_id'] as int;
      final qty = (row['qty'] as num).toDouble();
      final cost = (row['unit_cost'] as num).toDouble();
      if (prodId <= 0) continue;
      final pRows = await txn.query('products', where: 'id = ?', whereArgs: [prodId]);
      if (pRows.isNotEmpty) {
        final prod = Product.fromMap(pRows.first);
        final newWac = AmanaMath.computeWac(currentQty: prod.stockQty, currentWac: prod.wacCost, addedQty: qty, unitCost: cost);
        await txn.update('products', {'stock_qty': prod.stockQty + qty, 'wac_cost': newWac, 'updated_at': when}, where: 'id = ?', whereArgs: [prodId]);
      }
    }
    if (supplierId > 0) {
      final rem = totalAmount + oldBal - amountPaid;
      await txn.update('suppliers', {'balance_owed': rem < 0 ? 0.0 : rem}, where: 'id = ?', whereArgs: [supplierId]);
    }
    await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'RECEIVE_PO', details: 'An karɓi Purchase #$poId', entityType: 'purchase_order', entityId: '$poId', operation: 'RECEIVE', payload: {'po_id': poId, 'total': totalAmount});
  }

  Future<void> _reversePoTxn(Transaction txn, int poId) async {
    final rows = await txn.query('purchase_orders', where: 'id = ?', whereArgs: [poId]);
    if (rows.isEmpty) return;
    final po = PurchaseOrderRecord.fromMap(rows.first);
    if (po.status == 'received') {
      for (final row in await txn.query('purchase_order_items', where: 'po_id = ?', whereArgs: [poId])) {
        final pid = row['product_id'] as int;
        final qty = (row['qty'] as num).toDouble();
        if (pid > 0) await txn.rawUpdate('UPDATE products SET stock_qty = stock_qty - ?, updated_at = ? WHERE id = ?', [qty, _now(), pid]);
      }
      if (po.supplierId > 0) {
        final rem = po.totalAmount + po.oldBalance - po.amountPaid;
        final appliedDelta = (rem < 0 ? 0.0 : rem) - po.oldBalance;
        await txn.rawUpdate('UPDATE suppliers SET balance_owed = MAX(0, balance_owed - ?) WHERE id = ?', [appliedDelta, po.supplierId]);
      }
    }
  }

  Future<void> deletePurchaseOrder({required int poId, required StaffUser adminApprover}) async {
    if (adminApprover.role != StaffRole.admin) throw Exception('Admin kaɗai zai iya goge Purchase!');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('purchase_orders', where: 'id = ?', whereArgs: [poId]);
      if (rows.isEmpty) throw Exception('Ba a sami Purchase ba');
      final po = PurchaseOrderRecord.fromMap(rows.first);
      await _reversePoTxn(txn, poId);
      await txn.delete('purchase_order_items', where: 'po_id = ?', whereArgs: [poId]);
      await txn.delete('purchase_orders', where: 'id = ?', whereArgs: [poId]);
      await _logAndQueue(txn, actorName: adminApprover.name, actorRole: adminApprover.role.label, action: 'DELETE_PO', details: 'An goge Purchase ${po.poNumber}', entityType: 'purchase_order', entityId: '$poId', operation: 'DELETE', payload: {'po_id': poId});
    });
  }

  Future<({PurchaseOrderRecord po, List<PurchaseOrderItemRecord> items})> updatePurchaseOrder({
    required int poId,
    required String supplierName,
    required List<CartLine> items,
    required double amountPaid,
    required bool receiveNow,
    required DateTime purchaseDate,
    required String invoiceNo,
    required StaffUser actor,
  }) async {
    if (items.isEmpty) throw Exception('Saka aƙalla kaya guda ɗaya');
    final db = await database;
    late PurchaseOrderRecord updatedPo;
    final updatedItems = <PurchaseOrderItemRecord>[];
    await db.transaction((txn) async {
      await _reversePoTxn(txn, poId);
      await txn.delete('purchase_order_items', where: 'po_id = ?', whereArgs: [poId]);

      final when = purchaseDate.toIso8601String();
      final totalAmount = items.fold<double>(0, (s, l) => s + (l.qty * l.unitCost));
      final poNumber = invoiceNo.trim().isNotEmpty ? invoiceNo.trim() : 'PINV-$poId';
      final sName = supplierName.trim();
      int supId = 0;
      double oldBal = 0.0;
      if (sName.isNotEmpty) {
        final ex = await txn.query('suppliers', where: 'LOWER(name) = ?', whereArgs: [sName.toLowerCase()], limit: 1);
        if (ex.isNotEmpty) {
          supId = ex.first['id'] as int;
          oldBal = (ex.first['balance_owed'] as num?)?.toDouble() ?? 0.0;
        } else {
          supId = await txn.insert('suppliers', {'name': sName, 'phone': '', 'address': '', 'balance_owed': 0.0, 'created_at': when});
        }
      }

      await txn.update('purchase_orders', {'po_number': poNumber, 'supplier_id': supId, 'supplier_name': sName, 'status': receiveNow ? 'received' : 'pending', 'total_amount': totalAmount, 'old_balance': oldBal, 'amount_paid': amountPaid, 'created_at': when, 'received_at': receiveNow ? when : null}, where: 'id = ?', whereArgs: [poId]);

      for (final item in items) {
        int prodId = item.product.id ?? 0;
        if (prodId == 0) {
          final exProd = await txn.query('products', where: 'LOWER(name) = ?', whereArgs: [item.product.name.trim().toLowerCase()], limit: 1);
          if (exProd.isNotEmpty) prodId = exProd.first['id'] as int;
        }
        final m = {'po_id': poId, 'product_id': prodId, 'product_name': item.product.name.trim(), 'qty': item.qty, 'unit_cost': item.unitCost};
        final itemId = await txn.insert('purchase_order_items', m);
        updatedItems.add(PurchaseOrderItemRecord.fromMap({...m, 'id': itemId}));
      }
      if (receiveNow) await _applyPoReceiptTxn(txn, poId, supId, totalAmount, oldBal, amountPaid, when, actor);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_PO', details: 'An gyara Purchase $poNumber', entityType: 'purchase_order', entityId: '$poId', operation: 'UPDATE', payload: {'po_id': poId, 'total': totalAmount});
      updatedPo = PurchaseOrderRecord(id: poId, poNumber: poNumber, supplierId: supId, supplierName: sName, status: receiveNow ? 'received' : 'pending', totalAmount: totalAmount, oldBalance: oldBal, amountPaid: amountPaid, createdAt: when);
    });
    return (po: updatedPo, items: updatedItems);
  }

  Future<({SaleRecord sale, List<SaleItemRecord> items})> checkoutSale({
    required List<CartLine> cart,
    required double discount,
    required double amountPaid,
    required String paymentMethod,
    Customer? customer,
    String? clientName,
    DateTime? saleDate,
    String? invoiceNo,
    bool allowOversell = false,
    required StaffUser actor,
  }) async {
    if (cart.isEmpty) throw Exception('Kwandon sayarwa babu komai');
    final db = await database;
    late SaleRecord createdSale;
    final createdItems = <SaleItemRecord>[];
    await db.transaction((txn) async {
      final when = (saleDate ?? DateTime.now()).toIso8601String();
      double subtotal = 0, totalCost = 0;

      for (final line in cart) {
        final prodId = line.product.id ?? 0;
        if (prodId > 0) {
          final pRows = await txn.query('products', where: 'id = ?', whereArgs: [prodId]);
          if (pRows.isEmpty) throw Exception('Ba a sami ${line.product.name} ba');
          final latest = Product.fromMap(pRows.first);
          if (!allowOversell && latest.stockQty < line.qty) {
            throw Exception('Kayan "${latest.name}" sun gaza! Akwai ${latest.stockQty} kawai.');
          }
          totalCost += line.qty * latest.wacCost;
        }
        subtotal += line.qty * line.unitPrice;
      }

      final total = (subtotal - discount) < 0 ? 0.0 : (subtotal - discount);
      final paid = amountPaid;

      int? custId = customer?.id;
      String custName = customer?.name ?? (clientName?.trim().isNotEmpty == true ? clientName!.trim() : '');
      double oldBal = customer?.balanceDue ?? 0.0;
      if (custName.isEmpty) throw Exception('Dole ne a shigar da sunan Client!');
      if (custId == null) {
        final existingCust = await txn.query('customers', where: 'LOWER(name) = ?', whereArgs: [custName.toLowerCase()], limit: 1);
        if (existingCust.isNotEmpty) {
          custId = existingCust.first['id'] as int;
          custName = existingCust.first['name'] as String;
          oldBal = (existingCust.first['balance_due'] as num?)?.toDouble() ?? 0.0;
        }
      } else {
        final cRows = await txn.query('customers', where: 'id = ?', whereArgs: [custId]);
        if (cRows.isNotEmpty) oldBal = (cRows.first['balance_due'] as num?)?.toDouble() ?? 0.0;
      }

      final remBalance = (total + oldBal) - paid;
      if (custId == null && remBalance > 0.001) {
        custId = await txn.insert('customers', {'name': custName, 'phone': '', 'address': '', 'balance_due': 0.0, 'created_at': when});
      }

      final seq = await _peekNextSeq(txn, isSale: true);
      final receiptNo = (invoiceNo != null && invoiceNo.trim().isNotEmpty) ? invoiceNo.trim() : 'INV-${seq.toString().padLeft(4, '0')}';
      final saleId = await txn.insert('sales', {'receipt_no': receiptNo, 'customer_id': custId, 'customer_name': custName, 'staff_id': actor.id, 'staff_name': actor.name, 'payment_method': paymentMethod, 'subtotal': subtotal, 'discount': discount, 'total': total, 'old_balance': oldBal, 'amount_paid': paid, 'balance_added': remBalance, 'total_cost': totalCost, 'status': 'completed', 'refunded_by': null, 'created_at': when});
      await txn.insert('app_settings', {'key': 'next_sale_inv', 'value': '${seq + 1}'}, conflictAlgorithm: ConflictAlgorithm.replace);

      for (final line in cart) {
        final prodId = line.product.id ?? 0;
        double unitCost = 0;
        String prodName = line.product.name.trim();
        bool isNoStock = line.preSale;
        if (prodId > 0) {
          final latest = Product.fromMap((await txn.query('products', where: 'id = ?', whereArgs: [prodId])).first);
          if (latest.stockQty < line.qty) isNoStock = true;
          await txn.update('products', {'stock_qty': latest.stockQty - line.qty, 'updated_at': when}, where: 'id = ?', whereArgs: [latest.id]);
          unitCost = latest.wacCost;
          prodName = isNoStock ? '${latest.name} [NO STOCK]' : latest.name;
        } else if (isNoStock) {
          prodName = '$prodName [NO STOCK]';
        }
        final m = {'sale_id': saleId, 'product_id': prodId, 'product_name': prodName, 'qty': line.qty, 'unit_price': line.unitPrice, 'unit_cost': unitCost};
        final itemId = await txn.insert('sale_items', m);
        createdItems.add(SaleItemRecord.fromMap({...m, 'id': itemId}));
      }

      if (custId != null) {
        await txn.update('customers', {'balance_due': remBalance < 0 ? 0.0 : remBalance}, where: 'id = ?', whereArgs: [custId]);
      }

      createdSale = SaleRecord(id: saleId, receiptNo: receiptNo, customerId: custId, customerName: custName, staffId: actor.id, staffName: actor.name, paymentMethod: paymentMethod, subtotal: subtotal, discount: discount, total: total, oldBalance: oldBal, amountPaid: paid, balanceAdded: remBalance, totalCost: totalCost, status: 'completed', createdAt: when);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: allowOversell ? 'PRE_SALE' : 'SALE', details: 'Ciniki $receiptNo ($custName): $total', entityType: 'sale', entityId: '$saleId', operation: 'INSERT', payload: {'receipt_no': receiptNo, 'total': total});
    });
    return (sale: createdSale, items: createdItems);
  }

  Future<void> _reverseSaleTxn(Transaction txn, int saleId) async {
    final rows = await txn.query('sales', where: 'id = ?', whereArgs: [saleId]);
    if (rows.isEmpty) return;
    final sale = SaleRecord.fromMap(rows.first);
    if (sale.status == 'completed') {
      for (final row in await txn.query('sale_items', where: 'sale_id = ?', whereArgs: [saleId])) {
        final pid = row['product_id'] as int;
        if (pid > 0) await txn.rawUpdate('UPDATE products SET stock_qty = stock_qty + ?, updated_at = ? WHERE id = ?', [(row['qty'] as num).toDouble(), _now(), pid]);
      }
      if (sale.customerId != null) {
        final appliedDelta = (sale.balanceAdded < 0 ? 0.0 : sale.balanceAdded) - sale.oldBalance;
        await txn.rawUpdate('UPDATE customers SET balance_due = MAX(0, balance_due - ?) WHERE id = ?', [appliedDelta, sale.customerId]);
      }
    }
  }

  Future<void> deleteSale({required int saleId, required StaffUser adminApprover}) async {
    if (adminApprover.role != StaffRole.admin) throw Exception('Admin kaɗai zai iya goge ciniki!');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('sales', where: 'id = ?', whereArgs: [saleId]);
      if (rows.isEmpty) throw Exception('Ba a sami cinikin ba');
      final sale = SaleRecord.fromMap(rows.first);
      await _reverseSaleTxn(txn, saleId);
      await txn.delete('sale_items', where: 'sale_id = ?', whereArgs: [saleId]);
      await txn.delete('sales', where: 'id = ?', whereArgs: [saleId]);
      await _logAndQueue(txn, actorName: adminApprover.name, actorRole: adminApprover.role.label, action: 'DELETE_SALE', details: 'Admin ya goge ${sale.receiptNo}', entityType: 'sale', entityId: '$saleId', operation: 'DELETE', payload: {'sale_id': saleId});
    });
  }

  Future<({SaleRecord sale, List<SaleItemRecord> items})> updateSale({
    required int saleId,
    required String clientName,
    required List<CartLine> cart,
    required double discount,
    required double amountPaid,
    required String paymentMethod,
    required DateTime saleDate,
    required String invoiceNo,
    bool allowOversell = true,
    required StaffUser actor,
  }) async {
    if (cart.isEmpty) throw Exception('Saka aƙalla kaya guda ɗaya');
    final db = await database;
    late SaleRecord updatedSale;
    final updatedItems = <SaleItemRecord>[];
    await db.transaction((txn) async {
      await _reverseSaleTxn(txn, saleId);
      await txn.delete('sale_items', where: 'sale_id = ?', whereArgs: [saleId]);

      final when = saleDate.toIso8601String();
      double subtotal = 0, totalCost = 0;
      for (final line in cart) {
        final pid = line.product.id ?? 0;
        if (pid > 0) {
          final pRows = await txn.query('products', where: 'id = ?', whereArgs: [pid]);
          if (pRows.isNotEmpty) {
            final latest = Product.fromMap(pRows.first);
            if (!allowOversell && latest.stockQty < line.qty) throw Exception('Kayan "${latest.name}" sun gaza!');
            totalCost += line.qty * latest.wacCost;
          }
        }
        subtotal += line.qty * line.unitPrice;
      }

      final total = (subtotal - discount) < 0 ? 0.0 : (subtotal - discount);
      final paid = amountPaid;
      final cName = clientName.trim();
      int? custId;
      double oldBal = 0.0;
      final exCust = await txn.query('customers', where: 'LOWER(name) = ?', whereArgs: [cName.toLowerCase()], limit: 1);
      if (exCust.isNotEmpty) {
        custId = exCust.first['id'] as int;
        oldBal = (exCust.first['balance_due'] as num?)?.toDouble() ?? 0.0;
      }
      final remBalance = (total + oldBal) - paid;
      if (custId == null && remBalance > 0.001) {
        custId = await txn.insert('customers', {'name': cName, 'phone': '', 'address': '', 'balance_due': 0.0, 'created_at': when});
      }

      final receiptNo = invoiceNo.trim().isNotEmpty ? invoiceNo.trim() : 'INV-$saleId';
      await txn.update('sales', {'receipt_no': receiptNo, 'customer_id': custId, 'customer_name': cName, 'payment_method': paymentMethod, 'subtotal': subtotal, 'discount': discount, 'total': total, 'old_balance': oldBal, 'amount_paid': paid, 'balance_added': remBalance, 'total_cost': totalCost, 'status': 'completed', 'created_at': when}, where: 'id = ?', whereArgs: [saleId]);

      for (final line in cart) {
        final pid = line.product.id ?? 0;
        double unitCost = 0;
        if (pid > 0) {
          final pRows = await txn.query('products', where: 'id = ?', whereArgs: [pid]);
          if (pRows.isNotEmpty) {
            final latest = Product.fromMap(pRows.first);
            await txn.update('products', {'stock_qty': latest.stockQty - line.qty, 'updated_at': when}, where: 'id = ?', whereArgs: [pid]);
            unitCost = latest.wacCost;
          }
        }
        final m = {'sale_id': saleId, 'product_id': pid, 'product_name': line.product.name.trim(), 'qty': line.qty, 'unit_price': line.unitPrice, 'unit_cost': unitCost};
        final itemId = await txn.insert('sale_items', m);
        updatedItems.add(SaleItemRecord.fromMap({...m, 'id': itemId}));
      }
      if (custId != null) await txn.update('customers', {'balance_due': remBalance < 0 ? 0.0 : remBalance}, where: 'id = ?', whereArgs: [custId]);
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'EDIT_SALE', details: 'An gyara ciniki $receiptNo', entityType: 'sale', entityId: '$saleId', operation: 'UPDATE', payload: {'sale_id': saleId, 'total': total});
      updatedSale = SaleRecord(id: saleId, receiptNo: receiptNo, customerId: custId, customerName: cName, staffId: actor.id, staffName: actor.name, paymentMethod: paymentMethod, subtotal: subtotal, discount: discount, total: total, oldBalance: oldBal, amountPaid: paid, balanceAdded: remBalance, totalCost: totalCost, status: 'completed', createdAt: when);
    });
    return (sale: updatedSale, items: updatedItems);
  }

  Future<List<SaleRecord>> getSales({String query = '', DateTime? from, DateTime? to}) async {
    final db = await database;
    final where = <String>[];
    final args = <Object>[];
    final q = query.trim();
    if (q.isNotEmpty) {
      final like = '%$q%';
      where.add('(receipt_no LIKE ? OR customer_name LIKE ? OR created_at LIKE ? OR id IN (SELECT sale_id FROM sale_items WHERE product_name LIKE ?))');
      args.addAll([like, like, like, like]);
    }
    if (from != null) { where.add('created_at >= ?'); args.add(from.toIso8601String()); }
    if (to != null) { where.add('created_at <= ?'); args.add(to.toIso8601String()); }
    final sql = 'SELECT * FROM sales${where.isEmpty ? "" : " WHERE ${where.join(" AND ")}"} ORDER BY id DESC LIMIT 300';
    return (await db.rawQuery(sql, args)).map(SaleRecord.fromMap).toList();
  }

  Future<List<SaleItemRecord>> getSaleItems(int saleId) async => (await (await database).query('sale_items', where: 'sale_id = ?', whereArgs: [saleId])).map(SaleItemRecord.fromMap).toList();
  Future<List<ExpenseRecord>> getExpenses() async => (await (await database).query('expenses', orderBy: 'id DESC', limit: 100)).map(ExpenseRecord.fromMap).toList();

  Future<void> addExpense({required String category, required String description, required double amount, required StaffUser actor}) async {
    if (amount <= 0) throw Exception('Kuɗin kashewa dole su fi 0');
    final db = await database;
    await db.transaction((txn) async {
      final id = await txn.insert('expenses', {'category': category, 'description': description.trim(), 'amount': amount, 'staff_name': actor.name, 'created_at': _now()});
      await _logAndQueue(txn, actorName: actor.name, actorRole: actor.role.label, action: 'ADD_EXPENSE', details: 'Kashe kuɗi ($category): $amount', entityType: 'expense', entityId: '$id', operation: 'INSERT', payload: {'category': category, 'amount': amount});
    });
  }

  Future<DashboardSummary> getDashboardSummary() async {
    final db = await database;
    final today = '${_todayPrefix()}%';
    final sRow = await db.rawQuery("SELECT COALESCE(SUM(total),0) AS s, COALESCE(SUM(total_cost),0) AS c FROM sales WHERE status='completed' AND created_at LIKE ?", [today]);
    final eRow = await db.rawQuery('SELECT COALESCE(SUM(amount),0) AS e FROM expenses WHERE created_at LIKE ?', [today]);
    final rRow = await db.rawQuery('SELECT COALESCE(SUM(balance_due),0) AS r FROM customers');
    final pRow = await db.rawQuery('SELECT COALESCE(SUM(balance_owed),0) AS p FROM suppliers');
    final lRow = await db.rawQuery('SELECT COUNT(*) AS cnt FROM products WHERE stock_qty <= reorder_level');
    final yRow = await db.rawQuery('SELECT COUNT(*) AS cnt FROM sync_outbox WHERE synced = 0');
    final tSales = (sRow.first['s'] as num).toDouble();
    final tCost = (sRow.first['c'] as num).toDouble();
    return DashboardSummary(todaySales: tSales, todayProfit: tSales - tCost, todayExpenses: (eRow.first['e'] as num).toDouble(), totalReceivables: (rRow.first['r'] as num).toDouble(), totalPayables: (pRow.first['p'] as num).toDouble(), lowStockCount: (lRow.first['cnt'] as num).toInt(), pendingSyncCount: (yRow.first['cnt'] as num).toInt());
  }

  Future<ProfitLossSummary> getProfitLoss({DateTime? from, DateTime? to}) async {
    final db = await database;
    final sCond = <String>["status='completed'"];
    final dCond = <String>[];
    final args = <Object>[];
    final dArgs = <Object>[];
    if (from != null) { sCond.add('created_at >= ?'); dCond.add('created_at >= ?'); args.add(from.toIso8601String()); dArgs.add(from.toIso8601String()); }
    if (to != null) { sCond.add('created_at <= ?'); dCond.add('created_at <= ?'); args.add(to.toIso8601String()); dArgs.add(to.toIso8601String()); }
    final dWhere = dCond.isEmpty ? '' : ' WHERE ${dCond.join(" AND ")}';
    final sRows = await db.rawQuery('SELECT COALESCE(SUM(total),0) AS s, COALESCE(SUM(total_cost),0) AS c FROM sales WHERE ${sCond.join(" AND ")}', args);
    final eRows = await db.rawQuery('SELECT COALESCE(SUM(amount),0) AS e FROM expenses$dWhere', dArgs);
    final pRows = await db.rawQuery('SELECT COALESCE(SUM(total_amount),0) AS p FROM purchase_orders$dWhere', dArgs);
    final sales = (sRows.first['s'] as num).toDouble();
    final cogs = (sRows.first['c'] as num).toDouble();
    final expenses = (eRows.first['e'] as num).toDouble();
    final purchases = (pRows.first['p'] as num).toDouble();
    final gross = sales - cogs;
    return ProfitLossSummary(sales: sales, cogs: cogs, expenses: expenses, purchases: purchases, grossProfit: gross, netProfit: gross - expenses);
  }

  Future<OpenCloseReport> getOpenCloseReport({DateTime? from, DateTime? to}) async {
    final db = await database;
    final fromIso = (from ?? DateTime(2000)).toIso8601String();
    final toIso = (to ?? DateTime(2099)).toIso8601String();
    final products = await getProducts();
    final itemRows = <OpenCloseItemRow>[];
    double totOpen = 0, totClose = 0;

    for (final prod in products) {
      final pid = prod.id ?? 0;
      if (pid <= 0) continue;
      final rInDur = await db.rawQuery("SELECT COALESCE(SUM(i.qty),0) AS q FROM purchase_order_items i JOIN purchase_orders p ON p.id=i.po_id WHERE i.product_id=? AND p.status='received' AND p.created_at >= ? AND p.created_at <= ?", [pid, fromIso, toIso]);
      final rOutDur = await db.rawQuery("SELECT COALESCE(SUM(i.qty),0) AS q FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE i.product_id=? AND s.status='completed' AND s.created_at >= ? AND s.created_at <= ?", [pid, fromIso, toIso]);
      final rInAfter = await db.rawQuery("SELECT COALESCE(SUM(i.qty),0) AS q FROM purchase_order_items i JOIN purchase_orders p ON p.id=i.po_id WHERE i.product_id=? AND p.status='received' AND p.created_at > ?", [pid, toIso]);
      final rOutAfter = await db.rawQuery("SELECT COALESCE(SUM(i.qty),0) AS q FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE i.product_id=? AND s.status='completed' AND s.created_at > ?", [pid, toIso]);

      final inDur = (rInDur.first['q'] as num).toDouble();
      final outDur = (rOutDur.first['q'] as num).toDouble();
      final inAfter = (rInAfter.first['q'] as num).toDouble();
      final outAfter = (rOutAfter.first['q'] as num).toDouble();

      final closeQty = prod.stockQty - inAfter + outAfter;
      final openQty = closeQty - inDur + outDur;
      final row = OpenCloseItemRow(name: prod.name, unit: prod.unit, openQty: openQty, inQty: inDur, outQty: outDur, closeQty: closeQty, price: prod.sellPrice);
      totOpen += row.openAmount;
      totClose += row.closeAmount;
      itemRows.add(row);
    }

    final sIn = ((await db.rawQuery("SELECT COALESCE(SUM(amount_paid),0) AS a FROM sales WHERE status='completed' AND created_at >= ? AND created_at <= ?", [fromIso, toIso])).first['a'] as num).toDouble();
    final dIn = ((await db.rawQuery("SELECT COALESCE(SUM(amount),0) AS a FROM debt_payments WHERE created_at >= ? AND created_at <= ?", [fromIso, toIso])).first['a'] as num).toDouble();
    final pOut = ((await db.rawQuery("SELECT COALESCE(SUM(amount_paid),0) AS a FROM purchase_orders WHERE created_at >= ? AND created_at <= ?", [fromIso, toIso])).first['a'] as num).toDouble();
    final spOut = ((await db.rawQuery("SELECT COALESCE(SUM(amount),0) AS a FROM supplier_payments WHERE created_at >= ? AND created_at <= ?", [fromIso, toIso])).first['a'] as num).toDouble();
    final eOut = ((await db.rawQuery("SELECT COALESCE(SUM(amount),0) AS a FROM expenses WHERE created_at >= ? AND created_at <= ?", [fromIso, toIso])).first['a'] as num).toDouble();

    return OpenCloseReport(items: itemRows, totalOpenAmount: totOpen, totalCloseAmount: totClose, salesIn: sIn, debtIn: dIn, purchaseOut: pOut + spOut, expenseOut: eOut);
  }

  Future<List<AuditLogRecord>> getAuditLogs() async => (await (await database).query('audit_logs', orderBy: 'id DESC', limit: 150)).map(AuditLogRecord.fromMap).toList();
  Future<List<SyncOutboxRecord>> getOutbox({bool onlyPending = false}) async {
    final db = await database;
    final rows = onlyPending ? await db.query('sync_outbox', where: 'synced = 0', orderBy: 'id ASC') : await db.query('sync_outbox', orderBy: 'id DESC', limit: 100);
    return rows.map(SyncOutboxRecord.fromMap).toList();
  }

  Future<String> exportOutboxJson() async {
    final pending = await getOutbox(onlyPending: true);
    final settings = await getShopSettings();
    return jsonEncode({'exported_at': _now(), 'shop_name': settings['shop_name'] ?? 'AMANA', 'events': pending.map((e) => {'id': e.id, 'entity_type': e.entityType, 'entity_id': e.entityId, 'operation': e.operation, 'payload': jsonDecode(e.payloadJson), 'created_at': e.createdAt}).toList()});
  }

  Future<void> markAllOutboxSynced() async {
    final db = await database;
    await db.update('sync_outbox', {'synced': 1}, where: 'synced = 0');
  }

  Future<int> runCloudSync(StaffUser actor) async {
    final db = await database;
    final settings = await getShopSettings();
    final syncUrl = (settings['sync_url'] ?? '').trim();
    final pending = await getOutbox(onlyPending: true);
    if (pending.isEmpty) return 0;
    if (syncUrl.isEmpty) throw Exception('Ba a saka Sync Server URL ba.');
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse(syncUrl));
      req.headers.contentType = ContentType.json;
      req.write(await exportOutboxJson());
      final res = await req.close();
      if (res.statusCode < 200 || res.statusCode >= 300) throw Exception('HTTP ${res.statusCode}');
      await db.transaction((txn) async {
        for (final item in pending) {
          await txn.update('sync_outbox', {'synced': 1}, where: 'id = ?', whereArgs: [item.id]);
        }
      });
      return pending.length;
    } finally {
      client.close();
    }
  }

  static const _tables = ['staff_users', 'products', 'customers', 'suppliers', 'sales', 'sale_items', 'debt_payments', 'supplier_payments', 'purchase_orders', 'purchase_order_items', 'expenses', 'audit_logs', 'sync_outbox', 'app_settings'];

  Future<String> exportBackupJson() async {
    final db = await database;
    final data = <String, dynamic>{'app': 'AMANA_BUSINESS_MANAGER', 'version': 3, 'exported_at': _now()};
    for (final t in _tables) {
      data[t] = await db.query(t);
    }
    return jsonEncode(data);
  }

  Future<File> saveLocalBackupFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final bDir = Directory(p.join(dir.path, 'amana_backups'));
    if (!await bDir.exists()) await bDir.create(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
    return File(p.join(bDir.path, 'amana_backup_$stamp.json')).writeAsString(await exportBackupJson());
  }

  Future<List<File>> listLocalBackups() async {
    final dir = await getApplicationDocumentsDirectory();
    final bDir = Directory(p.join(dir.path, 'amana_backups'));
    if (!await bDir.exists()) return [];
    final files = bDir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<void> restoreBackupJson(String jsonStr) async {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic> || decoded['app'] != 'AMANA_BUSINESS_MANAGER') throw Exception('Wannan ba sahihin Backup ba ne!');
    final db = await database;
    await db.transaction((txn) async {
      for (final t in _tables) {
        await txn.delete(t);
        final rows = decoded[t];
        if (rows is List) {
          for (final r in rows) {
            if (r is Map<String, dynamic>) await txn.insert(t, r);
          }
        }
      }
    });
  }
}

enum ReceiptPaper { a4, a5, thermal80, thermal58 }
enum InvoiceStyle { classic, modern, compact }

class ReceiptService {
  static String _money(double v) => v < 0 ? '-NGN ${NumberFormat('#,##0.00').format(v.abs())}' : 'NGN ${NumberFormat('#,##0.00').format(v)}';
  static String _num(double v) => v < 0 ? '-${NumberFormat('#,##0.00').format(v.abs())}' : NumberFormat('#,##0.00').format(v);

  static pw.MemoryImage? _decodeLogo(Map<String, String> shop) {
    final b64 = (shop['shop_logo_b64'] ?? '').trim();
    if (b64.isEmpty) return null;
    try {
      return pw.MemoryImage(base64Decode(b64));
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _cell(String text, double size, {bool bold = false, pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(padding: const pw.EdgeInsets.all(4), child: pw.Text(text, textAlign: align, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)));
  }

  static PdfPageFormat _formatFor(ReceiptPaper paper, {bool landscape = false}) {
    final base = switch (paper) {
      ReceiptPaper.a4 => PdfPageFormat.a4,
      ReceiptPaper.a5 => PdfPageFormat.a5,
      ReceiptPaper.thermal80 => PdfPageFormat.roll80,
      ReceiptPaper.thermal58 => PdfPageFormat.roll57,
    };
    final isThermal = paper == ReceiptPaper.thermal80 || paper == ReceiptPaper.thermal58;
    return (landscape && !isThermal) ? base.landscape : base;
  }

  static pw.Widget _headerBlock(Map<String, String> shop, String docTitle, InvoiceStyle style, double baseSize, double titleSize, pw.MemoryImage? logo) {
    final name = shop['shop_name'] ?? 'AMANA BUSINESS MANAGER';
    final addr = shop['shop_address'] ?? '';
    final phone = shop['shop_phone'] ?? '';
    if (style == InvoiceStyle.modern) {
      return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        color: PdfColor.fromInt(0xFF0D6E4F),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          if (logo != null) pw.Container(width: 40, height: 40, margin: const pw.EdgeInsets.only(right: 8), child: pw.Image(logo, fit: pw.BoxFit.contain)),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(name, style: pw.TextStyle(fontSize: titleSize - 1, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            if (addr.isNotEmpty) pw.Text(addr, style: pw.TextStyle(fontSize: baseSize - 1, color: PdfColors.white)),
            if (phone.isNotEmpty) pw.Text('Tel: $phone', style: pw.TextStyle(fontSize: baseSize - 1, color: PdfColors.white)),
          ])),
          pw.Text(docTitle, style: pw.TextStyle(fontSize: baseSize + 1, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
        ]),
      );
    }
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
      if (logo != null) pw.Container(width: 46, height: 46, margin: const pw.EdgeInsets.only(bottom: 4), child: pw.Image(logo, fit: pw.BoxFit.contain)),
      pw.Text(name, style: pw.TextStyle(fontSize: titleSize, fontWeight: pw.FontWeight.bold)),
      if (addr.isNotEmpty && style != InvoiceStyle.compact) pw.Text(addr, style: pw.TextStyle(fontSize: baseSize - 1)),
      if (phone.isNotEmpty) pw.Text('Tel: $phone', style: pw.TextStyle(fontSize: baseSize - 1)),
      pw.SizedBox(height: 4),
      pw.Divider(thickness: 0.8),
      pw.Text(docTitle, style: pw.TextStyle(fontSize: baseSize + 1, fontWeight: pw.FontWeight.bold)),
    ]);
  }

  static Future<Uint8List> buildReceiptPdf({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required SaleRecord sale, required List<SaleItemRecord> items}) async {
    final doc = pw.Document();
    final isThermal = paper == ReceiptPaper.thermal80 || paper == ReceiptPaper.thermal58;
    final baseSize = paper == ReceiptPaper.thermal58 ? 7.5 : (isThermal ? 9.0 : 10.0);
    final titleSize = paper == ReceiptPaper.thermal58 ? 10.5 : (isThermal ? 12.5 : 17.0);
    final dateFmt = shop['date_format'] ?? 'dd/MM/yyyy HH:mm';
    final dateStr = formatAppIso(sale.createdAt, dateFmt);
    final logo = _decodeLogo(shop);
    final totQty = items.fold<double>(0, (s, i) => s + i.qty);

    doc.addPage(pw.Page(
      pageFormat: _formatFor(paper, landscape: landscape),
      margin: isThermal ? const pw.EdgeInsets.all(6) : const pw.EdgeInsets.all(22),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        _headerBlock(shop, 'SALES INVOICE', style, baseSize, titleSize, logo),
        pw.SizedBox(height: 6),
        pw.Text('Invoice: ${sale.receiptNo}  |  Date: $dateStr', style: pw.TextStyle(fontSize: baseSize, fontWeight: pw.FontWeight.bold)),
        pw.Text('Client: ${sale.customerName} (${sale.paymentMethod})  |  Cashier: ${sale.staffName}', style: pw.TextStyle(fontSize: baseSize)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
          columnWidths: const {0: pw.FlexColumnWidth(0.8), 1: pw.FlexColumnWidth(3.6), 2: pw.FlexColumnWidth(1.2), 3: pw.FlexColumnWidth(2.0), 4: pw.FlexColumnWidth(2.2)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: [_cell('S/N', baseSize - 0.5, bold: true, align: pw.TextAlign.center), _cell('Item', baseSize - 0.5, bold: true), _cell('Qty', baseSize - 0.5, bold: true, align: pw.TextAlign.center), _cell('Price', baseSize - 0.5, bold: true, align: pw.TextAlign.right), _cell('Total', baseSize - 0.5, bold: true, align: pw.TextAlign.right)]),
            ...items.asMap().entries.map((e) => pw.TableRow(children: [_cell('${e.key + 1}', baseSize - 0.5, align: pw.TextAlign.center), _cell(e.value.productName, baseSize - 0.5), _cell(fmtQty(e.value.qty), baseSize - 0.5, align: pw.TextAlign.center), _cell(_num(e.value.unitPrice), baseSize - 0.5, align: pw.TextAlign.right), _cell(_num(e.value.qty * e.value.unitPrice), baseSize - 0.5, align: pw.TextAlign.right)])),
          ],
        ),
        pw.SizedBox(height: 8),
        _row('Total Quantity', fmtQty(totQty), baseSize, false),
        if (sale.discount > 0) _row('Discount', '-${_money(sale.discount)}', baseSize, false),
        _row('Current Invoice Total', _money(sale.total), baseSize, false),
        if (sale.oldBalance > 0) _row('Old Balance', _money(sale.oldBalance), baseSize, false),
        _row('TOTAL PAYABLE', _money(sale.grandPayable), baseSize + 1, true),
        _row('Paid Amount', _money(sale.amountPaid), baseSize, false),
        _row('Remaining Balance', _money(sale.balanceAdded), baseSize, sale.balanceAdded != 0),
        pw.SizedBox(height: 10),
        pw.Center(child: pw.Text('Mun gode da kasuwanci!', style: pw.TextStyle(fontSize: baseSize))),
      ]),
    ));
    return doc.save();
  }

  static Future<Uint8List> buildPurchasePdf({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required PurchaseOrderRecord po, required List<PurchaseOrderItemRecord> items}) async {
    final doc = pw.Document();
    final isThermal = paper == ReceiptPaper.thermal80 || paper == ReceiptPaper.thermal58;
    final baseSize = paper == ReceiptPaper.thermal58 ? 7.5 : (isThermal ? 9.0 : 10.0);
    final titleSize = paper == ReceiptPaper.thermal58 ? 10.5 : (isThermal ? 12.5 : 17.0);
    final dateFmt = shop['date_format'] ?? 'dd/MM/yyyy HH:mm';
    final dateStr = formatAppIso(po.createdAt, dateFmt);
    final balance = po.grandPayable - po.amountPaid;
    final logo = _decodeLogo(shop);
    final totQty = items.fold<double>(0, (s, i) => s + i.qty);

    doc.addPage(pw.Page(
      pageFormat: _formatFor(paper, landscape: landscape),
      margin: isThermal ? const pw.EdgeInsets.all(6) : const pw.EdgeInsets.all(22),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        _headerBlock(shop, 'PURCHASE INVOICE', style, baseSize, titleSize, logo),
        pw.SizedBox(height: 6),
        pw.Text('Invoice: ${po.poNumber}  |  Date: $dateStr', style: pw.TextStyle(fontSize: baseSize, fontWeight: pw.FontWeight.bold)),
        pw.Text('Supplier: ${po.supplierName}', style: pw.TextStyle(fontSize: baseSize)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
          columnWidths: const {0: pw.FlexColumnWidth(0.8), 1: pw.FlexColumnWidth(3.6), 2: pw.FlexColumnWidth(1.2), 3: pw.FlexColumnWidth(2.0), 4: pw.FlexColumnWidth(2.2)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: [_cell('S/N', baseSize - 0.5, bold: true, align: pw.TextAlign.center), _cell('Item', baseSize - 0.5, bold: true), _cell('Qty', baseSize - 0.5, bold: true, align: pw.TextAlign.center), _cell('Cost', baseSize - 0.5, bold: true, align: pw.TextAlign.right), _cell('Total', baseSize - 0.5, bold: true, align: pw.TextAlign.right)]),
            ...items.asMap().entries.map((e) => pw.TableRow(children: [_cell('${e.key + 1}', baseSize - 0.5, align: pw.TextAlign.center), _cell(e.value.productName, baseSize - 0.5), _cell(fmtQty(e.value.qty), baseSize - 0.5, align: pw.TextAlign.center), _cell(_num(e.value.unitCost), baseSize - 0.5, align: pw.TextAlign.right), _cell(_num(e.value.qty * e.value.unitCost), baseSize - 0.5, align: pw.TextAlign.right)])),
          ],
        ),
        pw.SizedBox(height: 8),
        _row('Total Quantity', fmtQty(totQty), baseSize, false),
        _row('Current Invoice Total', _money(po.totalAmount), baseSize, false),
        if (po.oldBalance > 0) _row('Old Balance', _money(po.oldBalance), baseSize, false),
        _row('TOTAL PAYABLE', _money(po.grandPayable), baseSize + 1, true),
        _row('Paid Amount', _money(po.amountPaid), baseSize, false),
        _row('Remaining Balance', _money(balance), baseSize, balance != 0),
      ]),
    ));
    return doc.save();
  }

  static Future<Uint8List> buildTableReportPdf({required ReceiptPaper paper, bool landscape = false, required Map<String, String> shop, required String title, required String subtitle, required List<String> headers, required List<List<String>> rows, required List<({String label, String value, bool bold})> summaryLines}) async {
    final doc = pw.Document();
    final isThermal = paper == ReceiptPaper.thermal80 || paper == ReceiptPaper.thermal58;
    final baseSize = isThermal ? 8.0 : 9.5;
    final titleSize = isThermal ? 11.5 : 16.0;
    final logo = _decodeLogo(shop);

    final content = <pw.Widget>[
      _headerBlock(shop, title, InvoiceStyle.classic, baseSize, titleSize, logo),
      if (subtitle.isNotEmpty) pw.Center(child: pw.Text(subtitle, style: pw.TextStyle(fontSize: baseSize - 1))),
      pw.SizedBox(height: 8),
      pw.Table(
        border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey700),
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey200), children: headers.map((h) => _cell(h, baseSize - 0.5, bold: true)).toList()),
          ...rows.map((r) => pw.TableRow(children: r.map((c) => _cell(c, baseSize - 0.5)).toList())),
        ],
      ),
      pw.SizedBox(height: 10),
      ...summaryLines.map((s) => _row(s.label, s.value, baseSize, s.bold)),
    ];

    if (isThermal) {
      doc.addPage(pw.Page(pageFormat: _formatFor(paper), margin: const pw.EdgeInsets.all(6), build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: content)));
    } else {
      doc.addPage(pw.MultiPage(pageFormat: _formatFor(paper, landscape: landscape), margin: const pw.EdgeInsets.all(22), build: (_) => content));
    }
    return doc.save();
  }

  static pw.Widget _row(String l, String v, double size, bool bold) {
    final s = pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
    return pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text(l, style: s), pw.Text(v, style: s)]);
  }

  static Future<void> printReceipt({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required SaleRecord sale, required List<SaleItemRecord> items}) async {
    await Printing.layoutPdf(name: '${sale.receiptNo}.pdf', onLayout: (_) => buildReceiptPdf(paper: paper, style: style, landscape: landscape, shop: shop, sale: sale, items: items));
  }

  static Future<void> shareReceipt({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required SaleRecord sale, required List<SaleItemRecord> items}) async {
    await Printing.sharePdf(bytes: await buildReceiptPdf(paper: paper, style: style, landscape: landscape, shop: shop, sale: sale, items: items), filename: '${sale.receiptNo}.pdf');
  }

  static Future<void> printPurchaseInvoice({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required PurchaseOrderRecord po, required List<PurchaseOrderItemRecord> items}) async {
    await Printing.layoutPdf(name: '${po.poNumber}.pdf', onLayout: (_) => buildPurchasePdf(paper: paper, style: style, landscape: landscape, shop: shop, po: po, items: items));
  }

  static Future<void> sharePurchaseInvoice({required ReceiptPaper paper, InvoiceStyle style = InvoiceStyle.classic, bool landscape = false, required Map<String, String> shop, required PurchaseOrderRecord po, required List<PurchaseOrderItemRecord> items}) async {
    await Printing.sharePdf(bytes: await buildPurchasePdf(paper: paper, style: style, landscape: landscape, shop: shop, po: po, items: items), filename: '${po.poNumber}.pdf');
  }

  static Future<void> printTableReport({required ReceiptPaper paper, bool landscape = false, required Map<String, String> shop, required String title, required String subtitle, required List<String> headers, required List<List<String>> rows, required List<({String label, String value, bool bold})> summaryLines}) async {
    await Printing.layoutPdf(name: 'amana_report.pdf', onLayout: (_) => buildTableReportPdf(paper: paper, landscape: landscape, shop: shop, title: title, subtitle: subtitle, headers: headers, rows: rows, summaryLines: summaryLines));
  }

  static Future<void> shareTableReport({required ReceiptPaper paper, bool landscape = false, required Map<String, String> shop, required String title, required String subtitle, required List<String> headers, required List<List<String>> rows, required List<({String label, String value, bool bold})> summaryLines}) async {
    await Printing.sharePdf(bytes: await buildTableReportPdf(paper: paper, landscape: landscape, shop: shop, title: title, subtitle: subtitle, headers: headers, rows: rows, summaryLines: summaryLines), filename: 'amana_report.pdf');
  }
}
