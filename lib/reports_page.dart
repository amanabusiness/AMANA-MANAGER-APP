import 'dart:convert';
import 'package:flutter/material.dart';
import 'amana_db.dart';

String fmtDateTime(DateTime dt, [String pattern = 'dd/MM/yyyy HH:mm']) => formatAppDate(dt, pattern);
String fmtIso(String iso, [String pattern = 'dd/MM/yyyy HH:mm']) => formatAppIso(iso, pattern);

Future<DateTime?> pickAppDateWithDeviceTime(BuildContext context, DateTime initial) async {
  final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime(2035));
  if (d == null) return null;
  final now = DateTime.now();
  return DateTime(d.year, d.month, d.day, now.hour, now.minute, now.second);
}

Widget? buildShopLogoWidget(Map<String, String> shop, {double size = 46}) {
  final b64 = (shop['shop_logo_b64'] ?? '').trim();
  if (b64.isEmpty) return null;
  try {
    return Image.memory(base64Decode(b64), width: size, height: size, fit: BoxFit.contain);
  } catch (_) {
    return null;
  }
}

class AppStrings {
  final bool en;
  const AppStrings(this.en);
  String t(String ha, String english) => en ? english : ha;

  String get appName => 'AMANA BUSINESS MANAGER';
  String get subtitle => t('Tsarin Kasuwanci Ba Tare da Intanet Ba', 'Offline-First Business Manager');
  String get enterPin => t('Shigar da PIN', 'Enter PIN');
  String get signIn => t('Shiga da PIN', 'Sign In with PIN');
  String get checking => t('Ana dubawa...', 'Checking...');
  String get tabHome => t('Falo', 'Home');
  String get tabSales => t('Sayarwa', 'Sales');
  String get tabItems => t('Kaya', 'Items');
  String get tabPurchase => t('Saye', 'Purchase');
  String get tabClients => t('Kwastomomi', 'Clients');
  String get reports => t('Rahotanni', 'Reports');
  String get debtPay => t('Biyan Bashi', 'Debt Payment');
  String get cancel => t('Soke', 'Cancel');
  String get save => t('Ajiye', 'Save');
  String get close => t('Rufe', 'Close');
  String get edit => t('Gyara', 'Edit');
  String get deleteWord => t('Goge', 'Delete');
  String get noAccess => t('Ba ka da izinin wannan sashe.', 'Access restricted.');
}

Future<StaffUser?> verifyAdminPinDialog(BuildContext context, AppStrings tr, {String? title}) async {
  final pinCtrl = TextEditingController();
  return showDialog<StaffUser>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title ?? tr.t('Shigar da Mabuɗin Sirri (PIN)', 'Enter Secret PIN (Admin)')),
      content: TextField(controller: pinCtrl, obscureText: true, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('PIN na Sirri', 'Secret PIN'), border: const OutlineInputBorder())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(
          onPressed: () async {
            final adm = await AmanaDb.instance.verifyAdminPin(pinCtrl.text);
            if (!ctx.mounted) return;
            if (adm == null) {
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text(tr.t('PIN ba daidai ba ne!', 'Invalid PIN!'))));
            } else {
              Navigator.pop(ctx, adm);
            }
          },
          child: Text(tr.t('Tabbatar', 'Confirm')),
        ),
      ],
    ),
  );
}

Widget _tblHeader(String text, {TextAlign align = TextAlign.left}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
      child: Text(text, textAlign: align, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.white)),
    );

Widget _tblCell(String text, {TextAlign align = TextAlign.left, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: Text(text, textAlign: align, style: TextStyle(fontSize: 11, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    );

Future<void> showReportPreview(
  BuildContext context,
  AppStrings tr, {
  required String title,
  String subtitle = '',
  required List<String> headers,
  required List<List<String>> rows,
  List<String>? landscapeHeaders,
  List<List<String>>? landscapeRows,
  List<({String label, String value, bool bold})> summaryLines = const [],
}) async {
  final shop = await AmanaDb.instance.getShopSettings();
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ReportTablePreviewPage(
      tr: tr,
      shop: shop,
      title: title,
      subtitle: subtitle,
      headers: headers,
      rows: rows,
      landscapeHeaders: landscapeHeaders,
      landscapeRows: landscapeRows,
      summaryLines: summaryLines,
    ),
  ));
}

class ReportTablePreviewPage extends StatefulWidget {
  final AppStrings tr;
  final Map<String, String> shop;
  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String>? landscapeHeaders;
  final List<List<String>>? landscapeRows;
  final List<({String label, String value, bool bold})> summaryLines;
  const ReportTablePreviewPage({super.key, required this.tr, required this.shop, required this.title, required this.subtitle, required this.headers, required this.rows, this.landscapeHeaders, this.landscapeRows, required this.summaryLines});
  @override
  State<ReportTablePreviewPage> createState() => _ReportTablePreviewPageState();
}

class _ReportTablePreviewPageState extends State<ReportTablePreviewPage> {
  ReceiptPaper _paper = ReceiptPaper.a4;
  int _turns = 0;
  double _scale = 1.0;
  final _zoomCtrl = TransformationController();

  bool get _isLand => _turns % 2 == 1;

  @override
  void dispose() {
    _zoomCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double next) {
    final s = next.clamp(0.5, 3.5);
    setState(() {
      _scale = s;
      _zoomCtrl.value = Matrix4.diagonal3Values(s, s, 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final shop = widget.shop;
    final logo = buildShopLogoWidget(shop, size: 42);
    final activeHeaders = (_isLand && widget.landscapeHeaders != null) ? widget.landscapeHeaders! : widget.headers;
    final activeRows = (_isLand && widget.landscapeRows != null) ? widget.landscapeRows! : widget.rows;

    final paperCard = Container(
      width: _isLand ? 740 : MediaQuery.of(context).size.width - 20,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade500)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (logo != null) Center(child: Padding(padding: const EdgeInsets.only(bottom: 4), child: logo)),
        Text(shop['shop_name'] ?? 'AMANA BUSINESS MANAGER', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        if ((shop['shop_phone'] ?? '').isNotEmpty) Text('Tel: ${shop['shop_phone']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
        const Divider(height: 16),
        Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F))),
        if (widget.subtitle.isNotEmpty) Text(widget.subtitle, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
        const SizedBox(height: 10),
        if (activeRows.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(tr.t('Babu bayanai.', 'No records.'), textAlign: TextAlign.center))
        else
          Table(
            border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
            columnWidths: {0: const FlexColumnWidth(0.8), if (activeHeaders.length > 1) 1: const FlexColumnWidth(2.8)},
            defaultColumnWidth: const FlexColumnWidth(1.8),
            children: [
              TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: activeHeaders.map((h) => _tblHeader(h)).toList()),
              ...activeRows.map((r) => TableRow(children: r.map((c) => _tblCell(c)).toList())),
            ],
          ),
        if (widget.summaryLines.isNotEmpty) ...[
          const SizedBox(height: 10),
          ...widget.summaryLines.map((s) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(s.label, style: TextStyle(fontSize: 12, fontWeight: s.bold ? FontWeight.bold : FontWeight.normal)),
                  Text(s.value, style: TextStyle(fontSize: 12, fontWeight: s.bold ? FontWeight.bold : FontWeight.normal, color: const Color(0xFF0D6E4F))),
                ]),
              )),
        ],
      ]),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFECEFF1),
      appBar: AppBar(
        title: Text(_isLand ? 'Landscape' : tr.t('Duba Rahoto', 'Preview')),
        actions: [
          IconButton(tooltip: 'Zoom Out', icon: const Icon(Icons.zoom_out), onPressed: () => _setZoom(_scale - 0.25)),
          IconButton(tooltip: 'Zoom In', icon: const Icon(Icons.zoom_in), onPressed: () => _setZoom(_scale + 0.25)),
          IconButton(tooltip: 'Rotate (Landscape)', icon: const Icon(Icons.rotate_right), onPressed: () => setState(() => _turns = (_turns + 1) % 4)),
          IconButton(tooltip: 'Reset', icon: const Icon(Icons.refresh), onPressed: () { setState(() => _turns = 0); _setZoom(1.0); }),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: InteractiveViewer(
            transformationController: _zoomCtrl,
            constrained: false,
            minScale: 0.4,
            maxScale: 4.0,
            boundaryMargin: const EdgeInsets.all(60),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: RotatedBox(quarterTurns: _turns, child: paperCard),
            ),
          ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 6, children: [
              ChoiceChip(label: const Text('A4'), selected: _paper == ReceiptPaper.a4, onSelected: (_) => setState(() => _paper = ReceiptPaper.a4)),
              ChoiceChip(label: const Text('A5'), selected: _paper == ReceiptPaper.a5, onSelected: (_) => setState(() => _paper = ReceiptPaper.a5)),
              ChoiceChip(label: const Text('80mm'), selected: _paper == ReceiptPaper.thermal80, onSelected: (_) => setState(() => _paper = ReceiptPaper.thermal80)),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.share), label: Text(tr.t('Aika PDF', 'Share PDF')), onPressed: () => ReceiptService.shareTableReport(paper: _paper, landscape: _isLand, shop: shop, title: widget.title, subtitle: widget.subtitle, headers: activeHeaders, rows: activeRows, summaryLines: widget.summaryLines))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(icon: const Icon(Icons.print), label: Text(tr.t('Buga (Print)', 'Print')), onPressed: () => ReceiptService.printTableReport(paper: _paper, landscape: _isLand, shop: shop, title: widget.title, subtitle: widget.subtitle, headers: activeHeaders, rows: activeRows, summaryLines: widget.summaryLines))),
            ]),
          ]),
        ),
      ]),
    );
  }
}

Future<void> showPdfDialog(
  BuildContext context,
  AppStrings tr, {
  required bool isSale,
  SaleRecord? sale,
  List<SaleItemRecord>? saleItems,
  PurchaseOrderRecord? po,
  List<PurchaseOrderItemRecord>? poItems,
  String? cashierName,
}) async {
  final shop = await AmanaDb.instance.getShopSettings();
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => InvoicePreviewPage(tr: tr, shop: shop, isSale: isSale, sale: sale, saleItems: saleItems, po: po, poItems: poItems, cashierName: cashierName),
  ));
}

class InvoicePreviewPage extends StatefulWidget {
  final AppStrings tr;
  final Map<String, String> shop;
  final bool isSale;
  final SaleRecord? sale;
  final List<SaleItemRecord>? saleItems;
  final PurchaseOrderRecord? po;
  final List<PurchaseOrderItemRecord>? poItems;
  final String? cashierName;
  const InvoicePreviewPage({super.key, required this.tr, required this.shop, required this.isSale, this.sale, this.saleItems, this.po, this.poItems, this.cashierName});
  @override
  State<InvoicePreviewPage> createState() => _InvoicePreviewPageState();
}

class _InvoicePreviewPageState extends State<InvoicePreviewPage> {
  ReceiptPaper _paper = ReceiptPaper.a4;
  InvoiceStyle _style = InvoiceStyle.classic;
  int _turns = 0;
  double _scale = 1.0;
  final _zoomCtrl = TransformationController();
  bool get _isLand => _turns % 2 == 1;

  @override
  void dispose() {
    _zoomCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double next) {
    final s = next.clamp(0.5, 3.5);
    setState(() {
      _scale = s;
      _zoomCtrl.value = Matrix4.diagonal3Values(s, s, 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final shop = widget.shop;
    final isSale = widget.isSale;
    final sale = widget.sale;
    final po = widget.po;
    final invNo = isSale ? sale!.receiptNo : po!.poNumber;
    final dateFmt = shop['date_format'] ?? 'dd/MM/yyyy HH:mm';
    final dateStr = fmtIso(isSale ? sale!.createdAt : po!.createdAt, dateFmt);
    final party = isSale ? sale!.customerName : po!.supplierName;
    final cashier = isSale ? sale!.staffName : (widget.cashierName ?? '');
    final currTotal = isSale ? sale!.total : po!.totalAmount;
    final oldBal = isSale ? sale!.oldBalance : po!.oldBalance;
    final grandPayable = currTotal + oldBal;
    final paid = isSale ? sale!.amountPaid : po!.amountPaid;
    final rem = grandPayable - paid;
    final totQty = isSale
        ? (widget.saleItems ?? []).fold<double>(0, (s, x) => s + x.qty)
        : (widget.poItems ?? []).fold<double>(0, (s, x) => s + x.qty);
    final logo = buildShopLogoWidget(shop, size: 46);

    final paperCard = Container(
      width: _isLand ? 700 : MediaQuery.of(context).size.width - 24,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade500)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_style == InvoiceStyle.modern)
          Container(
            padding: const EdgeInsets.all(10),
            color: const Color(0xFF0D6E4F),
            child: Row(children: [
              if (logo != null) Padding(padding: const EdgeInsets.only(right: 10), child: logo),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shop['shop_name'] ?? 'AMANA', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                if ((shop['shop_address'] ?? '').isNotEmpty) Text(shop['shop_address']!, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                if ((shop['shop_phone'] ?? '').isNotEmpty) Text('Tel: ${shop['shop_phone']}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ])),
              Text(isSale ? 'SALES\nINVOICE' : 'PURCHASE\nINVOICE', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
            ]),
          )
        else ...[
          if (logo != null) Center(child: Padding(padding: const EdgeInsets.only(bottom: 4), child: logo)),
          Text(shop['shop_name'] ?? 'AMANA BUSINESS MANAGER', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if ((shop['shop_address'] ?? '').isNotEmpty && _style != InvoiceStyle.compact) Text(shop['shop_address']!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if ((shop['shop_phone'] ?? '').isNotEmpty) Text('Tel: ${shop['shop_phone']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const Divider(height: 16),
          Center(child: Text(isSale ? 'SALES INVOICE' : 'PURCHASE INVOICE', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F)))),
        ],
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Invoice: $invNo', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          Text(dateStr, style: const TextStyle(fontSize: 12)),
        ]),
        const SizedBox(height: 4),
        Text('${isSale ? "Client" : "Supplier"}: $party${isSale ? " (${sale!.paymentMethod})" : ""}', style: const TextStyle(fontSize: 12)),
        if (cashier.isNotEmpty) Text('Cashier: $cashier', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 10),
        Table(
          border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
          columnWidths: const {0: FlexColumnWidth(0.9), 1: FlexColumnWidth(3.5), 2: FlexColumnWidth(1.3), 3: FlexColumnWidth(2.1), 4: FlexColumnWidth(2.3)},
          children: [
            TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_tblHeader('S/N', align: TextAlign.center), _tblHeader('Item'), _tblHeader('Qty', align: TextAlign.center), _tblHeader(isSale ? 'Price' : 'Cost', align: TextAlign.right), _tblHeader('Total', align: TextAlign.right)]),
            if (isSale)
              ...(widget.saleItems ?? []).asMap().entries.map((e) => TableRow(children: [_tblCell('${e.key + 1}', align: TextAlign.center), _tblCell(e.value.productName), _tblCell(fmtQty(e.value.qty), align: TextAlign.center), _tblCell(fmtPlainMoney(e.value.unitPrice), align: TextAlign.right), _tblCell(fmtPlainMoney(e.value.qty * e.value.unitPrice), align: TextAlign.right, bold: true)]))
            else
              ...(widget.poItems ?? []).asMap().entries.map((e) => TableRow(children: [_tblCell('${e.key + 1}', align: TextAlign.center), _tblCell(e.value.productName), _tblCell(fmtQty(e.value.qty), align: TextAlign.center), _tblCell(fmtPlainMoney(e.value.unitCost), align: TextAlign.right), _tblCell(fmtPlainMoney(e.value.qty * e.value.unitCost), align: TextAlign.right, bold: true)])),
          ],
        ),
        const SizedBox(height: 10),
        _sumRow('Total Quantity:', fmtQty(totQty)),
        if (isSale && sale!.discount > 0) _sumRow('Discount:', '-${fmtMoney(sale.discount)}'),
        _sumRow('Current Invoice Total:', fmtMoney(currTotal)),
        if (oldBal > 0) _sumRow('Old Balance:', fmtMoney(oldBal), color: Colors.orange.shade900),
        _sumRow('TOTAL PAYABLE:', fmtMoney(grandPayable), bold: true, size: 14),
        _sumRow('Paid Amount:', fmtMoney(paid)),
        _sumRow('Remaining Balance:', fmtMoney(rem), bold: rem != 0, color: rem > 0 ? Colors.red : (rem < 0 ? Colors.blue.shade700 : const Color(0xFF0D6E4F))),
        const SizedBox(height: 12),
        const Text('Mun gode da kasuwanci!', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFECEFF1),
      appBar: AppBar(
        title: Text(_isLand ? 'Landscape' : tr.t('Duba Invoice', 'Preview')),
        actions: [
          IconButton(tooltip: 'Zoom Out', icon: const Icon(Icons.zoom_out), onPressed: () => _setZoom(_scale - 0.25)),
          IconButton(tooltip: 'Zoom In', icon: const Icon(Icons.zoom_in), onPressed: () => _setZoom(_scale + 0.25)),
          IconButton(tooltip: 'Rotate (Landscape)', icon: const Icon(Icons.rotate_right), onPressed: () => setState(() => _turns = (_turns + 1) % 4)),
          IconButton(tooltip: 'Reset', icon: const Icon(Icons.refresh), onPressed: () { setState(() => _turns = 0); _setZoom(1.0); }),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: InteractiveViewer(
            transformationController: _zoomCtrl,
            constrained: false,
            minScale: 0.4,
            maxScale: 4.0,
            boundaryMargin: const EdgeInsets.all(60),
            child: Padding(padding: const EdgeInsets.all(12), child: RotatedBox(quarterTurns: _turns, child: paperCard)),
          ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                ChoiceChip(label: const Text('Classic'), selected: _style == InvoiceStyle.classic, onSelected: (_) => setState(() => _style = InvoiceStyle.classic)),
                const SizedBox(width: 4),
                ChoiceChip(label: const Text('Modern'), selected: _style == InvoiceStyle.modern, onSelected: (_) => setState(() => _style = InvoiceStyle.modern)),
                const SizedBox(width: 4),
                ChoiceChip(label: const Text('Compact'), selected: _style == InvoiceStyle.compact, onSelected: (_) => setState(() => _style = InvoiceStyle.compact)),
                const SizedBox(width: 10),
                ChoiceChip(label: const Text('A4'), selected: _paper == ReceiptPaper.a4, onSelected: (_) => setState(() => _paper = ReceiptPaper.a4)),
                const SizedBox(width: 4),
                ChoiceChip(label: const Text('A5'), selected: _paper == ReceiptPaper.a5, onSelected: (_) => setState(() => _paper = ReceiptPaper.a5)),
                const SizedBox(width: 4),
                ChoiceChip(label: const Text('80mm'), selected: _paper == ReceiptPaper.thermal80, onSelected: (_) => setState(() => _paper = ReceiptPaper.thermal80)),
                const SizedBox(width: 4),
                ChoiceChip(label: const Text('58mm'), selected: _paper == ReceiptPaper.thermal58, onSelected: (_) => setState(() => _paper = ReceiptPaper.thermal58)),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.share), label: Text(tr.t('Aika PDF', 'Share PDF')), onPressed: () => isSale ? ReceiptService.shareReceipt(paper: _paper, style: _style, landscape: _isLand, shop: shop, sale: sale!, items: widget.saleItems ?? []) : ReceiptService.sharePurchaseInvoice(paper: _paper, style: _style, landscape: _isLand, shop: shop, po: po!, items: widget.poItems ?? []))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(icon: const Icon(Icons.print), label: Text(tr.t('Buga (Print)', 'Print')), onPressed: () => isSale ? ReceiptService.printReceipt(paper: _paper, style: _style, landscape: _isLand, shop: shop, sale: sale!, items: widget.saleItems ?? []) : ReceiptService.printPurchaseInvoice(paper: _paper, style: _style, landscape: _isLand, shop: shop, po: po!, items: widget.poItems ?? []))),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _sumRow(String l, String v, {bool bold = false, double size = 12, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(l, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        Text(v, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color)),
      ]),
    );
  }
}

// ============================================================================
// DEDICATED DEBT PAYMENT SECTION (CLIENT DEBT & SUPPLIER DEBT)
// ============================================================================
class DebtPaymentPage extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onChanged;
  const DebtPaymentPage({super.key, required this.user, required this.tr, required this.onChanged});
  @override
  State<DebtPaymentPage> createState() => _DebtPaymentPageState();
}

class _DebtPaymentPageState extends State<DebtPaymentPage> {
  List<Customer> _clients = [];
  List<Supplier> _suppliers = [];
  List<DebtPaymentRecord> _clientPays = [];
  List<SupplierPaymentRecord> _supPays = [];
  String _cQuery = '';
  String _sQuery = '';
  String _dateFmt = 'dd/MM/yyyy HH:mm';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final shop = await AmanaDb.instance.getShopSettings();
    final c = await AmanaDb.instance.getCustomers(query: _cQuery);
    final s = await AmanaDb.instance.getSuppliers(query: _sQuery);
    final cp = await AmanaDb.instance.getDebtPayments();
    final sp = await AmanaDb.instance.getSupplierPayments();
    if (mounted) setState(() { _dateFmt = shop['date_format'] ?? 'dd/MM/yyyy HH:mm'; _clients = c; _suppliers = s; _clientPays = cp; _supPays = sp; });
  }

  Future<void> _payClientDialog(Customer c) async {
    final tr = widget.tr;
    final amt = TextEditingController(), note = TextEditingController();
    String m = 'Cash';
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
      title: Text('${tr.t("Karɓi Bashi", "Collect Debt")}: ${c.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${tr.t("Bashin yanzu", "Current Debt")}: ${fmtMoney(c.balanceDue)}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(controller: amt, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Adadi', 'Amount'), hintText: '0')),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: ['Cash', 'Transfer', 'POS'].map((x) => ChoiceChip(label: Text(x), selected: m == x, onSelected: (_) => setD(() => m = x))).toList()),
        TextField(controller: note, decoration: InputDecoration(labelText: tr.t('Bayani', 'Note'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          try {
            await AmanaDb.instance.recordDebtPayment(customerId: c.id!, amount: parseNum(amt.text), method: m, note: note.text, actor: widget.user);
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            await _load();
            widget.onChanged();
          } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }
        }, child: Text(tr.save)),
      ],
    )));
  }

  Future<void> _paySupDialog(Supplier s) async {
    final tr = widget.tr;
    final amt = TextEditingController(), note = TextEditingController();
    String m = 'Cash';
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
      title: Text('${tr.t("Biya Supplier", "Pay Supplier")}: ${s.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${tr.t("Bashin da yake bin mu", "Balance Owed")}: ${fmtMoney(s.balanceOwed)}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(controller: amt, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Adadi', 'Amount'), hintText: '0')),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: ['Cash', 'Transfer', 'POS'].map((x) => ChoiceChip(label: Text(x), selected: m == x, onSelected: (_) => setD(() => m = x))).toList()),
        TextField(controller: note, decoration: InputDecoration(labelText: tr.t('Bayani', 'Note'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          try {
            await AmanaDb.instance.paySupplier(supplierId: s.id!, amount: parseNum(amt.text), method: m, note: note.text, actor: widget.user);
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            await _load();
            widget.onChanged();
          } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }
        }, child: Text(tr.save)),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr.debtPay),
          bottom: TabBar(labelColor: Colors.white, unselectedLabelColor: Colors.white70, tabs: [Tab(text: tr.t('Bashin Kwastomomi', 'Client Debt')), Tab(text: tr.t('Bashin Suppliers', 'Supplier Debt'))]),
        ),
        body: TabBarView(children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(decoration: InputDecoration(hintText: tr.t('Nemo Client...', 'Search Client...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _cQuery = v; _load(); }),
              const SizedBox(height: 8),
              if (_clients.isNotEmpty)
                Table(
                  border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                  columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(3.0), 2: FlexColumnWidth(2.2), 3: FlexColumnWidth(1.8)},
                  children: [
                    TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_tblHeader('S/N', align: TextAlign.center), _tblHeader('Client'), _tblHeader('Debt', align: TextAlign.right), _tblHeader('Action', align: TextAlign.center)]),
                    ..._clients.asMap().entries.map((e) {
                      final c = e.value;
                      return TableRow(children: [
                        _tblCell('${e.key + 1}', align: TextAlign.center),
                        _tblCell(c.name, bold: true),
                        _tblCell(fmtMoney(c.balanceDue), align: TextAlign.right),
                        Padding(padding: const EdgeInsets.all(3), child: c.balanceDue > 0 ? FilledButton(onPressed: () => _payClientDialog(c), child: Text(tr.t('Biya', 'Pay'), style: const TextStyle(fontSize: 11))) : const Text('Paid', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.green))),
                      ]);
                    }),
                  ],
                ),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(tr.t('Tarihin Biyan Bashi', 'Client Payment History'), style: const TextStyle(fontWeight: FontWeight.bold)),
                OutlinedButton.icon(icon: const Icon(Icons.print, size: 16), label: const Text('Print'), onPressed: () => showReportPreview(context, tr, title: 'CLIENT DEBT PAYMENTS', headers: ['S/N', 'Client', 'Amount', 'Method', 'Date'], rows: _clientPays.asMap().entries.map((e) => ['${e.key + 1}', e.value.customerName, fmtPlainMoney(e.value.amount), e.value.method, fmtIso(e.value.createdAt, _dateFmt)]).toList())),
              ]),
              ..._clientPays.take(20).map((p) => ListTile(dense: true, leading: const Icon(Icons.check_circle, color: Colors.green), title: Text('${p.customerName} • ${fmtMoney(p.amount)}'), subtitle: Text('${p.method} • ${fmtIso(p.createdAt, _dateFmt)}'))),
            ]),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(decoration: InputDecoration(hintText: tr.t('Nemo Supplier...', 'Search Supplier...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _sQuery = v; _load(); }),
              const SizedBox(height: 8),
              if (_suppliers.isNotEmpty)
                Table(
                  border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                  columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(3.0), 2: FlexColumnWidth(2.2), 3: FlexColumnWidth(1.8)},
                  children: [
                    TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_tblHeader('S/N', align: TextAlign.center), _tblHeader('Supplier'), _tblHeader('Owed', align: TextAlign.right), _tblHeader('Action', align: TextAlign.center)]),
                    ..._suppliers.asMap().entries.map((e) {
                      final s = e.value;
                      return TableRow(children: [
                        _tblCell('${e.key + 1}', align: TextAlign.center),
                        _tblCell(s.name, bold: true),
                        _tblCell(fmtMoney(s.balanceOwed), align: TextAlign.right),
                        Padding(padding: const EdgeInsets.all(3), child: s.balanceOwed > 0 ? FilledButton(onPressed: () => _paySupDialog(s), child: Text(tr.t('Biya', 'Pay'), style: const TextStyle(fontSize: 11))) : const Text('Paid', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.green))),
                      ]);
                    }),
                  ],
                ),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(tr.t('Tarihin Biyan Supplier', 'Supplier Payment History'), style: const TextStyle(fontWeight: FontWeight.bold)),
                OutlinedButton.icon(icon: const Icon(Icons.print, size: 16), label: const Text('Print'), onPressed: () => showReportPreview(context, tr, title: 'SUPPLIER DEBT PAYMENTS', headers: ['S/N', 'Supplier', 'Amount', 'Method', 'Date'], rows: _supPays.asMap().entries.map((e) => ['${e.key + 1}', e.value.supplierName, fmtPlainMoney(e.value.amount), e.value.method, fmtIso(e.value.createdAt, _dateFmt)]).toList())),
              ]),
              ..._supPays.take(20).map((p) => ListTile(dense: true, leading: const Icon(Icons.check_circle, color: Colors.blue), title: Text('${p.supplierName} • ${fmtMoney(p.amount)}'), subtitle: Text('${p.method} • ${fmtIso(p.createdAt, _dateFmt)}'))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ReportsPage extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onChanged;
  const ReportsPage({super.key, required this.user, required this.tr, required this.onChanged});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  List<SaleRecord> _sales = [];
  List<PurchaseOrderRecord> _pos = [];
  ProfitLossSummary? _pl;
  OpenCloseReport? _oc;
  String _salesQuery = '';
  String _poQuery = '';
  String _dateFmt = 'dd/MM/yyyy HH:mm';
  int _preset = 0;
  bool _ocLandscape = false;
  late DateTime _fromDt;
  late DateTime _toDt;

  @override
  void initState() {
    super.initState();
    _applyPreset(0, reload: false);
    _load();
  }

  void _applyPreset(int p, {bool reload = true}) {
    final now = DateTime.now();
    _preset = p;
    if (p == 0) {
      _fromDt = DateTime(now.year, now.month, now.day, 0, 0);
      _toDt = DateTime(now.year, now.month, now.day, 23, 59, 59);
    } else if (p == 1) {
      final start = now.subtract(const Duration(days: 6));
      _fromDt = DateTime(start.year, start.month, start.day, 0, 0);
      _toDt = DateTime(now.year, now.month, now.day, 23, 59, 59);
    } else if (p == 2) {
      _fromDt = DateTime(now.year, now.month, 1, 0, 0);
      _toDt = DateTime(now.year, now.month, now.day, 23, 59, 59);
    } else if (p == 3) {
      _fromDt = DateTime(2020, 1, 1, 0, 0);
      _toDt = DateTime(now.year + 1, 12, 31, 23, 59, 59);
    }
    if (reload) _load();
  }

  Future<void> _load() async {
    final shop = await AmanaDb.instance.getShopSettings();
    final s = await AmanaDb.instance.getSales(query: _salesQuery, from: _preset == 3 ? null : _fromDt, to: _preset == 3 ? null : _toDt);
    final p = await AmanaDb.instance.getPurchaseOrders(query: _poQuery, from: _preset == 3 ? null : _fromDt, to: _preset == 3 ? null : _toDt);
    final pl = await AmanaDb.instance.getProfitLoss(from: _preset == 3 ? null : _fromDt, to: _preset == 3 ? null : _toDt);
    final oc = await AmanaDb.instance.getOpenCloseReport(from: _preset == 3 ? null : _fromDt, to: _preset == 3 ? null : _toDt);
    if (mounted) setState(() { _dateFmt = shop['date_format'] ?? 'dd/MM/yyyy HH:mm'; _sales = s; _pos = p; _pl = pl; _oc = oc; });
  }

  String get _rangeSubtitle => _preset == 3 ? 'All Time' : '${fmtDateTime(_fromDt, _dateFmt)}  ->  ${fmtDateTime(_toDt, _dateFmt)}';

  Widget _rangeFilterBar(AppStrings tr) {
    return Container(
      color: const Color(0xFFF1F6F3),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            ChoiceChip(label: Text(tr.t('Yau', 'Today')), selected: _preset == 0, onSelected: (_) => setState(() => _applyPreset(0))),
            const SizedBox(width: 6),
            ChoiceChip(label: Text(tr.t('Kwana 7', '7 Days')), selected: _preset == 1, onSelected: (_) => setState(() => _applyPreset(1))),
            const SizedBox(width: 6),
            ChoiceChip(label: Text(tr.t('Wannan Wata', 'Month')), selected: _preset == 2, onSelected: (_) => setState(() => _applyPreset(2))),
            const SizedBox(width: 6),
            ChoiceChip(label: Text(tr.t('Duka', 'All')), selected: _preset == 3, onSelected: (_) => setState(() => _applyPreset(3))),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.date_range, size: 15), label: Text('From: ${fmtDateTime(_fromDt, _dateFmt)}', style: const TextStyle(fontSize: 10), overflow: TextOverflow.ellipsis), onPressed: () async { final dt = await pickAppDateWithDeviceTime(context, _fromDt); if (dt != null && mounted) { setState(() { _preset = 4; _fromDt = DateTime(dt.year, dt.month, dt.day, 0, 0); }); _load(); } })),
          const SizedBox(width: 6),
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.date_range, size: 15), label: Text('To: ${fmtDateTime(_toDt, _dateFmt)}', style: const TextStyle(fontSize: 10), overflow: TextOverflow.ellipsis), onPressed: () async { final dt = await pickAppDateWithDeviceTime(context, _toDt); if (dt != null && mounted) { setState(() { _preset = 4; _toDt = DateTime(dt.year, dt.month, dt.day, 23, 59, 59); }); _load(); } })),
        ]),
      ]),
    );
  }

  Future<void> _selectAndPreviewProfitLoss(ProfitLossSummary pl) async {
    final tr = widget.tr;
    final options = [
      ('Total Sales Revenue', fmtPlainMoney(pl.sales)),
      ('Cost of Goods Sold (WAC)', fmtPlainMoney(pl.cogs)),
      ('Gross Profit', fmtPlainMoney(pl.grossProfit)),
      ('Operating Expenses', fmtPlainMoney(pl.expenses)),
      ('Total Purchases', fmtPlainMoney(pl.purchases)),
    ];
    final selected = List<bool>.filled(options.length, true);
    bool showNet = true;

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: Text(tr.t('Zaɓi abin da za a nuna a Profit/Loss', 'Select Profit/Loss Rows')),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          ...options.asMap().entries.map((e) => CheckboxListTile(dense: true, title: Text(e.value.$1, style: const TextStyle(fontSize: 13)), value: selected[e.key], onChanged: (v) => setD(() => selected[e.key] = v ?? true))),
          CheckboxListTile(dense: true, title: const Text('Net Profit / Loss', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), value: showNet, onChanged: (v) => setD(() => showNet = v ?? true)),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr.cancel)), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr.t('Duba (Preview)', 'Preview')))],
      )),
    );
    if (go != true || !mounted) return;
    final rows = <List<String>>[];
    int sn = 1;
    for (int i = 0; i < options.length; i++) {
      if (selected[i]) rows.add(['${sn++}', options[i].$1, options[i].$2]);
    }
    await showReportPreview(context, tr, title: 'PROFIT & LOSS REPORT', subtitle: _rangeSubtitle, headers: ['S/N', 'Description', 'Amount (NGN)'], rows: rows, summaryLines: showNet ? [(label: pl.netProfit >= 0 ? 'NET PROFIT:' : 'NET LOSS:', value: fmtMoney(pl.netProfit), bold: true)] : []);
  }

  Future<void> _selectAndPreviewOpenClose(OpenCloseReport oc) async {
    final tr = widget.tr;
    bool cSn = true, cItem = true, cPrice = true, cOpenQty = true, cOpenAmt = true, cIn = false, cOut = false, cCloseQty = true, cCloseAmt = true, cCash = true;
    final itemChecked = List<bool>.filled(oc.items.length, true);

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: Text(tr.t('Zaɓi Columns & Items (Open/Close)', 'Select Columns & Items')),
        content: SizedBox(
          width: double.maxFinite,
          height: 390,
          child: ListView(children: [
            Text(tr.t('Zaɓi Columns:', 'Select Columns:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            Wrap(spacing: 4, children: [
              FilterChip(label: const Text('S/N'), selected: cSn, onSelected: (v) => setD(() => cSn = v)),
              FilterChip(label: const Text('Item'), selected: cItem, onSelected: (v) => setD(() => cItem = v)),
              FilterChip(label: const Text('Price'), selected: cPrice, onSelected: (v) => setD(() => cPrice = v)),
              FilterChip(label: const Text('Open Qty'), selected: cOpenQty, onSelected: (v) => setD(() => cOpenQty = v)),
              FilterChip(label: const Text('Open Amt'), selected: cOpenAmt, onSelected: (v) => setD(() => cOpenAmt = v)),
              FilterChip(label: const Text('In Qty'), selected: cIn, onSelected: (v) => setD(() => cIn = v)),
              FilterChip(label: const Text('Out Qty'), selected: cOut, onSelected: (v) => setD(() => cOut = v)),
              FilterChip(label: const Text('Close Qty'), selected: cCloseQty, onSelected: (v) => setD(() => cCloseQty = v)),
              FilterChip(label: const Text('Close Amt'), selected: cCloseAmt, onSelected: (v) => setD(() => cCloseAmt = v)),
              FilterChip(label: const Text('Amt In/Out'), selected: cCash, onSelected: (v) => setD(() => cCash = v)),
            ]),
            const Divider(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(tr.t('Zaɓi Items:', 'Select Items:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              TextButton(onPressed: () { final allT = itemChecked.every((x) => x); setD(() { for (int i = 0; i < itemChecked.length; i++) { itemChecked[i] = !allT; } }); }, child: Text(tr.t('Zaɓi Duka', 'Toggle All'))),
            ]),
            ...oc.items.asMap().entries.map((e) => CheckboxListTile(dense: true, title: Text('${e.key + 1}. ${e.value.name}', style: const TextStyle(fontSize: 12)), value: itemChecked[e.key], onChanged: (v) => setD(() => itemChecked[e.key] = v ?? true))),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr.cancel)), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr.t('Duba (Preview)', 'Preview')))],
      )),
    );
    if (go != true || !mounted) return;

    final headers = <String>[
      if (cSn) 'S/N',
      if (cItem) 'Item',
      if (cPrice) 'Price',
      if (cOpenQty) 'Open Qty',
      if (cOpenAmt) 'Open Amt',
      if (cIn) 'In Qty',
      if (cOut) 'Out Qty',
      if (cCloseQty) 'Close Qty',
      if (cCloseAmt) 'Close Amt',
    ];
    if (headers.isEmpty) return;

    final rows = <List<String>>[];
    double sumOpen = 0, sumClose = 0, sumOQ = 0, sumCQ = 0, sumIn = 0, sumOut = 0;
    int sn = 1;
    for (int i = 0; i < oc.items.length; i++) {
      if (!itemChecked[i]) continue;
      final it = oc.items[i];
      sumOpen += it.openAmount;
      sumClose += it.closeAmount;
      sumOQ += it.openQty;
      sumCQ += it.closeQty;
      sumIn += it.inQty;
      sumOut += it.outQty;
      rows.add([
        if (cSn) '${sn++}',
        if (cItem) it.name,
        if (cPrice) fmtPlainMoney(it.price),
        if (cOpenQty) fmtQty(it.openQty),
        if (cOpenAmt) fmtPlainMoney(it.openAmount),
        if (cIn) fmtQty(it.inQty),
        if (cOut) fmtQty(it.outQty),
        if (cCloseQty) fmtQty(it.closeQty),
        if (cCloseAmt) fmtPlainMoney(it.closeAmount),
      ]);
    }

    final summary = <({String label, String value, bool bold})>[
      if (cOpenQty) (label: 'Total Open Qty:', value: fmtQty(sumOQ), bold: false),
      if (cIn) (label: 'Total In Qty:', value: fmtQty(sumIn), bold: false),
      if (cOut) (label: 'Total Out Qty:', value: fmtQty(sumOut), bold: false),
      if (cCloseQty) (label: 'Total Close Qty:', value: fmtQty(sumCQ), bold: false),
      if (cOpenAmt) (label: 'Total Open Amount:', value: fmtMoney(sumOpen), bold: false),
      if (cCloseAmt) (label: 'Total Close Amount:', value: fmtMoney(sumClose), bold: true),
      if (cCash) ...[
        (label: 'Amount In (Sales + Debt):', value: fmtMoney(oc.amountIn), bold: false),
        (label: 'Amount Out (Purchase + Exp):', value: fmtMoney(oc.amountOut), bold: false),
        (label: 'Net Cash:', value: fmtMoney(oc.netCash), bold: true),
      ],
    ];

    await showReportPreview(context, tr, title: 'OPEN & CLOSE REPORT', subtitle: _rangeSubtitle, headers: headers, rows: rows, summaryLines: summary);
  }

  Future<void> _editSaleDialog(SaleRecord sale) async {
    final tr = widget.tr;
    final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Gyara Ciniki', 'PIN to Edit Sale'));
    if (adm == null || !mounted) return;
    final dbItems = await AmanaDb.instance.getSaleItems(sale.id!);
    if (!mounted) return;
    final lines = dbItems.map((e) => CartLine(product: Product(id: e.productId, sku: '', name: e.productName, unit: 'pcs', stockQty: 999999, wacCost: e.unitCost, sellPrice: e.unitPrice, updatedAt: ''), qty: e.qty, unitPrice: e.unitPrice, unitCost: e.unitCost)).toList();
    final clientCtrl = TextEditingController(text: sale.customerName);
    final invCtrl = TextEditingController(text: sale.receiptNo);
    final discCtrl = TextEditingController(text: sale.discount > 0 ? sale.discount.toStringAsFixed(0) : '');
    final paidCtrl = TextEditingController(text: sale.amountPaid > 0 ? sale.amountPaid.toStringAsFixed(0) : '');
    DateTime dt = DateTime.tryParse(sale.createdAt) ?? DateTime.now();
    String method = sale.paymentMethod;

    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      final sub = lines.fold<double>(0, (s, l) => s + l.lineTotal);
      final total = (sub - parseNum(discCtrl.text)) < 0 ? 0.0 : (sub - parseNum(discCtrl.text));
      final rem = (total + sale.oldBalance) - parseNum(paidCtrl.text);
      return AlertDialog(
        title: Text('${tr.edit}: ${sale.receiptNo}'),
        content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: clientCtrl, decoration: InputDecoration(labelText: tr.t('Sunan Client', 'Client Name'), isDense: true)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: TextField(controller: invCtrl, decoration: const InputDecoration(labelText: 'Invoice', isDense: true))),
            TextButton.icon(icon: const Icon(Icons.calendar_month, size: 16), label: Text(fmtDateTime(dt, _dateFmt), style: const TextStyle(fontSize: 11)), onPressed: () async { final p = await pickAppDateWithDeviceTime(ctx, dt); if (p != null) setD(() => dt = p); }),
          ]),
          const Divider(),
          ...lines.asMap().entries.map((e) => ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            title: Text('${e.key + 1}. ${e.value.product.name}'),
            subtitle: Text('${fmtQty(e.value.qty)} x ${fmtMoney(e.value.unitPrice)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: () async {
                final qC = TextEditingController(text: fmtQty(e.value.qty)), pC = TextEditingController(text: e.value.unitPrice > 0 ? e.value.unitPrice.toStringAsFixed(0) : '');
                await showDialog(context: ctx, builder: (dCtx) => AlertDialog(title: Text(e.value.product.name), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: qC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty')), TextField(controller: pC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price', hintText: '0'))]), actions: [TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(tr.cancel)), FilledButton(onPressed: () { if (parseNum(qC.text) > 0) setD(() { e.value.qty = parseNum(qC.text); e.value.unitPrice = parseNum(pC.text); }); Navigator.pop(dCtx); }, child: Text(tr.save))]));
              }),
              IconButton(icon: const Icon(Icons.delete, size: 18, color: Colors.red), onPressed: () => setD(() => lines.removeAt(e.key))),
            ]),
          )),
          const Divider(),
          Row(children: [
            Expanded(child: TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Ragi', 'Discount'), hintText: '0'), onChanged: (_) => setD(() {}))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: paidCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('An Biya', 'Paid'), hintText: '0'), onChanged: (_) => setD(() {}))),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: ['Cash', 'Transfer', 'POS Card', 'Credit'].map((m) => ChoiceChip(label: Text(m), selected: method == m, onSelected: (_) => setD(() => method = m))).toList()),
          Text('${tr.t("Jimilla", "Total")}: ${fmtMoney(total)} • ${tr.t("Saura", "Bal")}: ${fmtMoney(rem)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
          FilledButton(onPressed: () async {
            if (clientCtrl.text.trim().isEmpty || lines.isEmpty) return;
            try {
              await AmanaDb.instance.updateSale(saleId: sale.id!, clientName: clientCtrl.text, cart: lines, discount: parseNum(discCtrl.text), amountPaid: parseNum(paidCtrl.text), paymentMethod: method, saleDate: dt, invoiceNo: invCtrl.text, actor: adm);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              await _load();
              widget.onChanged();
            } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }
          }, child: Text(tr.save)),
        ],
      );
    }));
  }

  Future<void> _editPurchaseDialog(PurchaseOrderRecord po) async {
    final tr = widget.tr;
    final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Gyara Saye', 'PIN to Edit Purchase'));
    if (adm == null || !mounted) return;
    final dbItems = await AmanaDb.instance.getPurchaseOrderItems(po.id!);
    if (!mounted) return;
    final lines = dbItems.map((e) => CartLine(product: Product(id: e.productId, sku: '', name: e.productName, unit: 'pcs', stockQty: 0, wacCost: e.unitCost, sellPrice: e.unitCost, updatedAt: ''), qty: e.qty, unitPrice: e.unitCost, unitCost: e.unitCost)).toList();
    final supCtrl = TextEditingController(text: po.supplierName);
    final invCtrl = TextEditingController(text: po.poNumber);
    final paidCtrl = TextEditingController(text: po.amountPaid > 0 ? po.amountPaid.toStringAsFixed(0) : '');
    DateTime dt = DateTime.tryParse(po.createdAt) ?? DateTime.now();
    bool recvNow = po.status == 'received';

    await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
      final total = lines.fold<double>(0, (s, l) => s + l.lineCostTotal);
      final rem = (total + po.oldBalance) - parseNum(paidCtrl.text);
      return AlertDialog(
        title: Text('${tr.edit}: ${po.poNumber}'),
        content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: supCtrl, decoration: InputDecoration(labelText: tr.t('Sunan Supplier', 'Supplier Name'), isDense: true)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: TextField(controller: invCtrl, decoration: const InputDecoration(labelText: 'Invoice', isDense: true))),
            TextButton.icon(icon: const Icon(Icons.calendar_month, size: 16), label: Text(fmtDateTime(dt, _dateFmt), style: const TextStyle(fontSize: 11)), onPressed: () async { final p = await pickAppDateWithDeviceTime(ctx, dt); if (p != null) setD(() => dt = p); }),
          ]),
          const Divider(),
          ...lines.asMap().entries.map((e) => ListTile(
            dense: true, contentPadding: EdgeInsets.zero,
            title: Text('${e.key + 1}. ${e.value.product.name}'),
            subtitle: Text('${fmtQty(e.value.qty)} x ${fmtMoney(e.value.unitCost)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.edit, size: 18), onPressed: () async {
                final qC = TextEditingController(text: fmtQty(e.value.qty)), cC = TextEditingController(text: e.value.unitCost > 0 ? e.value.unitCost.toStringAsFixed(0) : '');
                await showDialog(context: ctx, builder: (dCtx) => AlertDialog(title: Text(e.value.product.name), content: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: qC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty')), TextField(controller: cC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cost', hintText: '0'))]), actions: [TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(tr.cancel)), FilledButton(onPressed: () { if (parseNum(qC.text) > 0) setD(() { e.value.qty = parseNum(qC.text); e.value.unitCost = parseNum(cC.text); }); Navigator.pop(dCtx); }, child: Text(tr.save))]));
              }),
              IconButton(icon: const Icon(Icons.delete, size: 18, color: Colors.red), onPressed: () => setD(() => lines.removeAt(e.key))),
            ]),
          )),
          const Divider(),
          TextField(controller: paidCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('An Biya', 'Paid'), hintText: '0'), onChanged: (_) => setD(() {})),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr.t('An karɓi kaya', 'Stock Received')), value: recvNow, onChanged: (v) => setD(() => recvNow = v)),
          Text('${tr.t("Jimilla", "Total")}: ${fmtMoney(total)} • ${tr.t("Saura", "Bal")}: ${fmtMoney(rem)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
          FilledButton(onPressed: () async {
            if (supCtrl.text.trim().isEmpty || lines.isEmpty) return;
            try {
              await AmanaDb.instance.updatePurchaseOrder(poId: po.id!, supplierName: supCtrl.text, items: lines, amountPaid: parseNum(paidCtrl.text), receiveNow: recvNow, purchaseDate: dt, invoiceNo: invCtrl.text, actor: adm);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              await _load();
              widget.onChanged();
            } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); }
          }, child: Text(tr.save)),
        ],
      );
    }));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final salesTotal = _sales.fold<double>(0, (s, x) => s + x.total);
    final salesPaid = _sales.fold<double>(0, (s, x) => s + x.amountPaid);
    final salesRem = _sales.fold<double>(0, (s, x) => s + x.balanceAdded);
    final poTotal = _pos.fold<double>(0, (s, x) => s + x.totalAmount);
    final poPaid = _pos.fold<double>(0, (s, x) => s + x.amountPaid);
    final poRem = _pos.fold<double>(0, (s, x) => s + (x.grandPayable - x.amountPaid));
    final pl = _pl;
    final oc = _oc;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr.reports),
          bottom: TabBar(isScrollable: true, labelColor: Colors.white, unselectedLabelColor: Colors.white70, tabs: [Tab(text: tr.t('Sayarwa (Sales)', 'Sales')), Tab(text: tr.t('Saye (Purchase)', 'Purchase')), Tab(text: tr.t('Riba / Asara', 'Profit / Loss')), Tab(text: tr.t('Open / Close', 'Open / Close'))]),
        ),
        body: Column(children: [
          _rangeFilterBar(tr),
          Expanded(
            child: TabBarView(children: [
              Column(children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(children: [
                    TextField(decoration: InputDecoration(hintText: tr.t('Nemo ta Invoice, Client, Item...', 'Search Invoice, Client, Item...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _salesQuery = v; _load(); }),
                    const SizedBox(height: 6),
                    Card(color: const Color(0xFFE8F5E9), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('${tr.t("Jimilla", "Total")}: ${fmtMoney(salesTotal)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      Text('${tr.t("Biya", "Paid")}: ${fmtMoney(salesPaid)}', style: const TextStyle(fontSize: 12, color: Color(0xFF0D6E4F))),
                      Text('${tr.t("Bashi", "Bal")}: ${fmtMoney(salesRem)}', style: TextStyle(fontSize: 12, color: salesRem > 0 ? Colors.red : const Color(0xFF0D6E4F), fontWeight: FontWeight.bold)),
                    ]))),
                  ]),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _sales.length,
                    itemBuilder: (_, i) {
                      final s = _sales[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: ListTile(
                          title: Text('${i + 1}. ${s.receiptNo} • ${s.customerName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${fmtIso(s.createdAt, _dateFmt)} • Cashier: ${s.staffName}\n${tr.t("Jimilla", "Total")}: ${fmtMoney(s.total)} | ${tr.t("Biya", "Paid")}: ${fmtMoney(s.amountPaid)} | ${tr.t("Saura", "Bal")}: ${fmtMoney(s.balanceAdded)}'),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'print') { final items = await AmanaDb.instance.getSaleItems(s.id!); if (!mounted) return; await showPdfDialog(context, tr, isSale: true, sale: s, saleItems: items); }
                              else if (v == 'edit') { await _editSaleDialog(s); }
                              else if (v == 'del') { final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Goge Ciniki', 'PIN to Delete Sale')); if (adm != null) { await AmanaDb.instance.deleteSale(saleId: s.id!, adminApprover: adm); await _load(); widget.onChanged(); } }
                            },
                            itemBuilder: (_) => [PopupMenuItem(value: 'print', child: Text(tr.t('Duba / Buga Invoice', 'Preview / Print'))), PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))), PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red)))],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ]),
              Column(children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(children: [
                    TextField(decoration: InputDecoration(hintText: tr.t('Nemo ta Invoice, Supplier, Item...', 'Search Invoice, Supplier, Item...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _poQuery = v; _load(); }),
                    const SizedBox(height: 6),
                    Card(color: const Color(0xFFE8F5E9), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('${tr.t("Jimilla", "Total")}: ${fmtMoney(poTotal)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      Text('${tr.t("Biya", "Paid")}: ${fmtMoney(poPaid)}', style: const TextStyle(fontSize: 12, color: Color(0xFF0D6E4F))),
                      Text('${tr.t("Saura", "Bal")}: ${fmtMoney(poRem)}', style: TextStyle(fontSize: 12, color: poRem > 0 ? Colors.red : const Color(0xFF0D6E4F), fontWeight: FontWeight.bold)),
                    ]))),
                  ]),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: _pos.length,
                    itemBuilder: (_, i) {
                      final po = _pos[i];
                      final rem = po.grandPayable - po.amountPaid;
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: ListTile(
                          title: Text('${i + 1}. ${po.poNumber} • ${po.supplierName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${fmtIso(po.createdAt, _dateFmt)} • ${po.status.toUpperCase()}\n${tr.t("Jimilla", "Total")}: ${fmtMoney(po.totalAmount)} | ${tr.t("Biya", "Paid")}: ${fmtMoney(po.amountPaid)} | ${tr.t("Saura", "Bal")}: ${fmtMoney(rem)}'),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'print') { final items = await AmanaDb.instance.getPurchaseOrderItems(po.id!); if (!mounted) return; await showPdfDialog(context, tr, isSale: false, po: po, poItems: items, cashierName: widget.user.name); }
                              else if (v == 'recv') { await AmanaDb.instance.receivePurchaseOrder(po.id!, widget.user); await _load(); widget.onChanged(); }
                              else if (v == 'edit') { await _editPurchaseDialog(po); }
                              else if (v == 'del') { final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Goge Saye', 'PIN to Delete Purchase')); if (adm != null) { await AmanaDb.instance.deletePurchaseOrder(poId: po.id!, adminApprover: adm); await _load(); widget.onChanged(); } }
                            },
                            itemBuilder: (_) => [PopupMenuItem(value: 'print', child: Text(tr.t('Duba / Buga Invoice', 'Preview / Print'))), if (po.status == 'pending' && widget.user.role != StaffRole.cashier) PopupMenuItem(value: 'recv', child: Text(tr.t('Karɓi Kaya', 'Receive Stock'))), PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))), PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red)))],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ]),
              pl == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(padding: const EdgeInsets.all(14), children: [
                      Card(
                        color: pl.netProfit >= 0 ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                        child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
                          Text(pl.netProfit >= 0 ? tr.t('AINIHIN RIBA (NET PROFIT)', 'NET PROFIT') : tr.t('ASARA (NET LOSS)', 'NET LOSS'), style: TextStyle(fontWeight: FontWeight.bold, color: pl.netProfit >= 0 ? const Color(0xFF0D6E4F) : Colors.red)),
                          const SizedBox(height: 6),
                          Text(fmtMoney(pl.netProfit), style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: pl.netProfit >= 0 ? const Color(0xFF0D6E4F) : Colors.red)),
                        ])),
                      ),
                      const SizedBox(height: 10),
                      Card(child: Column(children: [
                        _plTile('1. ${tr.t("Jimillar Sayarwa (Sales)", "Total Sales Revenue")}', fmtMoney(pl.sales), Colors.black87),
                        const Divider(height: 1),
                        _plTile('2. ${tr.t("Farashin Saye (WAC Cost)", "Cost of Goods Sold")}', '- ${fmtMoney(pl.cogs)}', Colors.orange.shade800),
                        const Divider(height: 1),
                        _plTile('3. ${tr.t("Ribar Kaya (Gross Profit)", "Gross Profit")}', fmtMoney(pl.grossProfit), Colors.blue.shade700, bold: true),
                        const Divider(height: 1),
                        _plTile('4. ${tr.t("Kashe Kuɗi (Expenses)", "Operating Expenses")}', '- ${fmtMoney(pl.expenses)}', Colors.red.shade700),
                        const Divider(height: 1),
                        _plTile('5. ${tr.t("Jimillar Saye (Purchases)", "Total Purchases")}', fmtMoney(pl.purchases), Colors.purple.shade700),
                      ])),
                      const SizedBox(height: 12),
                      FilledButton.icon(icon: const Icon(Icons.print), label: Text(tr.t('Zaɓi & Preview / Print Profit & Loss', 'Select & Preview / Print')), onPressed: () => _selectAndPreviewProfitLoss(pl)),
                    ]),
              oc == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(padding: const EdgeInsets.all(10), children: [
                      Row(children: [
                        Expanded(child: FilledButton.icon(icon: const Icon(Icons.print), label: Text(tr.t('Zaɓi & Preview / Print', 'Select & Print')), onPressed: () => _selectAndPreviewOpenClose(oc))),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(icon: const Icon(Icons.rotate_right), label: Text(_ocLandscape ? 'Portrait' : 'Landscape'), onPressed: () => setState(() => _ocLandscape = !_ocLandscape)),
                      ]),
                      const SizedBox(height: 8),
                      Card(
                        color: const Color(0xFFE8F5E9),
                        child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Open Qty: ${fmtQty(oc.totalOpenQty)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)), Text('In Qty: +${fmtQty(oc.totalInQty)}', style: const TextStyle(fontSize: 12)), Text('Out Qty: -${fmtQty(oc.totalOutQty)}', style: const TextStyle(fontSize: 12)), Text('Close Qty: ${fmtQty(oc.totalCloseQty)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F)))]),
                          const Divider(height: 12),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(tr.t('Amount In:', 'Amount In:'), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F))), Text(fmtMoney(oc.amountIn), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F)))]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(tr.t('Amount Out:', 'Amount Out:'), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)), Text(fmtMoney(oc.amountOut), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red))]),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(tr.t('Net Cash:', 'Net Cash:'), style: const TextStyle(fontWeight: FontWeight.bold)), Text(fmtMoney(oc.netCash), style: TextStyle(fontWeight: FontWeight.bold, color: oc.netCash >= 0 ? const Color(0xFF0D6E4F) : Colors.red))]),
                        ])),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: _ocLandscape ? 720 : MediaQuery.of(context).size.width - 20,
                          child: _ocLandscape
                              ? Table(
                                  border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                                  columnWidths: const {0: FlexColumnWidth(0.7), 1: FlexColumnWidth(2.4), 2: FlexColumnWidth(1.3), 3: FlexColumnWidth(1.1), 4: FlexColumnWidth(1.5), 5: FlexColumnWidth(1.0), 6: FlexColumnWidth(1.0), 7: FlexColumnWidth(1.1), 8: FlexColumnWidth(1.5)},
                                  children: [
                                    TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_tblHeader('S/N', align: TextAlign.center), _tblHeader('Item'), _tblHeader('Price', align: TextAlign.right), _tblHeader('Open Qty', align: TextAlign.center), _tblHeader('Open Amt', align: TextAlign.right), _tblHeader('In', align: TextAlign.center), _tblHeader('Out', align: TextAlign.center), _tblHeader('Close Qty', align: TextAlign.center), _tblHeader('Close Amt', align: TextAlign.right)]),
                                    ...oc.items.asMap().entries.map((e) {
                                      final it = e.value;
                                      return TableRow(children: [_tblCell('${e.key + 1}', align: TextAlign.center), _tblCell(it.name, bold: true), _tblCell(fmtPlainMoney(it.price), align: TextAlign.right), _tblCell(fmtQty(it.openQty), align: TextAlign.center), _tblCell(fmtPlainMoney(it.openAmount), align: TextAlign.right), _tblCell(fmtQty(it.inQty), align: TextAlign.center), _tblCell(fmtQty(it.outQty), align: TextAlign.center), _tblCell(fmtQty(it.closeQty), align: TextAlign.center, bold: true), _tblCell(fmtPlainMoney(it.closeAmount), align: TextAlign.right, bold: true)]);
                                    }),
                                  ],
                                )
                              : Table(
                                  border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                                  columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(2.8), 2: FlexColumnWidth(1.8), 3: FlexColumnWidth(1.8)},
                                  children: [
                                    TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_tblHeader('S/N', align: TextAlign.center), _tblHeader('Item'), _tblHeader('Open\nQty/Amt', align: TextAlign.right), _tblHeader('Close\nQty/Amt', align: TextAlign.right)]),
                                    ...oc.items.asMap().entries.map((e) {
                                      final it = e.value;
                                      return TableRow(children: [_tblCell('${e.key + 1}', align: TextAlign.center), _tblCell('${it.name}\nPrice: ${fmtPlainMoney(it.price)}'), _tblCell('${fmtQty(it.openQty)}\n${fmtPlainMoney(it.openAmount)}', align: TextAlign.right), _tblCell('${fmtQty(it.closeQty)}\n${fmtPlainMoney(it.closeAmount)}', align: TextAlign.right, bold: true)]);
                                    }),
                                  ],
                                ),
                        ),
                      ),
                    ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _plTile(String title, String val, Color color, {bool bold = false}) {
    return ListTile(title: Text(title, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.bold : FontWeight.normal)), trailing: Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)));
  }
}
