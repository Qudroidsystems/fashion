import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';
import '../catalogue/pickers.dart';
import '../customers/customers_screen.dart';

class _Item {
  _Item.product(this.product, this.variant) : order = null;
  _Item.order(this.order, this.amount) : product = null, variant = null;
  final Json? product;
  final Json? variant;
  final Json? order;
  double qty = 1;
  double amount = 0;

  String get key => variant != null ? 'v${variant!.i('id')}' : 'o${order!.s('id')}';
  String get title => variant != null
      ? '${product!.s('name')}${variant!.so('label') != null ? ' · ${variant!.s('label')}' : ''}'
      : 'Payment on ${order!.s('number')}';
  double get unit => variant != null ? variant!.d('price') : amount;
  double get total => variant != null ? unit * qty : amount;

  Json toJson() => variant != null ? {'sku': variant!.s('sku'), 'quantity': qty} : {'order': order!.s('id'), 'amount': amount};
}

/// The till: scan or search ready-made items, take order deposits, split tenders.
/// Every basket has one client reference, so a retried sale is saved once.
class TillScreen extends StatefulWidget {
  const TillScreen({super.key});

  @override
  State<TillScreen> createState() => _TillScreenState();
}

class _TillScreenState extends State<TillScreen> {
  Json? _shift;
  bool _loading = true;
  Object? _error;
  final _basket = <_Item>[];
  Json? _customer;
  String _clientRef = Api.newKey();
  final _scan = TextEditingController();

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  final _scanFocus = FocusNode();
  bool _looking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final s = await Repo.currentShift();
      if (mounted) {
        setState(() {
          _shift = s;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  double get _total => _basket.fold(0, (a, i) => a + i.total);

  void _add(Json product, Json variant) {
    HapticFeedback.selectionClick();
    setState(() {
      final existing = _basket.where((i) => i.variant?.i('id') == variant.i('id')).firstOrNull;
      if (existing != null) {
        existing.qty += 1;
      } else {
        _basket.add(_Item.product(product, variant));
      }
    });
  }

  Future<void> _lookup(String code) async {
    final c = code.trim();
    if (c.isEmpty) return;
    setState(() => _looking = true);
    try {
      final r = await Repo.lookup(c);
      _add(r.m('product'), r.m('variant'));
      _scan.clear();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isNotFound) {
        Toast.error(context, 'Nothing matches “$c”.');
      } else {
        Toast.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _looking = false);
      _scanFocus.requestFocus();
    }
  }

  Future<void> _browse() async {
    final r = await ProductPicker.pick(context);
    if (r != null) _add(r.$1, r.$2);
  }

  Future<void> _orderPayment() async {
    final ref = await Dialogs.prompt(context, title: 'Payment on an order', message: 'Order number', placeholder: 'ORD-2026-…', confirm: 'Next');
    if (ref == null || !mounted) return;
    final o = await guard(context, () => Repo.order(ref.trim()));
    if (o == null || !mounted) return;
    final amt = await Dialogs.prompt(context,
        title: o.s('number'),
        message: '${o.m('customer').s('name')}${o.has('balance') ? ' · ${Fmt.money(o['balance'])} owed' : ''}',
        placeholder: 'Amount',
        initial: o.has('balance') ? Fmt.qty(o['balance'], max: 2) : '',
        keyboard: const TextInputType.numberWithOptions(decimal: true),
        confirm: 'Add');
    final a = Fmt.numOrNull(amt);
    if (a == null || a <= 0) return;
    setState(() {
      _basket.add(_Item.order(o, a));
      _customer ??= o.m('customer').isEmpty ? null : {'id': o.m('customer').s('id'), 'name': o.m('customer').s('name')};
    });
  }

  void _newSale() {
    setState(() {
      _basket.clear();
      _customer = null;
      _clientRef = Api.newKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _shift == null) return const SheetPage(title: 'Till', cancelLabel: 'Close', child: Loading());
    if (_error != null && _shift == null) return SheetPage(title: 'Till', cancelLabel: 'Close', child: ErrorView(error: _error!, onRetry: _load));
    if (_shift == null) return _OpenShift(onOpened: (s) => setState(() => _shift = s));
    return _till();
  }

  Widget _till() {
    final s = _shift!;
    return CupertinoPageScaffold(
      backgroundColor: AppColors.bg,
      navigationBar: CupertinoNavigationBar(
        border: null,
        automaticallyImplyLeading: false,
        leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: () => Navigator.pop(context), child: const Text('Close')),
        middle: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Till'),
          Text('${s.s('number')} · ${s.s('branch')}', style: T.caption2(context)),
        ]),
        trailing: CupertinoButton(padding: EdgeInsets.zero, onPressed: _shiftMenu, child: const Icon(CupertinoIcons.ellipsis_circle)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(children: [
              Expanded(
                child: CupertinoSearchTextField(
                  controller: _scan,
                  focusNode: _scanFocus,
                  placeholder: 'Scan or type barcode / SKU',
                  prefixIcon: const Icon(CupertinoIcons.barcode_viewfinder),
                  onSubmitted: _lookup,
                  autofocus: true,
                ),
              ),
              const SizedBox(width: 8),
              _looking
                  ? const Padding(padding: EdgeInsets.all(8), child: CupertinoActivityIndicator())
                  : CupertinoButton(padding: const EdgeInsets.all(8), onPressed: _browse, child: const Icon(CupertinoIcons.square_grid_2x2)),
            ]),
          ),
          Expanded(
            child: _basket.isEmpty
                ? EmptyState(
                    icon: CupertinoIcons.cart,
                    title: 'Basket is empty',
                    message: 'Scan a barcode, type a SKU, or browse ready-made items.',
                    actionLabel: 'Take a Payment on an Order',
                    onAction: _orderPayment,
                  )
                : ListView(children: [
                    Section(children: [
                      Cell(
                        icon: CupertinoIcons.person,
                        iconColor: AppColors.grey,
                        title: _customer?.s('name') ?? 'Walk-in customer',
                        value: _customer == null ? 'Add' : 'Change',
                        onTap: () async {
                          final c = await CustomerPicker.pick(context);
                          if (c != null) setState(() => _customer = c);
                        },
                      ),
                    ]),
                    Section(children: [
                      for (final i in _basket)
                        Cell(
                          title: i.title,
                          subtitle: i.variant != null ? '${Fmt.money(i.unit)} each · ${i.variant!.s('sku')}' : i.order!.m('customer').s('name'),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (i.variant != null) ...[
                              _QtyStepper(
                                qty: i.qty,
                                onChanged: (q) => setState(() {
                                  if (q <= 0) {
                                    _basket.remove(i);
                                  } else {
                                    i.qty = q;
                                  }
                                }),
                              ),
                              const SizedBox(width: 10),
                            ],
                            SizedBox(width: 82, child: Text(Fmt.money(i.total), style: T.money(context, 16), textAlign: TextAlign.right)),
                          ]),
                          onTap: i.order != null
                              ? () async {
                                  final ok = await Dialogs.confirm(context, title: 'Remove ${i.title}?', confirm: 'Remove', destructive: true);
                                  if (ok) setState(() => _basket.remove(i));
                                }
                              : null,
                        ),
                      Cell(icon: CupertinoIcons.doc_text, iconColor: AppColors.blue, title: 'Add payment on an order', titleColor: AppColors.tint, onTap: _orderPayment),
                    ]),
                  ]),
          ),
          BottomBar(
            child: Row(children: [
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_basket.fold<double>(0, (a, i) => a + (i.variant != null ? i.qty : 1)).toInt()} items', style: T.caption(context)),
                  Text(Fmt.money(_total), style: T.money(context, 26, w: FontWeight.w700)),
                ]),
              ),
              SizedBox(
                width: 160,
                child: PrimaryButton('Charge', icon: CupertinoIcons.creditcard, onPressed: _basket.isEmpty
                    ? null
                    : () async {
                        final sale = await present<Json>(context, _PayScreen(total: _total, items: _basket, customer: _customer, clientRef: _clientRef));
                        if (sale != null && mounted) {
                          await present(context, _ReceiptScreen(sale: sale));
                          _newSale();
                          _load();
                        }
                      }),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _shiftMenu() async {
    final s = _shift!;
    final summary = s.m('summary');
    final choice = await Dialogs.actions<String>(context,
        title: '${s.s('number')} · opened ${Fmt.time(s.s('opened_at'))}',
        message: [
          'Float ${Fmt.money(s['opening_float'])}',
          if (summary.has('sales_count')) '${summary.i('sales_count')} sales',
          if (summary.has('sales_total')) Fmt.money(summary['sales_total']),
          if (summary.has('expected_cash')) 'Expected cash ${Fmt.money(summary['expected_cash'])}',
        ].join(' · '),
        actions: [
          if (_basket.isNotEmpty) const SheetAction('clear', 'Clear Basket', destructive: true),
          if (Session.to.can('Close cash shift')) const SheetAction('close', 'Close Shift…'),
        ]);
    if (!mounted) return;
    if (choice == 'clear') _newSale();
    if (choice == 'close') {
      final r = await present(context, _CloseShift(shift: s));
      if (r != null && mounted) Navigator.pop(context);
    }
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.qty, required this.onChanged});
  final double qty;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: CupertinoDynamicColor.resolve(AppColors.fill, context), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        CupertinoButton(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), onPressed: () => onChanged(qty - 1), child: Icon(qty <= 1 ? CupertinoIcons.trash : CupertinoIcons.minus, size: 16)),
        Text(Fmt.qty(qty), style: T.money(context, 15)),
        CupertinoButton(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), onPressed: () => onChanged(qty + 1), child: const Icon(CupertinoIcons.plus, size: 16)),
      ]),
    );
  }
}

/* ------------------------------- open shift ------------------------------- */

class _OpenShift extends StatefulWidget {
  const _OpenShift({required this.onOpened});
  final ValueChanged<Json> onOpened;

  @override
  State<_OpenShift> createState() => _OpenShiftState();
}

class _OpenShiftState extends State<_OpenShift> {
  final _float = TextEditingController();

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  Json? _branch;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final branches = Session.to.branches;
    final canOpen = Session.to.can('Open cash shift');
    return SheetPage(
      title: 'Till',
      cancelLabel: 'Close',
      child: ListView(children: [
        const SizedBox(height: 24),
        Icon(CupertinoIcons.tray_arrow_down_fill, size: 54, color: CupertinoDynamicColor.resolve(AppColors.tint, context)),
        const SizedBox(height: 12),
        Text('Open your shift', style: T.title2(context), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Text('Count the cash in the drawer to start. You count it again when you close.', style: T.subhead(context), textAlign: TextAlign.center),
        ),
        const SizedBox(height: 20),
        if (!canOpen)
          const EmptyState(icon: CupertinoIcons.hand_raised, title: 'Not allowed', message: 'Your role can’t open a cash shift.')
        else ...[
          Section(children: [
            FieldRow(label: 'Cash in drawer', controller: _float, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: Fmt.symbol, autofocus: true),
            if (branches.length > 1)
              PickerRow(
                label: 'Branch',
                value: _branch?.s('name') ?? 'My branch',
                onTap: () async {
                  final b = await Dialogs.choose<Json>(context, title: 'Branch', items: branches, label: (b) => b.s('name'));
                  if (b != null) setState(() => _branch = b);
                },
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(16),
            child: PrimaryButton('Open Shift', busy: _busy, onPressed: () async {
              final f = Fmt.numOrNull(_float.text) ?? 0;
              setState(() => _busy = true);
              final r = await guard(context, () => Repo.openShift(f, branchCode: _branch?.so('code')));
              if (!mounted) return;
              setState(() => _busy = false);
              if (r != null) widget.onOpened(r);
            }),
          ),
        ],
      ]),
    );
  }
}

/* ---------------------------------- pay ----------------------------------- */

class _PayScreen extends StatefulWidget {
  const _PayScreen({required this.total, required this.items, required this.customer, required this.clientRef});
  final double total;
  final List<_Item> items;
  final Json? customer;
  final String clientRef;

  @override
  State<_PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<_PayScreen> {
  static const _methods = {'cash': 'Cash', 'card': 'Card', 'bank_transfer': 'Transfer', 'mobile_money': 'Mobile money'};
  final _tenders = <(String, TextEditingController, TextEditingController)>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _addTender('cash', widget.total);
  }

  void _addTender(String method, double amount) {
    final c = TextEditingController(text: amount > 0 ? Fmt.qty(amount, max: 2) : '')..addListener(() => setState(() {}));
    _tenders.add((method, c, TextEditingController()));
  }

  double get _paid => _tenders.fold(0, (a, t) => a + (Fmt.numOrNull(t.$2.text) ?? 0));
  double get _cash => _tenders.where((t) => t.$1 == 'cash').fold(0, (a, t) => a + (Fmt.numOrNull(t.$2.text) ?? 0));
  double get _short => (widget.total - _paid).clamp(0.0, double.infinity);
  double get _change => _paid > widget.total ? (_paid - widget.total).clamp(0.0, _cash) : 0.0;

  Future<void> _charge() async {
    if (_short > 0.004) {
      Toast.error(context, '${Fmt.money(_short)} still to pay.');
      return;
    }
    if (_paid - widget.total > _cash + 0.004) {
      Toast.error(context, 'Only cash can be more than the total (to give change).');
      return;
    }
    setState(() => _busy = true);
    try {
      final body = await Repo.sale({
        'client_ref': widget.clientRef,
        if (widget.customer != null) 'customer': widget.customer!.s('id'),
        'lines': widget.items.map((i) => i.toJson()).toList(),
        'tenders': [
          for (final t in _tenders)
            if ((Fmt.numOrNull(t.$2.text) ?? 0) > 0)
              {'method': t.$1, 'amount': Fmt.numOrNull(t.$2.text), if (t.$3.text.trim().isNotEmpty) 'reference': t.$3.text.trim()},
        ],
      });
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      Navigator.pop(context, body.m('data')..['replayed'] = body['replayed']);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      Toast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quick = <double>{widget.total, ...[1000, 2000, 5000, 10000, 20000, 50000].map((e) => e.toDouble()).where((v) => v > widget.total)}.take(4).toList();
    return SheetPage(
      title: 'Payment',
      actionLabel: null,
      child: Column(children: [
        Expanded(
          child: ListView(children: [
            const SizedBox(height: 20),
            Text('Total', style: T.subhead(context), textAlign: TextAlign.center),
            Text(Fmt.money(widget.total), style: T.money(context, 44, w: FontWeight.w700), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            for (var i = 0; i < _tenders.length; i++)
              Section(
                header: _methods[_tenders[i].$1],
                children: [
                  FieldRow(label: 'Amount', controller: _tenders[i].$2, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: Fmt.symbol),
                  if (_tenders[i].$1 != 'cash') FieldRow(label: 'Reference', controller: _tenders[i].$3, placeholder: 'Optional'),
                  if (_tenders[i].$1 == 'cash' && i == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final q in quick)
                          Pressable(
                            onTap: () => _tenders[i].$2.text = Fmt.qty(q, max: 2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(color: CupertinoDynamicColor.resolve(AppColors.fill, context), borderRadius: BorderRadius.circular(18)),
                              child: Text(q == widget.total ? 'Exact' : Fmt.money(q), style: T.footnote(context, color: AppColors.label, w: FontWeight.w600)),
                            ),
                          ),
                      ]),
                    ),
                  if (_tenders.length > 1)
                    Cell(title: 'Remove', destructive: true, onTap: () => setState(() => _tenders.removeAt(i))),
                ],
              ),
            Section(children: [
              Cell(
                icon: CupertinoIcons.plus_slash_minus,
                iconColor: AppColors.indigoSys,
                title: 'Split payment',
                titleColor: AppColors.tint,
                onTap: () async {
                  final m = await Dialogs.actions<String>(context, title: 'Add a tender', actions: [for (final e in _methods.entries) SheetAction(e.key, e.value)]);
                  if (m != null) setState(() => _addTender(m, _short));
                },
              ),
            ]),
          ]),
        ),
        BottomBar(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(_short > 0 ? 'Still to pay' : 'Change to give', style: T.subhead(context))),
              Text(Fmt.money(_short > 0 ? _short : _change), style: T.money(context, 20, color: _short > 0 ? AppColors.orange : AppColors.green, w: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            PrimaryButton('Complete Sale', busy: _busy, color: AppColors.green, onPressed: _charge),
          ]),
        ),
      ]),
    );
  }
}

/* -------------------------------- receipt --------------------------------- */

class _ReceiptScreen extends StatelessWidget {
  const _ReceiptScreen({required this.sale});
  final Json sale;

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Sale Complete',
      cancelLabel: 'New Sale',
      child: ListView(children: [
        const SizedBox(height: 24),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: Icon(CupertinoIcons.checkmark_circle_fill, size: 72, color: CupertinoDynamicColor.resolve(AppColors.green, context)),
        ),
        const SizedBox(height: 10),
        Text(Fmt.money(sale['total']), style: T.money(context, 36, w: FontWeight.w700), textAlign: TextAlign.center),
        Text(sale.s('number') + (sale.b('replayed') ? ' · already saved' : ''), style: T.subhead(context), textAlign: TextAlign.center),
        if (Fmt.toNum(sale['change']) > 0) ...[
          const SizedBox(height: 16),
          Center(child: Pill('Give ${Fmt.money(sale['change'])} change', color: AppColors.orange, filled: true)),
        ],
        const SizedBox(height: 20),
        Section(children: [
          for (final l in sale.l('lines')) Cell(title: '${Fmt.qty(l['quantity']) == '1' ? '' : '${Fmt.qty(l['quantity'])} × '}${l.s('description')}', value: Fmt.money(l['line_total'])),
          for (final t in sale.l('tenders')) Cell(title: Fmt.words(t.s('method')), subtitle: t.so('reference'), value: Fmt.money(t['amount']), titleColor: AppColors.secondary),
        ]),
        if (sale.so('receipt_url') != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: TintedButton('Share Receipt', icon: CupertinoIcons.share, expand: true, onPressed: () => SharePlus.instance.share(ShareParams(uri: Uri.parse(sale.s('receipt_url'))))),
          ),
      ]),
    );
  }
}

/* ------------------------------- close shift ------------------------------ */

class _CloseShift extends StatefulWidget {
  const _CloseShift({required this.shift});
  final Json shift;

  @override
  State<_CloseShift> createState() => _CloseShiftState();
}

class _CloseShiftState extends State<_CloseShift> {
  final _counted = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    for (final c in [_counted, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;
  bool _needReason = false;
  Json? _closed;

  Future<void> _close() async {
    final c = Fmt.numOrNull(_counted.text);
    if (c == null) {
      Toast.error(context, 'Count the cash in the drawer.');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await Repo.closeShift(widget.shift.s('id'), c, reason: _reason.text.trim().isEmpty ? null : _reason.text.trim());
      if (!mounted) return;
      setState(() {
        _closed = r;
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _needReason = e.fields.containsKey('variance_reason') || e.message.toLowerCase().contains('reason');
      });
      Toast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_closed != null) {
      final v = Fmt.toNum(_closed!['variance']);
      return SheetPage(
        title: 'Shift Closed',
        cancelLabel: 'Done',
        child: ListView(children: [
          const SizedBox(height: 24),
          Icon(v.abs() < 0.01 ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.exclamationmark_triangle_fill,
              size: 60, color: CupertinoDynamicColor.resolve(v.abs() < 0.01 ? AppColors.green : AppColors.orange, context)),
          const SizedBox(height: 10),
          Text(v.abs() < 0.01 ? 'Drawer balanced' : (v > 0 ? '${Fmt.money(v)} over' : '${Fmt.money(-v)} short'), style: T.title2(context), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Section(children: [
            Cell(title: 'Expected', value: Fmt.money(_closed!['expected_cash'])),
            Cell(title: 'Counted', value: Fmt.money(_closed!['counted_cash'])),
            Cell(title: 'Difference', value: Fmt.money(v, sign: true)),
          ]),
        ]),
      );
    }
    return SheetPage(
      title: 'Close Shift',
      actionLabel: 'Close',
      busy: _busy,
      onAction: _close,
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Text('Count every note and coin in the drawer and enter the total. You’ll see whether it matches after closing.', style: T.subhead(context)),
        ),
        Section(children: [
          FieldRow(label: 'Cash counted', controller: _counted, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: Fmt.symbol, autofocus: true),
          if (_needReason) FieldRow(label: 'Why it differs', controller: _reason, placeholder: 'e.g. Change float topped up'),
        ]),
      ]),
    );
  }
}
