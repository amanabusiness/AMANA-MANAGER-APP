import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'backup_store.dart' if (dart.library.io) 'backup_store_io.dart';

void initAmanaDatabaseFactory() {
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
}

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

DateTime resolveEffectiveDateTime(Map<String, String> settings, {DateTime? overrideDate}) {
  final clock = DateTime.now();
  if (overrideDate != null) {
    return DateTime(overrideDate.year, overrideDate.month, overrideDate.day, clock.hour, clock.minute, clock.second);
  }
  final src = settings['date_source'] ?? settings['date_mode'] ?? 'phone';
  if (src == 'manual') {
    final raw = (settings['manual_date'] ?? '').trim();
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day, clock.hour, clock.minute, clock.second);
    }
  }
  return clock;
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
  bool get isLowStock => stockQty <= reorderLevel;
  bool get isNegativeStock => stockQty < 0;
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
  final String balanceNote;
  final String createdAt;
  Customer({this.id, required this.name, required this.phone, required this.address, this.balanceDue = 0, this.balanceNote = '', required this.createdAt});
  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String? ?? '',
        address: m['address'] as String? ?? '',
        balanceDue: (m['balance_due'] as num?)?.toDouble() ?? 0.0,
        balanceNote: m['balance_note'] as String? ?? '',
        createdAt: m['created_at'] as String,
      );
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'phone': phone, 'address': address, 'balance_due': balanceDue, 'balance_note': balanceNote, 'created_at': createdAt};
}

class Supplier {
  final int? id;
  final String name;
  final String phone;
  final String address;
  final double balanceOwed;
  final String balanceNote;
  final String createdAt;
  Supplier({this.id, required this.name, required this.phone, required this.address, this.balanceOwed = 0, this.balanceNote = '', required this.createdAt});
  factory Supplier.fromMap(Map<String, dynamic> m) => Supplier(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String? ?? '',
        address: m['address'] as String? ?? '',
        balanceOwed: (m['balance_owed'] as num?)?.toDouble() ?? 0.0,
        balanceNote: m['balance_note'] as String? ?? '',
        createdAt: m['created_at'] as String,
      );
  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'phone': phone, 'address': address, 'balance_owed': balanceOwed, 'balance_note': balanceNote, 'created_at': createdAt};
}

class CartLine {
  final Product product;
  double qty;
  double unitPrice;
  double unitCost;
  bool preSale;
  double deficitQty;
  CartLine({required this.product, required this.qty, required this.unitPrice, required this.unitCost, this.preSale = false, this.deficitQty = 0});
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
  final String oldBalanceNote;
  final double amountPaid;
  final double balanceAdded;
  final double totalCost;
  final String status;
  final String? refundedBy;
  final bool hasNegativeStock;
  final String? negativeStockAuthorizer;
  final String createdAt;
  SaleRecord({
    this.id,
    required this.receiptNo,
    this.customerId,
    required this.customerName,
    this.staffId,
    required this.staffName,
    required this.paymentMethod,
    required this.subtotal,
    required this.discount,
    required this.total,
    this.oldBalance = 0,
    this.oldBalanceNote = '',
    required this.amountPaid,
    required this.balanceAdded,
    required this.totalCost,
    required this.status,
    this.refundedBy,
    this.hasNegativeStock = false,
    this.negativeStockAuthorizer,
    required this.createdAt,
  });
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
        oldBalanceNote: m['old_balance_note'] as String? ?? '',
        amountPaid: (m['amount_paid'] as num).toDouble(),
        balanceAdded: (m['balance_added'] as num).toDouble(),
        totalCost: (m['total_cost'] as num).toDouble(),
        status: m['status'] as String,
        refundedBy: m['refunded_by'] as String?,
        hasNegativeStock: (m['has_negative_stock'] as int? ?? 0) == 1,
        negativeStockAuthorizer: m['negative_stock_authorizer'] as String?,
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
  final bool isNegativeStock;
  final double deficitQty;
  SaleItemRecord({this.id, required this.saleId, required this.productId, required this.productName, required this.qty, required this.unitPrice, required this.unitCost, this.isNegativeStock = false, this.deficitQty = 0});
  factory SaleItemRecord.fromMap(Map<String, dynamic> m) => SaleItemRecord(
        id: m['id'] as int?,
        saleId: m['sale_id'] as int,
        productId: m['product_id'] as int,
        productName: m['product_name'] as String,
        qty: (m['qty'] as num).toDouble(),
        unitPrice: (m['unit_price'] as num).toDouble(),
        unitCost: (m['unit_cost'] as num).toDouble(),
        isNegativeStock: (m['is_negative_stock'] as int? ?? 0) == 1,
        deficitQty: (m['deficit_qty'] as num?)?.toDouble() ?? 0.0,
      );
}

class DebtPaymentRecord {
  final int? id;
  final int customerId;
  final String customerName;
  final double amount;
  final String method;
  final String reference;
  final String note;
  final double balanceBefore;
  final double balanceAfter;
  final String staffName;
  final String createdAt;
  DebtPaymentRecord({this.id, required this.customerId, required this.customerName, required this.amount, required this.method, this.reference = '', required this.note, this.balanceBefore = 0, this.balanceAfter = 0, required this.staffName, required this.createdAt});
  factory DebtPaymentRecord.fromMap(Map<String, dynamic> m) => DebtPaymentRecord(
        id: m['id'] as int?,
        customerId: m['customer_id'] as int,
        customerName: m['customer_name'] as String,
        amount: (m['amount'] as num).toDouble(),
        method: m['method'] as String,
        reference: m['reference'] as String? ?? '',
        note: m['note'] as String? ?? '',
        balanceBefore: (m['balance_before'] as num?)?.toDouble() ?? 0.0,
        balanceAfter: (m['balance_after'] as num?)?.toDouble() ?? 0.0,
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
  final String reference;
  final String note;
  final double balanceBefore;
  final double balanceAfter;
  final String staffName;
  final String createdAt;
  SupplierPaymentRecord({this.id, required this.supplierId, required this.supplierName, required this.amount, required this.method, this.reference = '', required this.note, this.balanceBefore = 0, this.balanceAfter = 0, required this.staffName, required this.createdAt});
  factory SupplierPaymentRecord.fromMap(Map<String, dynamic> m) => SupplierPaymentRecord(
        id: m['id'] as int?,
        supplierId: m['supplier_id'] as int,
        supplierName: m['supplier_name'] as String,
        amount: (m['amount'] as num).toDouble(),
        method: m['method'] as String,
        reference: m['reference'] as String? ?? '',
        note: m['note'] as String? ?? '',
        balanceBefore: (m['balance_before'] as num?)?.toDouble() ?? 0.0,
        balanceAfter: (m['balance_after'] as num?)?.toDouble() ?? 0.0,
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
  final String oldBalanceNote;
  final double amountPaid;
  final String createdAt;
  PurchaseOrderRecord({this.id, required this.poNumber, required this.supplierId, required this.supplierName, required this.status, required this.totalAmount, this.oldBalance = 0, this.oldBalanceNote = '', required this.amountPaid, required this.createdAt});
  double get grandPayable => totalAmount + oldBalance;
  factory PurchaseOrderRecord.fromMap(Map<String, dynamic> m) => PurchaseOrderRecord(
        id: m['id'] as int?,
        poNumber: m['po_number'] as String,
        supplierId: m['supplier_id'] as int,
        supplierName: m['supplier_name'] as String,
        status: m['status'] as String,
        totalAmount: (m['total_amount'] as num).toDouble(),
        oldBalance: (m['old_balance'] as num?)?.toDouble() ?? 0.0,
        oldBalanceNote: m['old_balance_note'] as String? ?? '',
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

class BackupItem {
  final String name;
  final String createdAt;
  final Future<String> Function() readJson;
  BackupItem({required this.name, required this.createdAt, required this.readJson});
}

class DashboardSummary {
  final double todaySales;
  final double todayProfit;
  final double todayExpenses;
  final double totalReceivables;
  final double totalPayables;
  final int lowStockCount;
  final int negativeStockCount;
  final int pendingSyncCount;
  DashboardSummary({required this.todaySales, required this.todayProfit, required this.todayExpenses, required this.totalReceivables, required this.totalPayables, required this.lowStockCount, this.negativeStockCount = 0, required this.pendingSyncCount});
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
