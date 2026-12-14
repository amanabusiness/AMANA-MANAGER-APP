import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'amana_db.dart';
import 'reports_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AmanaBusinessApp());
}

Widget _mHdr(String text, {TextAlign align = TextAlign.left}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
      child: Text(text, textAlign: align, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
    );

Widget _mCell(String text, {TextAlign align = TextAlign.left, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
      child: Text(text, textAlign: align, style: TextStyle(fontSize: 11, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    );

class AmanaBusinessApp extends StatefulWidget {
  const AmanaBusinessApp({super.key});
  @override
  State<AmanaBusinessApp> createState() => _AmanaBusinessAppState();
}

class _AmanaBusinessAppState extends State<AmanaBusinessApp> {
  bool _isEnglish = false;

  @override
  void initState() {
    super.initState();
    _loadLang();
  }

  Future<void> _loadLang() async {
    try {
      final s = await AmanaDb.instance.getShopSettings();
      if (mounted) setState(() => _isEnglish = (s['lang'] ?? 'ha') == 'en');
    } catch (_) {}
  }

  Future<void> _toggleLang() async {
    final next = !_isEnglish;
    setState(() => _isEnglish = next);
    try {
      await AmanaDb.instance.setSettingRaw('lang', next ? 'en' : 'ha');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppStrings(_isEnglish);
    return MaterialApp(
      title: 'AMANA Business Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0D6E4F),
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF0D6E4F), foregroundColor: Colors.white),
      ),
      home: _RootGate(tr: tr, onToggleLang: _toggleLang),
    );
  }
}

class _RootGate extends StatefulWidget {
  final AppStrings tr;
  final VoidCallback onToggleLang;
  const _RootGate({required this.tr, required this.onToggleLang});
  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  StaffUser? _user;
  @override
  Widget build(BuildContext context) {
    if (_user == null) return PinLockScreen(tr: widget.tr, onToggleLang: widget.onToggleLang, onAuthenticated: (u) => setState(() => _user = u));
    return MainShell(user: _user!, tr: widget.tr, onToggleLang: widget.onToggleLang, onLogout: () => setState(() => _user = null));
  }
}

class PinLockScreen extends StatefulWidget {
  final AppStrings tr;
  final VoidCallback onToggleLang;
  final ValueChanged<StaffUser> onAuthenticated;
  const PinLockScreen({super.key, required this.tr, required this.onToggleLang, required this.onAuthenticated});
  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final _pinCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4) {
      setState(() => _error = widget.tr.t('Shigar da PIN aƙalla lambobi 4', 'Enter at least 4 digits'));
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final user = await AmanaDb.instance.authenticatePin(pin);
      if (!mounted) return;
      if (user == null) {
        setState(() { _error = widget.tr.t('PIN ba daidai ba ne.', 'Invalid PIN.'); _loading = false; });
      } else {
        widget.onAuthenticated(user);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: const Color(0xFF0D6E4F),
        elevation: 0,
        actions: [Padding(padding: const EdgeInsets.only(right: 12), child: ActionChip(avatar: const Icon(Icons.translate, size: 18), label: Text(tr.en ? 'Hausa' : 'English'), onPressed: widget.onToggleLang))],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircleAvatar(radius: 34, backgroundColor: Color(0xFF0D6E4F), child: Icon(Icons.storefront, size: 36, color: Colors.white)),
                  const SizedBox(height: 16),
                  Text(tr.appName, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(tr.subtitle, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(labelText: tr.enterPin, border: const OutlineInputBorder(), counterText: ''),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[const SizedBox(height: 10), Text(_error!, style: const TextStyle(color: Colors.red))],
                  const SizedBox(height: 16),
                  SizedBox(width: double.infinity, height: 48, child: FilledButton.icon(onPressed: _loading ? null : _submit, icon: const Icon(Icons.lock_open), label: Text(_loading ? tr.checking : tr.signIn))),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8)),
                    child: Text(tr.t('PIN na farko na Admin: 1234', 'Default Admin PIN: 1234'), style: const TextStyle(fontSize: 12, color: Color(0xFF1B5E20))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onToggleLang;
  final VoidCallback onLogout;
  const MainShell({super.key, required this.user, required this.tr, required this.onToggleLang, required this.onLogout});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  int _tick = 0;
  void _refresh() => setState(() => _tick++);

  void _openReports() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportsPage(user: widget.user, tr: widget.tr, onChanged: _refresh)));
  }

  void _openAdmin({int initialTab = 0}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AdminSettingsPage(user: widget.user, tr: widget.tr, initialTab: initialTab, onToggleLang: widget.onToggleLang, onChanged: _refresh, onLogout: () { Navigator.of(context).pop(); widget.onLogout(); }),
    ));
  }

  Future<void> _confirmLogout() async {
    final tr = widget.tr;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr.t('Fita (Logout)?', 'Logout?')),
        content: Text(tr.t('Ana so a yi Logout daga asusunka?', 'Do you want to logout?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr.t('A\'a', 'No'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr.t('E, Logout', 'Yes, Logout'))),
        ],
      ),
    );
    if (yes == true) widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final pages = [
      DashboardTab(key: ValueKey('d_${_tick}_${tr.en}'), user: widget.user, tr: tr, onNavigate: (i) => setState(() => _tab = i), onOpenReports: _openReports, onOpenAdmin: (t) => _openAdmin(initialTab: t)),
      InvoiceTab(key: ValueKey('s_${_tick}_${tr.en}'), isSale: true, user: widget.user, tr: tr, onDone: _refresh),
      ItemsTab(key: ValueKey('i_${_tick}_${tr.en}'), user: widget.user, tr: tr, onChanged: _refresh),
      PurchaseContainerTab(key: ValueKey('p_${_tick}_${tr.en}'), user: widget.user, tr: tr, onDone: _refresh),
      ClientsTab(key: ValueKey('c_${_tick}_${tr.en}'), user: widget.user, tr: tr, onChanged: _refresh),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async { if (!didPop) await _confirmLogout(); },
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr.appName, style: const TextStyle(fontSize: 15)),
            Text('${widget.user.name} • ${widget.user.role.label}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
          actions: [
            TextButton(onPressed: widget.onToggleLang, style: TextButton.styleFrom(foregroundColor: Colors.white), child: Text(tr.en ? 'HA' : 'EN', style: const TextStyle(fontWeight: FontWeight.bold))),
            IconButton(tooltip: tr.reports, icon: const Icon(Icons.bar_chart), onPressed: _openReports),
            IconButton(icon: const Icon(Icons.settings), onPressed: () => _openAdmin(initialTab: 0)),
            IconButton(icon: const Icon(Icons.logout), onPressed: _confirmLogout),
          ],
        ),
        body: pages[_tab],
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.dashboard), label: tr.tabHome),
            NavigationDestination(icon: const Icon(Icons.point_of_sale), label: tr.tabSales),
            NavigationDestination(icon: const Icon(Icons.inventory_2), label: tr.tabItems),
            NavigationDestination(icon: const Icon(Icons.shopping_cart), label: tr.tabPurchase),
            NavigationDestination(icon: const Icon(Icons.people), label: tr.tabClients),
          ],
        ),
      ),
    );
  }
}

class DashboardTab extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final ValueChanged<int> onNavigate;
  final VoidCallback onOpenReports;
  final ValueChanged<int> onOpenAdmin;
  const DashboardTab({super.key, required this.user, required this.tr, required this.onNavigate, required this.onOpenReports, required this.onOpenAdmin});
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  DashboardSummary? _s;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await AmanaDb.instance.getDashboardSummary();
    if (mounted) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final s = _s;
    if (s == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        Wrap(spacing: 10, runSpacing: 10, children: [
          _card(tr.t('Cinikin Yau', 'Today Sales'), fmtMoney(s.todaySales), Icons.trending_up, const Color(0xFF0D6E4F)),
          if (widget.user.role != StaffRole.cashier) _card(tr.t('Ribar Yau (WAC)', 'Today Profit'), fmtMoney(s.todayProfit), Icons.monetization_on, Colors.blue.shade700),
          _card(tr.t('Kashe Kuɗin Yau', 'Today Expenses'), fmtMoney(s.todayExpenses), Icons.receipt_long, Colors.orange.shade800),
          _card(tr.t('Bashin Kwastomomi', 'Client Debt'), fmtMoney(s.totalReceivables), Icons.people_alt, Colors.red.shade700),
          _card(tr.t('Bashin Suppliers', 'Supplier Debt'), fmtMoney(s.totalPayables), Icons.local_shipping, Colors.purple.shade700),
          _card(tr.t('Ƙananan Kaya', 'Low Stock'), '${s.lowStockCount}', Icons.warning_amber, Colors.amber.shade800),
        ]),
        const SizedBox(height: 16),
        Text(tr.t('Ayyuka Masu Sauri', 'Quick Actions'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.2,
          children: [
            FilledButton.icon(onPressed: () => widget.onNavigate(1), icon: const Icon(Icons.point_of_sale), label: const Text('Add Sales')),
            FilledButton.tonalIcon(onPressed: () => widget.onNavigate(2), icon: const Icon(Icons.add_box), label: const Text('Add Items')),
            FilledButton.tonalIcon(onPressed: () => widget.onNavigate(3), icon: const Icon(Icons.shopping_cart_checkout), label: const Text('Add Purchase')),
            FilledButton.tonalIcon(onPressed: () => widget.onNavigate(4), icon: const Icon(Icons.person_add), label: const Text('Add Client')),
            FilledButton.tonalIcon(onPressed: widget.onOpenReports, icon: const Icon(Icons.bar_chart), label: Text(tr.reports)),
            OutlinedButton.icon(onPressed: () => widget.onOpenAdmin(0), icon: const Icon(Icons.money_off), label: Text(tr.t('Kashe Kuɗi', 'Expenses'))),
            OutlinedButton.icon(onPressed: () => widget.onOpenAdmin(2), icon: const Icon(Icons.cloud_sync), label: Text('Sync (${s.pendingSyncCount})')),
            OutlinedButton.icon(onPressed: () => widget.onOpenAdmin(1), icon: const Icon(Icons.badge), label: Text(tr.t('Ma\'aikata', 'Staff'))),
          ],
        ),
      ]),
    );
  }

  Widget _card(String t, String v, IconData i, Color c) {
    final w = (MediaQuery.of(context).size.width - 38) / 2;
    return SizedBox(
      width: w < 150 ? double.infinity : w,
      child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, color: c, size: 22),
        const SizedBox(height: 8),
        Text(t, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        Text(v, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: c)),
      ]))),
    );
  }
}

class PurchaseContainerTab extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onDone;
  const PurchaseContainerTab({super.key, required this.user, required this.tr, required this.onDone});
  @override
  State<PurchaseContainerTab> createState() => _PurchaseContainerTabState();
}

class _PurchaseContainerTabState extends State<PurchaseContainerTab> {
  int _sub = 0;
  List<Supplier> _suppliers = [];

  @override
  void initState() {
    super.initState();
    _loadSup();
  }

  Future<void> _loadSup() async {
    final s = await AmanaDb.instance.getSuppliers();
    if (mounted) setState(() => _suppliers = s);
  }

  Future<void> _supplierDialog({Supplier? existing}) async {
    final tr = widget.tr;
    StaffUser actor = widget.user;
    if (existing != null) {
      final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Gyara Supplier', 'PIN to Edit Supplier'));
      if (adm == null || !mounted) return;
      actor = adm;
    }
    final n = TextEditingController(text: existing?.name ?? '');
    final p = TextEditingController(text: existing?.phone ?? '');
    final a = TextEditingController(text: existing?.address ?? '');
    final b = TextEditingController(text: existing != null && existing.balanceOwed > 0 ? existing.balanceOwed.toStringAsFixed(0) : '');
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Add Supplier' : '${tr.edit}: ${existing.name}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: InputDecoration(labelText: tr.t('Suna', 'Name'))),
        TextField(controller: p, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr.t('Waya', 'Phone'))),
        TextField(controller: a, decoration: InputDecoration(labelText: tr.t('Adireshi', 'Address'))),
        if (existing != null) TextField(controller: b, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Bashi (Balance)', 'Balance Owed'), hintText: '0')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          if (n.text.trim().isEmpty) return;
          await AmanaDb.instance.saveSupplier(Supplier(id: existing?.id, name: n.text.trim(), phone: p.text.trim(), address: a.text.trim(), balanceOwed: existing != null ? parseNum(b.text) : 0, createdAt: existing?.createdAt ?? DateTime.now().toIso8601String()), actor);
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          await _loadSup();
          widget.onDone();
        }, child: Text(tr.save)),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final totSupDebt = _suppliers.fold<double>(0, (s, x) => s + x.balanceOwed);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
        child: SegmentedButton<int>(
          segments: const [ButtonSegment(value: 0, label: Text('Add Purchase')), ButtonSegment(value: 1, label: Text('Suppliers'))],
          selected: {_sub},
          onSelectionChanged: (s) => setState(() => _sub = s.first),
        ),
      ),
      Expanded(
        child: _sub == 0
            ? InvoiceTab(isSale: false, user: widget.user, tr: tr, onDone: () { _loadSup(); widget.onDone(); })
            : Scaffold(
                floatingActionButton: FloatingActionButton.extended(onPressed: () => _supplierDialog(), icon: const Icon(Icons.person_add), label: const Text('Add Supplier')),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 80),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.print),
                      label: Text(tr.t('Preview / Print Suppliers (${_suppliers.length})', 'Preview / Print Suppliers (${_suppliers.length})')),
                      onPressed: () => showReportPreview(
                        context, tr, title: 'SUPPLIERS REPORT',
                        headers: ['S/N', 'Supplier Name', 'Phone', 'Owed (NGN)'],
                        rows: _suppliers.asMap().entries.map((e) => ['${e.key + 1}', e.value.name, e.value.phone, fmtPlainMoney(e.value.balanceOwed)]).toList(),
                        summaryLines: [(label: 'Total Supplier Balance:', value: fmtMoney(totSupDebt), bold: true)],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_suppliers.isNotEmpty)
                      Table(
                        border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                        columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(3.0), 2: FlexColumnWidth(2.2), 3: FlexColumnWidth(0.9)},
                        children: [
                          TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_mHdr('S/N', align: TextAlign.center), _mHdr('Supplier'), _mHdr('Owed', align: TextAlign.right), _mHdr('')]),
                          ..._suppliers.asMap().entries.map((e) {
                            final s = e.value;
                            return TableRow(children: [
                              _mCell('${e.key + 1}', align: TextAlign.center),
                              _mCell('${s.name}\n${s.phone}', bold: true),
                              _mCell(fmtMoney(s.balanceOwed), align: TextAlign.right),
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                onSelected: (v) async {
                                  if (v == 'pay') {
                                    final c = TextEditingController();
                                    await showDialog(context: context, builder: (ctx) => AlertDialog(title: Text('Pay ${s.name}'), content: TextField(controller: c, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount', hintText: '0')), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)), FilledButton(onPressed: () async { await AmanaDb.instance.paySupplier(supplierId: s.id!, amount: parseNum(c.text), actor: widget.user); if (!ctx.mounted) return; Navigator.pop(ctx); await _loadSup(); widget.onDone(); }, child: const Text('Pay'))]));
                                  } else if (v == 'edit') {
                                    await _supplierDialog(existing: s);
                                  } else if (v == 'del') {
                                    final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Goge Supplier', 'PIN to Delete Supplier'));
                                    if (adm != null) { await AmanaDb.instance.deleteSupplier(supplierId: s.id!, actor: adm); await _loadSup(); widget.onDone(); }
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (s.balanceOwed > 0) PopupMenuItem(value: 'pay', child: Text(tr.t('Biya Bashi', 'Pay'))),
                                  PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))),
                                  PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red))),
                                ],
                              ),
                            ]);
                          }),
                        ],
                      ),
                  ]),
                ),
              ),
      ),
    ]);
  }
}

class InvoiceTab extends StatefulWidget {
  final bool isSale;
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onDone;
  const InvoiceTab({super.key, required this.isSale, required this.user, required this.tr, required this.onDone});
  @override
  State<InvoiceTab> createState() => _InvoiceTabState();
}

class _InvoiceTabState extends State<InvoiceTab> {
  final List<CartLine> _cart = [];
  List<Product> _itemSuggestions = [];
  Map<String, String> _shop = {};

  final _partyCtrl = TextEditingController();
  final _invCtrl = TextEditingController();
  final _itemCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _discCtrl = TextEditingController();
  final _paidCtrl = TextEditingController();

  Customer? _selClient;
  Supplier? _selSupplier;
  Product? _selProd;
  DateTime? _date;
  String _method = 'Cash';
  bool _recvNow = true;

  SaleRecord? _savedSale;
  List<SaleItemRecord> _savedSaleItems = [];
  PurchaseOrderRecord? _savedPo;
  List<PurchaseOrderItemRecord> _savedPoItems = [];

  bool get _isSaved => widget.isSale ? _savedSale != null : _savedPo != null;
  String get _dateFmt => _shop['date_format'] ?? 'dd/MM/yyyy HH:mm';

  @override
  void initState() {
    super.initState();
    _initMeta();
  }

  Future<void> _initMeta() async {
    final shop = await AmanaDb.instance.getShopSettings();
    final nextInv = await AmanaDb.instance.getNextInvoiceNo(isSale: widget.isSale);
    if (mounted) {
      setState(() {
        _shop = shop;
        _invCtrl.text = nextInv;
      });
    }
  }

  @override
  void dispose() {
    _partyCtrl.dispose();
    _invCtrl.dispose();
    _itemCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _discCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  double get _subTotal => _cart.fold(0, (s, l) => s + (widget.isSale ? l.lineTotal : l.lineCostTotal));
  double get _disc => widget.isSale ? parseNum(_discCtrl.text) : 0.0;
  double get _grandTotal => (_subTotal - _disc) < 0 ? 0.0 : (_subTotal - _disc);
  double get _paidAmount => parseNum(_paidCtrl.text);
  double get _remainingBalance => _grandTotal - _paidAmount;

  Future<void> _pickParty() async {
    final tr = widget.tr;
    if (widget.isSale) {
      var list = await AmanaDb.instance.getCustomers();
      if (!mounted) return;
      final picked = await showDialog<Customer>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
          title: Text(tr.t('Zaɓi Client', 'Select Client')),
          content: SizedBox(width: double.maxFinite, height: 300, child: Column(children: [
            TextField(autofocus: true, decoration: InputDecoration(hintText: tr.t('Nemo...', 'Search...'), prefixIcon: const Icon(Icons.search), isDense: true, border: const OutlineInputBorder()), onChanged: (v) async {
              final r = await AmanaDb.instance.getCustomers(query: v);
              if (ctx.mounted) setD(() => list = r);
            }),
            const SizedBox(height: 8),
            Expanded(child: ListView(children: list.map((c) => ListTile(title: Text(c.name), subtitle: Text('${c.phone} • ${fmtMoney(c.balanceDue)}'), onTap: () => Navigator.pop(ctx, c))).toList())),
          ])),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel))],
        )),
      );
      if (picked != null && mounted) setState(() { _selClient = picked; _partyCtrl.text = picked.name; });
    } else {
      var list = await AmanaDb.instance.getSuppliers();
      if (!mounted) return;
      final picked = await showDialog<Supplier>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
          title: Text(tr.t('Zaɓi Supplier', 'Select Supplier')),
          content: SizedBox(width: double.maxFinite, height: 300, child: Column(children: [
            TextField(autofocus: true, decoration: InputDecoration(hintText: tr.t('Nemo...', 'Search...'), prefixIcon: const Icon(Icons.search), isDense: true, border: const OutlineInputBorder()), onChanged: (v) async {
              final r = await AmanaDb.instance.getSuppliers(query: v);
              if (ctx.mounted) setD(() => list = r);
            }),
            const SizedBox(height: 8),
            Expanded(child: ListView(children: list.map((s) => ListTile(title: Text(s.name), subtitle: Text('${s.phone} • ${fmtMoney(s.balanceOwed)}'), onTap: () => Navigator.pop(ctx, s))).toList())),
          ])),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel))],
        )),
      );
      if (picked != null && mounted) setState(() { _selSupplier = picked; _partyCtrl.text = picked.name; });
    }
  }

  Future<void> _pickItemDialog() async {
    final tr = widget.tr;
    var list = await AmanaDb.instance.getProducts();
    if (!mounted) return;
    final p = await showDialog<Product>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
        title: Text(tr.t('Nemo Kaya', 'Search Item')),
        content: SizedBox(width: double.maxFinite, height: 300, child: Column(children: [
          TextField(autofocus: true, decoration: InputDecoration(hintText: tr.t('Sunan kaya...', 'Item name...'), prefixIcon: const Icon(Icons.search), isDense: true, border: const OutlineInputBorder()), onChanged: (v) async {
            final r = await AmanaDb.instance.getProducts(query: v);
            if (ctx.mounted) setD(() => list = r);
          }),
          const SizedBox(height: 8),
          Expanded(child: ListView.builder(itemCount: list.length, itemBuilder: (_, i) {
            final item = list[i];
            return ListTile(title: Text(item.name), subtitle: Text('${fmtQty(item.stockQty)} ${item.unit} • ${fmtMoney(widget.isSale ? item.sellPrice : item.wacCost)}'), onTap: () => Navigator.pop(ctx, item));
          })),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel))],
      )),
    );
    if (p != null && mounted) _fillItem(p);
  }

  void _fillItem(Product p) {
    final pr = widget.isSale ? p.sellPrice : p.wacCost;
    setState(() {
      _selProd = p;
      _itemCtrl.text = p.name;
      _priceCtrl.text = pr > 0 ? pr.toStringAsFixed(0) : '';
      _itemSuggestions = [];
    });
  }

  Future<void> _addLine() async {
    if (_isSaved) return;
    final tr = widget.tr;
    final name = _itemCtrl.text.trim();
    final qty = parseNum(_qtyCtrl.text);
    final price = parseNum(_priceCtrl.text);
    if (name.isEmpty || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.t('Shigar da sunan kaya da Qty!', 'Enter item name and Qty!'))));
      return;
    }
    final prod = _selProd ?? Product(id: 0, sku: 'NEW', name: name, unit: 'pcs', stockQty: 999999, wacCost: price, sellPrice: price, updatedAt: '');
    if (widget.isSale && prod.id != null && prod.id! > 0) {
      final used = _cart.where((c) => c.product.id == prod.id).fold<double>(0, (s, c) => s + c.qty);
      if (used + qty > prod.stockQty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.t('Kayan sun gaza a sito (${fmtQty(prod.stockQty)})!', 'Exceeds stock (${fmtQty(prod.stockQty)})!'))));
        return;
      }
      if (prod.minSellPrice > 0 && price < prod.minSellPrice) {
        final adm = await verifyAdminPinDialog(context, tr, title: tr.t('Ƙasa da Minimum (${fmtMoney(prod.minSellPrice)})! Admin PIN', 'Below Min Price (${fmtMoney(prod.minSellPrice)})! Admin PIN'));
        if (adm == null || !mounted) return;
      }
    }
    setState(() {
      _cart.add(CartLine(product: prod, qty: qty, unitPrice: widget.isSale ? price : (prod.sellPrice > 0 ? prod.sellPrice : price), unitCost: widget.isSale ? prod.wacCost : price));
      _selProd = null;
      _itemCtrl.clear();
      _qtyCtrl.clear();
      _priceCtrl.clear();
      _itemSuggestions = [];
    });
  }

  Future<void> _editRow(int i) async {
    if (_isSaved) return;
    final tr = widget.tr;
    final l = _cart[i];
    final pVal = widget.isSale ? l.unitPrice : l.unitCost;
    final qCtrl = TextEditingController(text: fmtQty(l.qty));
    final pCtrl = TextEditingController(text: pVal > 0 ? pVal.toStringAsFixed(0) : '');
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text('${i + 1}. ${l.product.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: qCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty')),
        TextField(controller: pCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.isSale ? 'Price' : 'Cost', hintText: '0')),
      ]),
      actions: [
        TextButton(style: TextButton.styleFrom(foregroundColor: Colors.red), onPressed: () { setState(() => _cart.removeAt(i)); Navigator.pop(ctx); }, child: Text(tr.t('Goge', 'Remove'))),
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          final q = parseNum(qCtrl.text), p = parseNum(pCtrl.text);
          if (q <= 0) return;
          if (widget.isSale && l.product.minSellPrice > 0 && p < l.product.minSellPrice) {
            final adm = await verifyAdminPinDialog(ctx, tr, title: tr.t('Ƙasa da Minimum (${fmtMoney(l.product.minSellPrice)})! Admin PIN', 'Below Min Price! Admin PIN'));
            if (adm == null || !ctx.mounted) return;
          }
          setState(() { l.qty = q; if (widget.isSale) l.unitPrice = p; else l.unitCost = p; });
          if (ctx.mounted) Navigator.pop(ctx);
        }, child: Text(tr.save)),
      ],
    ));
  }

  Future<void> _saveInvoice() async {
    final tr = widget.tr;
    final partyName = _partyCtrl.text.trim();
    if (partyName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text(widget.isSale ? tr.t('Dole ne a shigar da sunan Client kafin a ajiye!', 'Enter Client Name before saving!') : tr.t('Dole ne a shigar da sunan Supplier kafin a ajiye!', 'Enter Supplier Name before saving!'))));
      return;
    }
    if (_date == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text(tr.t('Dole ne a zaɓi Date kafin a ajiye Invoice!', 'Select Date before saving Invoice!'))));
      return;
    }
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text(tr.t('Saka aƙalla kaya guda ɗaya!', 'Add at least one item!'))));
      return;
    }
    try {
      if (widget.isSale) {
        final res = await AmanaDb.instance.checkoutSale(cart: List.from(_cart), discount: _disc, amountPaid: _paidAmount, paymentMethod: _method, customer: _selClient, clientName: partyName, saleDate: _date, invoiceNo: _invCtrl.text, actor: widget.user);
        if (!mounted) return;
        setState(() { _savedSale = res.sale; _savedSaleItems = res.items; });
      } else {
        final res = await AmanaDb.instance.createPurchaseOrder(supplier: _selSupplier, supplierName: partyName, items: List.from(_cart), amountPaid: _paidAmount, receiveNow: _recvNow, purchaseDate: _date, invoiceNo: _invCtrl.text, actor: widget.user);
        if (!mounted) return;
        setState(() { _savedPo = res.po; _savedPoItems = res.items; });
      }
      widget.onDone();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: const Color(0xFF0D6E4F), content: Text(tr.t('An ajiye Invoice! Danna Preview/Print don dubawa ko bugawa.', 'Invoice saved! Tap Preview/Print.'))));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: Colors.red, content: Text('$e')));
    }
  }

  Future<void> _resetNewInvoice() async {
    final nextInv = await AmanaDb.instance.getNextInvoiceNo(isSale: widget.isSale);
    if (!mounted) return;
    setState(() {
      _cart.clear();
      _partyCtrl.clear();
      _selClient = null;
      _selSupplier = null;
      _selProd = null;
      _itemCtrl.clear();
      _qtyCtrl.clear();
      _priceCtrl.clear();
      _discCtrl.clear();
      _paidCtrl.clear();
      _date = null;
      _method = 'Cash';
      _savedSale = null;
      _savedSaleItems = [];
      _savedPo = null;
      _savedPoItems = [];
      _invCtrl.text = nextInv;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final logo = buildShopLogoWidget(_shop, size: 36);
    final rem = _remainingBalance;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(
          elevation: 2,
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: const Color(0xFFE8F5E9),
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Row(children: [
                    if (logo != null) Padding(padding: const EdgeInsets.only(right: 8), child: logo),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.isSale ? 'SALES INVOICE' : 'PURCHASE INVOICE', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0D6E4F))),
                      Text('Cashier: ${widget.user.name}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    ]),
                  ]),
                  SizedBox(width: 135, child: TextField(controller: _invCtrl, enabled: !_isSaved, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold), decoration: const InputDecoration(labelText: 'Invoice', border: OutlineInputBorder(), isDense: true, filled: true, fillColor: Colors.white))),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _partyCtrl,
                      enabled: !_isSaved,
                      onChanged: (_) => setState(() { _selClient = null; _selSupplier = null; }),
                      decoration: InputDecoration(
                        labelText: widget.isSale ? tr.t('Sunan Client *', 'Client Name *') : tr.t('Sunan Supplier *', 'Supplier Name *'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        suffixIcon: _isSaved ? null : IconButton(icon: const Icon(Icons.search, color: Color(0xFF0D6E4F)), onPressed: _pickParty),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: InkWell(
                      onTap: _isSaved ? null : () async {
                        final dt = await pickDateTime(context, _date ?? DateTime.now());
                        if (dt != null && mounted) setState(() => _date = dt);
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Date *',
                          border: const OutlineInputBorder(),
                          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: _date == null ? Colors.red : Colors.grey)),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                        ),
                        child: Text(
                          _date == null ? tr.t('Zaɓi Date', 'Select Date') : fmtDateTime(_date!, _dateFmt),
                          style: TextStyle(fontSize: 11, color: _date == null ? Colors.red : Colors.black87, fontWeight: _date == null ? FontWeight.bold : FontWeight.normal),
                        ),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
            Table(
              border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
              columnWidths: const {0: FlexColumnWidth(0.9), 1: FlexColumnWidth(3.5), 2: FlexColumnWidth(1.3), 3: FlexColumnWidth(2.1), 4: FlexColumnWidth(2.3)},
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFF0D6E4F)),
                  children: [_mHdr('S/N', align: TextAlign.center), _mHdr('Item'), _mHdr('Qty', align: TextAlign.center), _mHdr(widget.isSale ? 'Price' : 'Cost', align: TextAlign.right), _mHdr('Total', align: TextAlign.right)],
                ),
                ..._cart.asMap().entries.map((e) {
                  final i = e.key;
                  final l = e.value;
                  final p = widget.isSale ? l.unitPrice : l.unitCost;
                  return TableRow(children: [
                    TableRowInkWell(onTap: () => _editRow(i), child: _mCell('${i + 1}', align: TextAlign.center)),
                    TableRowInkWell(onTap: () => _editRow(i), child: _mCell(l.product.name, bold: true)),
                    TableRowInkWell(onTap: () => _editRow(i), child: _mCell(fmtQty(l.qty), align: TextAlign.center)),
                    TableRowInkWell(onTap: () => _editRow(i), child: _mCell(fmtPlainMoney(p), align: TextAlign.right)),
                    TableRowInkWell(onTap: () => _editRow(i), child: _mCell(fmtPlainMoney(l.qty * p), align: TextAlign.right, bold: true)),
                  ]);
                }),
              ],
            ),
            if (_cart.isEmpty)
              Padding(padding: const EdgeInsets.all(10), child: Text(tr.t('Shigar da sunan kaya, Qty da farashi a ƙasa.', 'Enter Item name, Qty & Price below.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 12))),
            if (!_isSaved)
              Container(
                color: const Color(0xFFF7F9F8),
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  TextField(
                    controller: _itemCtrl,
                    onChanged: (v) async {
                      _selProd = null;
                      if (v.trim().isEmpty) { setState(() => _itemSuggestions = []); return; }
                      final r = await AmanaDb.instance.getProducts(query: v);
                      if (mounted) setState(() => _itemSuggestions = r.take(4).toList());
                    },
                    decoration: InputDecoration(
                      labelText: tr.t('Sunan Kaya (rubuta ko 🔍)', 'Item Name (type or 🔍)'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      suffixIcon: IconButton(icon: const Icon(Icons.search, color: Color(0xFF0D6E4F)), onPressed: _pickItemDialog),
                    ),
                  ),
                  if (_itemSuggestions.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey.shade300)),
                      child: Column(children: _itemSuggestions.map((p) => ListTile(dense: true, title: Text(p.name, style: const TextStyle(fontSize: 13)), subtitle: Text('${fmtQty(p.stockQty)} • ${fmtMoney(widget.isSale ? p.sellPrice : p.wacCost)}${p.minSellPrice > 0 && widget.isSale ? " (Min: ${fmtMoney(p.minSellPrice)})" : ""}', style: const TextStyle(fontSize: 11)), onTap: () => _fillItem(p))).toList()),
                    ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(flex: 2, child: TextField(controller: _qtyCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Qty', hintText: '0', border: OutlineInputBorder(), isDense: true, filled: true, fillColor: Colors.white))),
                    const SizedBox(width: 8),
                    Expanded(flex: 3, child: TextField(controller: _priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: widget.isSale ? 'Price (₦)' : 'Cost (₦)', hintText: '0', border: const OutlineInputBorder(), isDense: true, filled: true, fillColor: Colors.white))),
                    const SizedBox(width: 8),
                    FilledButton.icon(onPressed: _addLine, icon: const Icon(Icons.add, size: 18), label: Text(tr.t('Ƙara', 'Add'))),
                  ]),
                ]),
              ),
            Container(
              color: const Color(0xFFE8F5E9),
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(tr.t('Jimillar Kuɗi (Total):', 'Total Amount:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text(fmtMoney(_grandTotal), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF0D6E4F))),
                ]),
                const SizedBox(height: 8),
                if (widget.isSale && !_isSaved)
                  Wrap(
                    spacing: 6,
                    children: ['Cash', 'Transfer', 'POS Card', 'Credit'].map((m) => ChoiceChip(
                      label: Text(m == 'Credit' ? tr.t('Bashi', 'Credit') : m, style: const TextStyle(fontSize: 11)),
                      selected: _method == m,
                      onSelected: (_) => setState(() {
                        _method = m;
                        if (m == 'Credit') _paidCtrl.clear();
                      }),
                    )).toList(),
                  ),
                const SizedBox(height: 6),
                Row(children: [
                  if (widget.isSale) ...[
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _discCtrl,
                        enabled: !_isSaved,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tr.t('Ragi', 'Discount'), hintText: '0', border: const OutlineInputBorder(), isDense: true, filled: true, fillColor: Colors.white),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _paidCtrl,
                      enabled: !_isSaved,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr.t('Paid Amount (₦)', 'Paid Amount (₦)'),
                        hintText: '0',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        suffixIcon: _isSaved ? null : TextButton(onPressed: () => setState(() => _paidCtrl.text = _grandTotal > 0 ? _grandTotal.toStringAsFixed(0) : ''), child: const Text('Full', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ]),
                if (!widget.isSale)
                  SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(tr.t('Karɓi kaya nan take (WAC)', 'Receive Stock Now (WAC)'), style: const TextStyle(fontSize: 12)), value: _recvNow, onChanged: _isSaved ? null : (v) => setState(() => _recvNow = v)),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(tr.t('Remaining Balance:', 'Remaining Balance:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(fmtMoney(rem), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: rem > 0 ? Colors.red : (rem < 0 ? Colors.blue.shade700 : const Color(0xFF0D6E4F)))),
                ]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        if (!_isSaved)
          SizedBox(height: 48, child: FilledButton.icon(icon: const Icon(Icons.save), label: Text(tr.t('Ajiye Invoice (Save)', 'Save Invoice')), onPressed: _saveInvoice))
        else ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF0D6E4F))),
            child: Text(tr.t('✅ An ajiye Invoice! Danna Preview/Print don dubawa ko screenshot.', '✅ Invoice Saved! Tap Preview/Print to review, screenshot or print.'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D6E4F))),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                icon: const Icon(Icons.visibility),
                label: Text(tr.t('Duba / Print Invoice', 'Preview / Print')),
                onPressed: () => showPdfDialog(context, tr, isSale: widget.isSale, sale: _savedSale, saleItems: _savedSaleItems, po: _savedPo, poItems: _savedPoItems, cashierName: widget.user.name),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(icon: const Icon(Icons.add), label: Text(tr.t('Sabon Invoice', 'New')), onPressed: _resetNewInvoice),
          ]),
        ],
      ]),
    );
  }
}

class ItemsTab extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onChanged;
  const ItemsTab({super.key, required this.user, required this.tr, required this.onChanged});
  @override
  State<ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends State<ItemsTab> {
  List<Product> _products = [];
  String _query = '';
  bool get _canEdit => widget.user.role != StaffRole.cashier;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await AmanaDb.instance.getProducts(query: _query);
    if (mounted) setState(() => _products = p);
  }

  Future<void> _itemDialog({Product? existing}) async {
    final tr = widget.tr;
    StaffUser actor = widget.user;
    if (existing != null) {
      final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Gyara Kaya', 'PIN to Edit Item'));
      if (adm == null || !mounted) return;
      actor = adm;
    }
    final sku = TextEditingController(text: existing?.sku ?? 'SKU-${DateTime.now().millisecondsSinceEpoch % 10000}');
    final name = TextEditingController(text: existing?.name ?? '');
    final unit = TextEditingController(text: existing?.unit ?? 'pcs');
    final qty = TextEditingController(text: existing != null && existing.stockQty > 0 ? fmtQty(existing.stockQty) : '');
    final cost = TextEditingController(text: existing != null && existing.wacCost > 0 ? existing.wacCost.toStringAsFixed(0) : '');
    final sell = TextEditingController(text: existing != null && existing.sellPrice > 0 ? existing.sellPrice.toStringAsFixed(0) : '');
    final minSell = TextEditingController(text: existing != null && existing.minSellPrice > 0 ? existing.minSellPrice.toStringAsFixed(0) : '');

    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Add Items' : '${tr.edit}: ${existing.name}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: sku, decoration: const InputDecoration(labelText: 'SKU')),
        TextField(controller: name, decoration: InputDecoration(labelText: tr.t('Sunan Kaya', 'Item Name'))),
        TextField(controller: unit, decoration: const InputDecoration(labelText: 'Unit')),
        TextField(controller: qty, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Adadi (Stock)', 'Stock Qty'), hintText: '0')),
        TextField(controller: cost, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Purchase Price (Cost)', 'Purchase Price'), hintText: '0', suffixIcon: IconButton(icon: const Icon(Icons.backspace_outlined, size: 18), onPressed: () => cost.clear()))),
        TextField(controller: sell, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Sale Price', 'Sale Price'), hintText: '0', suffixIcon: IconButton(icon: const Icon(Icons.backspace_outlined, size: 18), onPressed: () => sell.clear()))),
        TextField(controller: minSell, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Minimum Sale Price', 'Minimum Sale Price'), hintText: '0', suffixIcon: IconButton(icon: const Icon(Icons.backspace_outlined, size: 18), onPressed: () => minSell.clear()))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          await AmanaDb.instance.saveProduct(Product(id: existing?.id, sku: sku.text.trim(), name: name.text.trim(), unit: unit.text.trim().isEmpty ? 'pcs' : unit.text.trim(), stockQty: parseNum(qty.text), wacCost: parseNum(cost.text), sellPrice: parseNum(sell.text), minSellPrice: parseNum(minSell.text), updatedAt: DateTime.now().toIso8601String()), actor);
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          await _load();
          widget.onChanged();
        }, child: Text(tr.save)),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final totalStockVal = _products.fold<double>(0, (s, p) => s + (p.stockQty * p.sellPrice));
    return Scaffold(
      floatingActionButton: _canEdit ? FloatingActionButton.extended(onPressed: () => _itemDialog(), icon: const Icon(Icons.add), label: const Text('Add Items')) : null,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 80),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(decoration: InputDecoration(hintText: tr.t('Nemo kaya...', 'Search items...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _query = v; _load(); }),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.print),
            label: Text(tr.t('Preview / Print Items (${_products.length})', 'Preview / Print Items (${_products.length})')),
            onPressed: () => showReportPreview(
              context, tr, title: 'ITEMS INVENTORY REPORT',
              headers: ['S/N', 'Item', 'Qty', 'Buy/Sale', 'Min'],
              rows: _products.asMap().entries.map((e) => ['${e.key + 1}', e.value.name, fmtQty(e.value.stockQty), '${fmtPlainMoney(e.value.wacCost)}\n${fmtPlainMoney(e.value.sellPrice)}', fmtPlainMoney(e.value.minSellPrice)]).toList(),
              summaryLines: [(label: 'Total Stock Sale Value:', value: fmtMoney(totalStockVal), bold: true)],
            ),
          ),
          const SizedBox(height: 8),
          if (_products.isNotEmpty)
            Table(
              border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
              columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(2.6), 2: FlexColumnWidth(1.2), 3: FlexColumnWidth(2.2), 4: FlexColumnWidth(0.9)},
              children: [
                TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_mHdr('S/N', align: TextAlign.center), _mHdr('Item'), _mHdr('Qty', align: TextAlign.center), _mHdr('Buy/Sale', align: TextAlign.right), _mHdr('')]),
                ..._products.asMap().entries.map((e) {
                  final p = e.value;
                  return TableRow(children: [
                    _mCell('${e.key + 1}', align: TextAlign.center),
                    _mCell('${p.name}\nMin: ${fmtPlainMoney(p.minSellPrice)}', bold: true),
                    _mCell('${fmtQty(p.stockQty)}\n${p.unit}', align: TextAlign.center),
                    _mCell('${fmtPlainMoney(p.wacCost)}\n${fmtPlainMoney(p.sellPrice)}', align: TextAlign.right),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      onSelected: (v) async {
                        if (v == 'edit') {
                          await _itemDialog(existing: p);
                        } else if (v == 'del') {
                          final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Goge Kaya', 'PIN to Delete Item'));
                          if (adm != null) { await AmanaDb.instance.deleteProduct(productId: p.id!, actor: adm); await _load(); widget.onChanged(); }
                        }
                      },
                      itemBuilder: (_) => [PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))), PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red)))],
                    ),
                  ]);
                }),
              ],
            ),
        ]),
      ),
    );
  }
}

class ClientsTab extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final VoidCallback onChanged;
  const ClientsTab({super.key, required this.user, required this.tr, required this.onChanged});
  @override
  State<ClientsTab> createState() => _ClientsTabState();
}

class _ClientsTabState extends State<ClientsTab> {
  List<Customer> _customers = [];
  List<DebtPaymentRecord> _payments = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await AmanaDb.instance.getCustomers(query: _query);
    final p = await AmanaDb.instance.getDebtPayments();
    if (mounted) setState(() { _customers = c; _payments = p; });
  }

  Future<void> _clientDialog({Customer? existing}) async {
    final tr = widget.tr;
    StaffUser actor = widget.user;
    if (existing != null) {
      final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Gyara Client', 'PIN to Edit Client'));
      if (adm == null || !mounted) return;
      actor = adm;
    }
    final n = TextEditingController(text: existing?.name ?? '');
    final p = TextEditingController(text: existing?.phone ?? '');
    final a = TextEditingController(text: existing?.address ?? '');
    final b = TextEditingController(text: existing != null && existing.balanceDue > 0 ? existing.balanceDue.toStringAsFixed(0) : '');
    await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Add Client' : '${tr.edit}: ${existing.name}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: InputDecoration(labelText: tr.t('Suna', 'Name'))),
        TextField(controller: p, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr.t('Waya', 'Phone'))),
        TextField(controller: a, decoration: InputDecoration(labelText: tr.t('Adireshi', 'Address'))),
        if (existing != null) TextField(controller: b, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Bashi (Balance)', 'Balance Due'), hintText: '0')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
        FilledButton(onPressed: () async {
          if (n.text.trim().isEmpty) return;
          await AmanaDb.instance.saveCustomer(Customer(id: existing?.id, name: n.text.trim(), phone: p.text.trim(), address: a.text.trim(), balanceDue: existing != null ? parseNum(b.text) : 0, createdAt: existing?.createdAt ?? DateTime.now().toIso8601String()), actor);
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          await _load();
          widget.onChanged();
        }, child: Text(tr.save)),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final totDebt = _customers.fold<double>(0, (s, c) => s + c.balanceDue);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _clientDialog(), icon: const Icon(Icons.person_add), label: const Text('Add Client')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 80),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(decoration: InputDecoration(hintText: tr.t('Nemo kwastoma...', 'Search clients...'), prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true), onChanged: (v) { _query = v; _load(); }),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.print),
            label: Text(tr.t('Preview / Print Clients (${_customers.length})', 'Preview / Print Clients (${_customers.length})')),
            onPressed: () => showReportPreview(
              context, tr, title: 'CLIENTS REPORT',
              headers: ['S/N', 'Client Name', 'Phone', 'Debt (NGN)'],
              rows: _customers.asMap().entries.map((e) => ['${e.key + 1}', e.value.name, e.value.phone, fmtPlainMoney(e.value.balanceDue)]).toList(),
              summaryLines: [(label: 'Total Client Debt:', value: fmtMoney(totDebt), bold: true)],
            ),
          ),
          const SizedBox(height: 8),
          if (_customers.isNotEmpty)
            Table(
              border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
              columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(3.0), 2: FlexColumnWidth(2.2), 3: FlexColumnWidth(0.9)},
              children: [
                TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_mHdr('S/N', align: TextAlign.center), _mHdr('Client'), _mHdr('Debt', align: TextAlign.right), _mHdr('')]),
                ..._customers.asMap().entries.map((e) {
                  final c = e.value;
                  return TableRow(children: [
                    _mCell('${e.key + 1}', align: TextAlign.center),
                    _mCell('${c.name}\n${c.phone}', bold: true),
                    _mCell(fmtMoney(c.balanceDue), align: TextAlign.right),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      onSelected: (v) async {
                        if (v == 'pay') {
                          final amt = TextEditingController(), note = TextEditingController();
                          String m = 'Cash';
                          await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
                            title: Text(c.name),
                            content: Column(mainAxisSize: MainAxisSize.min, children: [
                              TextField(controller: amt, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Adadi', 'Amount'), hintText: '0')),
                              Wrap(spacing: 6, children: ['Cash', 'Transfer', 'POS'].map((x) => ChoiceChip(label: Text(x), selected: m == x, onSelected: (_) => setD(() => m = x))).toList()),
                              TextField(controller: note, decoration: InputDecoration(labelText: tr.t('Bayani', 'Note'))),
                            ]),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                              FilledButton(onPressed: () async { await AmanaDb.instance.recordDebtPayment(customerId: c.id!, amount: parseNum(amt.text), method: m, note: note.text, actor: widget.user); if (!ctx.mounted) return; Navigator.pop(ctx); await _load(); widget.onChanged(); }, child: Text(tr.t('Karɓi', 'Collect'))),
                            ],
                          )));
                        } else if (v == 'edit') {
                          await _clientDialog(existing: c);
                        } else if (v == 'del') {
                          final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na Goge Client', 'PIN to Delete Client'));
                          if (adm != null) { await AmanaDb.instance.deleteCustomer(customerId: c.id!, actor: adm); await _load(); widget.onChanged(); }
                        }
                      },
                      itemBuilder: (_) => [
                        if (c.balanceDue > 0) PopupMenuItem(value: 'pay', child: Text(tr.t('Karɓi Bashi', 'Collect Debt'))),
                        PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))),
                        PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red))),
                      ],
                    ),
                  ]);
                }),
              ],
            ),
          if (_payments.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: Text(tr.t('Tarihin Biyan Bashi', 'Debt Payments'), style: const TextStyle(fontWeight: FontWeight.bold))),
            ..._payments.take(10).map((p) => ListTile(dense: true, leading: const Icon(Icons.check_circle, color: Colors.green), title: Text('${p.customerName} • ${fmtMoney(p.amount)}'), subtitle: Text('${p.method} • ${p.staffName}'))),
          ],
        ]),
      ),
    );
  }
}

class AdminSettingsPage extends StatefulWidget {
  final StaffUser user;
  final AppStrings tr;
  final int initialTab;
  final VoidCallback onToggleLang;
  final VoidCallback onChanged;
  final VoidCallback onLogout;
  const AdminSettingsPage({super.key, required this.user, required this.tr, this.initialTab = 0, required this.onToggleLang, required this.onChanged, required this.onLogout});
  @override
  State<AdminSettingsPage> createState() => _AdminSettingsPageState();
}

class _AdminSettingsPageState extends State<AdminSettingsPage> {
  List<ExpenseRecord> _expenses = [];
  List<StaffUser> _staff = [];
  List<AuditLogRecord> _logs = [];
  List<SyncOutboxRecord> _outbox = [];
  List<File> _backups = [];
  Map<String, String> _shop = {};
  bool get _isAdmin => widget.user.role == StaffRole.admin;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final exp = await AmanaDb.instance.getExpenses();
    final staff = await AmanaDb.instance.getStaff();
    final logs = await AmanaDb.instance.getAuditLogs();
    final outbox = await AmanaDb.instance.getOutbox(onlyPending: true);
    final backups = await AmanaDb.instance.listLocalBackups();
    final shop = await AmanaDb.instance.getShopSettings();
    if (mounted) setState(() { _expenses = exp; _staff = staff; _logs = logs; _outbox = outbox; _backups = backups; _shop = shop; });
  }

  Future<void> _pickLogoFromGallery() async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: ImageSource.gallery, maxWidth: 360, imageQuality: 85);
    if (xfile == null) return;
    final bytes = await xfile.readAsBytes();
    final b64 = base64Encode(bytes);
    await AmanaDb.instance.setSettingRaw('shop_logo_b64', b64);
    await _load();
    widget.onChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.tr.t('An saka Logo!', 'Logo saved!'))));
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.tr;
    final logo = buildShopLogoWidget(_shop, size: 42);
    final dateFmt = _shop['date_format'] ?? availableDateFormats.first;

    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr.t('Gudanarwa & Sync', 'Admin & Sync')),
          actions: [TextButton(onPressed: widget.onToggleLang, style: TextButton.styleFrom(foregroundColor: Colors.white), child: Text(tr.en ? 'HA' : 'EN', style: const TextStyle(fontWeight: FontWeight.bold)))],
          bottom: TabBar(isScrollable: true, labelColor: Colors.white, unselectedLabelColor: Colors.white70, tabs: [Tab(text: tr.t('Kashe Kuɗi', 'Expenses')), Tab(text: tr.t('Ma\'aikata', 'Staff')), const Tab(text: 'Backup & Sync'), Tab(text: tr.t('Tarihin Ayyuka', 'Audit'))]),
        ),
        body: TabBarView(children: [
          Scaffold(
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () async {
                String cat = 'Sufuri';
                final desc = TextEditingController(), amt = TextEditingController();
                await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
                  title: Text(tr.t('Kashe Kuɗi', 'Add Expense')),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButton<String>(isExpanded: true, value: cat, items: ['Haya', 'Sufuri', 'Wuta/Fetur', 'Albashi', 'Sauransu'].map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(), onChanged: (v) { if (v != null) setD(() => cat = v); }),
                    TextField(controller: desc, decoration: InputDecoration(labelText: tr.t('Bayani', 'Description'))),
                    TextField(controller: amt, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Adadi', 'Amount'), hintText: '0')),
                  ]),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                    FilledButton(onPressed: () async { await AmanaDb.instance.addExpense(category: cat, description: desc.text, amount: parseNum(amt.text), actor: widget.user); if (!ctx.mounted) return; Navigator.pop(ctx); await _load(); widget.onChanged(); }, child: Text(tr.save)),
                  ],
                )));
              },
              icon: const Icon(Icons.add),
              label: Text(tr.t('Kashe Kuɗi', 'Expense')),
            ),
            body: ListView.builder(padding: const EdgeInsets.only(bottom: 80), itemCount: _expenses.length, itemBuilder: (_, i) => Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: ListTile(title: Text('${i + 1}. ${_expenses[i].category} • ${fmtMoney(_expenses[i].amount)}', style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(_expenses[i].description)))),
          ),
          !_isAdmin
              ? Center(child: Text(tr.noAccess))
              : Scaffold(
                  floatingActionButton: FloatingActionButton.extended(
                    onPressed: () async {
                      final n = TextEditingController(), p = TextEditingController();
                      StaffRole r = StaffRole.cashier;
                      await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
                        title: Text(tr.t('Ƙara Ma\'aikaci', 'Add Staff')),
                        content: Column(mainAxisSize: MainAxisSize.min, children: [
                          TextField(controller: n, decoration: InputDecoration(labelText: tr.t('Suna', 'Name'))),
                          TextField(controller: p, obscureText: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'PIN')),
                          DropdownButton<StaffRole>(isExpanded: true, value: r, items: StaffRole.values.map((x) => DropdownMenuItem(value: x, child: Text(x.label))).toList(), onChanged: (v) { if (v != null) setD(() => r = v); }),
                        ]),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                          FilledButton(onPressed: () async { try { await AmanaDb.instance.addStaff(name: n.text, role: r, pin: p.text, actor: widget.user); if (!ctx.mounted) return; Navigator.pop(ctx); await _load(); } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); } }, child: Text(tr.save)),
                        ],
                      )));
                    },
                    icon: const Icon(Icons.person_add),
                    label: Text(tr.t('Ma\'aikaci', 'Staff')),
                  ),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 80),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.print),
                        label: Text(tr.t('Preview / Print Staff (${_staff.length})', 'Preview / Print Staff (${_staff.length})')),
                        onPressed: () => showReportPreview(context, tr, title: 'STAFF LIST REPORT', headers: ['S/N', 'Name', 'Role', 'Status'], rows: _staff.asMap().entries.map((e) => ['${e.key + 1}', e.value.name, e.value.role.label, e.value.active ? 'Active' : 'Disabled']).toList()),
                      ),
                      const SizedBox(height: 8),
                      if (_staff.isNotEmpty)
                        Table(
                          border: TableBorder.all(color: Colors.grey.shade600, width: 0.8),
                          columnWidths: const {0: FlexColumnWidth(0.8), 1: FlexColumnWidth(3.0), 2: FlexColumnWidth(2.0), 3: FlexColumnWidth(0.9)},
                          children: [
                            TableRow(decoration: const BoxDecoration(color: Color(0xFF0D6E4F)), children: [_mHdr('S/N', align: TextAlign.center), _mHdr('Name'), _mHdr('Role'), _mHdr('')]),
                            ..._staff.asMap().entries.map((e) {
                              final st = e.value;
                              return TableRow(children: [
                                _mCell('${e.key + 1}', align: TextAlign.center),
                                _mCell(st.name, bold: true),
                                _mCell('${st.role.label}\n${st.active ? "Active" : "Off"}'),
                                PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  onSelected: (v) async {
                                    final adm = await verifyAdminPinDialog(context, tr, title: tr.t('PIN na gyaran Ma\'aikaci', 'PIN to Edit/Delete Staff'));
                                    if (adm == null || !mounted) return;
                                    if (v == 'edit') {
                                      final nC = TextEditingController(text: st.name), pC = TextEditingController();
                                      StaffRole role = st.role;
                                      await showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(
                                        title: Text('${tr.edit}: ${st.name}'),
                                        content: Column(mainAxisSize: MainAxisSize.min, children: [
                                          TextField(controller: nC, decoration: InputDecoration(labelText: tr.t('Suna', 'Name'))),
                                          TextField(controller: pC, obscureText: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr.t('Sabon PIN (na zaɓi)', 'New PIN (optional)'))),
                                          DropdownButton<StaffRole>(isExpanded: true, value: role, items: StaffRole.values.map((x) => DropdownMenuItem(value: x, child: Text(x.label))).toList(), onChanged: (val) { if (val != null) setD(() => role = val); }),
                                        ]),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                                          FilledButton(onPressed: () async { if (nC.text.trim().isEmpty) return; await AmanaDb.instance.updateStaff(staffId: st.id!, name: nC.text, role: role, newPin: pC.text, actor: adm); if (!ctx.mounted) return; Navigator.pop(ctx); await _load(); }, child: Text(tr.save)),
                                        ],
                                      )));
                                    } else if (v == 'toggle') {
                                      await AmanaDb.instance.toggleStaffActive(st.id!, !st.active, adm);
                                      await _load();
                                    } else if (v == 'del') {
                                      try { await AmanaDb.instance.deleteStaff(staffId: st.id!, actor: adm); await _load(); } catch (err) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err'))); }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(value: 'edit', child: Text(tr.t('Gyara (Edit - PIN)', 'Edit (PIN)'))),
                                    if (st.id != widget.user.id) ...[
                                      PopupMenuItem(value: 'toggle', child: Text(st.active ? 'Disable (PIN)' : 'Enable (PIN)')),
                                      PopupMenuItem(value: 'del', child: Text(tr.t('Goge (Delete - PIN)', 'Delete (PIN)'), style: const TextStyle(color: Colors.red))),
                                    ],
                                  ],
                                ),
                              ]);
                            }),
                          ],
                        ),
                    ]),
                  ),
                ),
          !_isAdmin
              ? Center(child: Text(tr.noAccess))
              : ListView(padding: const EdgeInsets.all(12), children: [
                  Card(child: ListTile(leading: const Icon(Icons.translate), title: Text(tr.t('Yare (Language)', 'Language')), subtitle: Text(tr.en ? 'English' : 'Hausa'), trailing: FilledButton.tonal(onPressed: widget.onToggleLang, child: Text(tr.en ? 'Hausa' : 'English')))),
                  Card(child: ListTile(
                    leading: logo ?? const Icon(Icons.image),
                    title: Text(tr.t('Logo na Shago (Gallery)', 'Shop Logo (Gallery)')),
                    subtitle: Text(logo == null ? tr.t('Babu logo tukuna', 'No logo set') : tr.t('An saka logo', 'Logo set')),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (logo != null) IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () async { await AmanaDb.instance.setSettingRaw('shop_logo_b64', ''); await _load(); widget.onChanged(); }),
                      FilledButton.tonal(onPressed: _pickLogoFromGallery, child: Text(tr.t('Zaɓi Logo', 'Pick Logo'))),
                    ]),
                  )),
                  Card(child: ListTile(
                    leading: const Icon(Icons.schedule),
                    title: Text(tr.t('Tsarin Date / Time', 'Date / Time Format')),
                    subtitle: DropdownButton<String>(
                      isExpanded: true,
                      value: availableDateFormats.contains(dateFmt) ? dateFmt : availableDateFormats.first,
                      items: availableDateFormats.map((f) => DropdownMenuItem(value: f, child: Text('$f  (${formatAppDate(DateTime.now(), f)})', style: const TextStyle(fontSize: 12)))).toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        await AmanaDb.instance.setSettingRaw('date_format', v);
                        await _load();
                        widget.onChanged();
                      },
                    ),
                  )),
                  Card(child: ListTile(
                    leading: const Icon(Icons.store),
                    title: Text(_shop['shop_name'] ?? 'AMANA'),
                    subtitle: Text('Sync URL: ${(_shop['sync_url'] ?? '').isEmpty ? "-" : _shop['sync_url']}'),
                    trailing: FilledButton.tonal(onPressed: () async {
                      final sn = TextEditingController(text: _shop['shop_name']), sp = TextEditingController(text: _shop['shop_phone']), sa = TextEditingController(text: _shop['shop_address']), su = TextEditingController(text: _shop['sync_url']);
                      await showDialog(context: context, builder: (ctx) => AlertDialog(
                        title: const Text('Shop & Sync'),
                        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          TextField(controller: sn, decoration: const InputDecoration(labelText: 'Shop Name')),
                          TextField(controller: sp, decoration: const InputDecoration(labelText: 'Phone')),
                          TextField(controller: sa, decoration: const InputDecoration(labelText: 'Address')),
                          TextField(controller: su, decoration: const InputDecoration(labelText: 'Sync URL')),
                        ])),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                          FilledButton(onPressed: () async { await AmanaDb.instance.saveShopSettings({'shop_name': sn.text, 'shop_phone': sp.text, 'shop_address': sa.text, 'sync_url': su.text}, widget.user); if (!ctx.mounted) return; Navigator.pop(ctx); await _load(); }, child: Text(tr.save)),
                        ],
                      ));
                    }, child: Text(tr.edit)),
                  )),
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Cloud Sync Outbox (${_outbox.length} pending)', style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(icon: const Icon(Icons.cloud_upload), label: const Text('Cloud Sync'), onPressed: () async {
                          try { final n = await AmanaDb.instance.runCloudSync(widget.user); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Synced $n'))); await _load(); widget.onChanged(); } catch (e) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); }
                        }),
                        OutlinedButton.icon(icon: const Icon(Icons.copy), label: const Text('Copy Sync JSON'), onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: await AmanaDb.instance.exportOutboxJson()));
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sync Outbox JSON copied!')));
                        }),
                        if (_outbox.isNotEmpty) TextButton(onPressed: () async { await AmanaDb.instance.markAllOutboxSynced(); await _load(); widget.onChanged(); }, child: const Text('Mark Synced')),
                      ]),
                    ]),
                  )),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(onPressed: () async { final f = await AmanaDb.instance.saveLocalBackupFile(); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved: ${f.path.split('/').last}'))); await _load(); }, icon: const Icon(Icons.save), label: const Text('Backup')),
                    OutlinedButton.icon(onPressed: () async { await Clipboard.setData(ClipboardData(text: await AmanaDb.instance.exportBackupJson())); if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('JSON Copied!'))); }, icon: const Icon(Icons.copy), label: const Text('Copy JSON')),
                    OutlinedButton.icon(onPressed: () async {
                      final c = TextEditingController();
                      await showDialog(context: context, builder: (ctx) => AlertDialog(
                        title: const Text('Restore JSON'),
                        content: TextField(controller: c, maxLines: 5, decoration: const InputDecoration(border: OutlineInputBorder())),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr.cancel)),
                          FilledButton(onPressed: () async { try { await AmanaDb.instance.restoreBackupJson(c.text.trim()); if (!ctx.mounted) return; Navigator.pop(ctx); widget.onLogout(); } catch (e) { if (!ctx.mounted) return; ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('$e'))); } }, child: const Text('Restore')),
                        ],
                      ));
                    }, icon: const Icon(Icons.restore), label: const Text('Restore JSON')),
                  ]),
                  ..._backups.map((f) => ListTile(leading: const Icon(Icons.description), title: Text(f.path.split('/').last), trailing: TextButton(onPressed: () async { await AmanaDb.instance.restoreBackupJson(await f.readAsString()); if (!mounted) return; widget.onLogout(); }, child: const Text('Restore')))),
                ]),
          widget.user.role == StaffRole.cashier
              ? Center(child: Text(tr.noAccess))
              : ListView.builder(itemCount: _logs.length, itemBuilder: (_, i) => ListTile(dense: true, leading: const Icon(Icons.history), title: Text('${_logs[i].action} • ${_logs[i].actorName}'), subtitle: Text(_logs[i].details))),
        ]),
      ),
    );
  }
}
