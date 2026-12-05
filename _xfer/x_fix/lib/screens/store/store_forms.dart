import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

const _paidMethods = {
  'bank_transfer': 'Bank transfer',
  'cash': 'Cash',
  'card': 'Card / POS terminal',
  'mobile_money': 'Mobile money',
  'other': 'Other',
};

/* =============================== payment ================================= */

/// Money received for an online order. Confirms the order first if it was still waiting.
class ShopPaymentScreen extends StatefulWidget {
  const ShopPaymentScreen({super.key, required this.order});
  final Json order;

  @override
  State<ShopPaymentScreen> createState() => _ShopPaymentScreenState();
}

class _ShopPaymentScreenState extends State<ShopPaymentScreen> {
  late final _amount = TextEditingController(text: Fmt.qty(widget.order.d('balance'), max: 2));
  late final _reference = TextEditingController(text: widget.order.m('proof').s('reference'));
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_amount, _reference, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  late String _method = widget.order.has('proof') || widget.order.s('payment_method') == 'bank_transfer' ? 'bank_transfer' : 'cash';
  DateTime? _received;
  bool _busy = false;
  String? _error;
  final _key = Api.newKey();

  Future<void> _save() async {
    final amount = Fmt.numOrNull(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the amount received.');
      return;
    }
    if (amount > widget.order.d('balance') + 0.004) {
      final go = await Dialogs.confirm(context,
          title: 'More than what’s owed',
          message: 'Only ${Fmt.money(widget.order['balance'])} is still to pay. The rest is kept as the customer’s credit.',
          confirm: 'Record');
      if (!go || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await Repo.shopOrderPayment(widget.order.s('id'), {
        'amount': amount,
        'method': _method,
        if (_reference.text.trim().isNotEmpty) 'reference': _reference.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        if (_received != null) 'received_at': _received!.toUtc().toIso8601String(),
      }, key: _key);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Toast.show(context, r.s('payment_status') == 'paid' ? 'Paid in full — ${Fmt.money(amount)} recorded' : '${Fmt.money(amount)} recorded');
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return SheetPage(
      title: 'Record Payment',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(
          footer: o.s('status') == 'awaiting_confirmation' ? 'This also confirms the order: the customer is created and the items leave the shelf.' : null,
          children: [
            FieldRow(label: 'Amount', controller: _amount, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, autofocus: true,
                suffix: Text(Fmt.symbol, style: T.body(context, color: AppColors.secondary))),
            PickerRow(
              label: 'How',
              value: _paidMethods[_method],
              onTap: () async {
                final m = await Dialogs.actions<String>(context, actions: [for (final e in _paidMethods.entries) SheetAction(e.key, e.value)]);
                if (m != null) setState(() => _method = m);
              },
            ),
            FieldRow(label: 'Reference', controller: _reference, placeholder: _method == 'cash' ? 'Optional' : 'Bank or card reference', capitalization: TextCapitalization.characters),
            PickerRow(
              label: 'Received',
              value: _received == null ? 'Now' : Fmt.dayTime(_received),
              onTap: () async {
                final d = await Dialogs.pickDate(context, initial: _received ?? DateTime.now(), max: DateTime.now(), withTime: true);
                if (d != null) setState(() => _received = d);
              },
            ),
          ],
        ),
        Section(children: [FieldRow(label: 'Note', controller: _notes, maxLines: 3)]),
        if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(32, 0, 32, 12), child: Text(_error!, style: T.footnote(context, color: AppColors.red))),
      ]),
    );
  }
}

/* ============================== move along =============================== */

/// Being prepared / sent (courier, tracking) / delivered or collected (recipient, money on delivery).
class AdvanceShopOrderScreen extends StatefulWidget {
  const AdvanceShopOrderScreen({super.key, required this.order, required this.to, required this.title});
  final Json order;
  final String to;
  final String title;

  @override
  State<AdvanceShopOrderScreen> createState() => _AdvanceShopOrderScreenState();
}

class _AdvanceShopOrderScreenState extends State<AdvanceShopOrderScreen> {
  late final _courier = TextEditingController(text: widget.order.s('courier'));
  late final _tracking = TextEditingController(text: widget.order.s('tracking_number'));
  late final _recipient = TextEditingController(text: widget.order.s('name'));
  late final _collect = TextEditingController(text: widget.order.d('balance') > 0 ? Fmt.qty(widget.order.d('balance'), max: 2) : '');
  final _outstanding = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [_courier, _tracking, _recipient, _collect, _outstanding, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String _collectMethod = 'cash';
  bool _busy = false;
  String? _error;

  bool get _delivering => widget.to == 'delivered';
  bool get _owes => widget.order.d('balance') > 0.004;
  bool get _canPay => widget.order.m('can').b('pay');

  Future<void> _save() async {
    final collect = _delivering && _owes && _canPay ? (Fmt.numOrNull(_collect.text) ?? 0.0) : 0.0;
    final left = widget.order.d('balance') - collect;
    if (_delivering && left > 0.004) {
      if (!widget.order.b('release_with_balance')) {
        setState(() => _error = '${Fmt.money(left)} is still owed. Record the money first — your house doesn’t hand over with a balance.');
        return;
      }
      if (_outstanding.text.trim().isEmpty) {
        setState(() => _error = 'Write down how and when the ${Fmt.money(left)} still owed will be paid.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await Repo.advanceShopOrder(widget.order.s('id'), {
        'to': widget.to,
        if (widget.to == 'shipped' && _courier.text.trim().isNotEmpty) 'courier': _courier.text.trim(),
        if (widget.to == 'shipped' && _tracking.text.trim().isNotEmpty) 'tracking_number': _tracking.text.trim(),
        if (_delivering) 'recipient_name': _recipient.text.trim().isEmpty ? widget.order.s('name') : _recipient.text.trim(),
        if (collect > 0) 'collect_amount': collect,
        if (collect > 0) 'collect_method': _collectMethod,
        if (_outstanding.text.trim().isNotEmpty) 'outstanding': _outstanding.text.trim(),
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Toast.show(context, r.s('status_label', 'Updated'));
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return SheetPage(
      title: widget.title,
      actionLabel: 'Done',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        if (widget.to == 'shipped')
          Section(footer: 'The customer gets an e-mail that it’s on its way, with the tracking number.', children: [
            FieldRow(label: 'Courier', controller: _courier, placeholder: 'e.g. GIG, own rider', autofocus: true),
            FieldRow(label: 'Tracking', controller: _tracking, placeholder: 'Optional', capitalization: TextCapitalization.characters),
          ]),
        if (widget.to == 'ready_for_pickup')
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
            child: Text('The customer is told it’s ready at ${o.m('pickup_branch').s('name', 'your shop')}.', style: T.footnote(context)),
          ),
        if (_delivering) ...[
          Section(children: [FieldRow(label: o.s('fulfilment') == 'pickup' ? 'Collected by' : 'Received by', controller: _recipient, capitalization: TextCapitalization.words)]),
          if (_owes && _canPay)
            Section(
              header: '${Fmt.money(o['balance'])} still to pay',
              footer: 'Money taken at the door or the counter is recorded on the order.',
              children: [
                FieldRow(label: 'Collected', controller: _collect, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput,
                    suffix: Text(Fmt.symbol, style: T.body(context, color: AppColors.secondary)), onChanged: (_) => setState(() {})),
                PickerRow(
                  label: 'How',
                  value: _paidMethods[_collectMethod],
                  onTap: () async {
                    final m = await Dialogs.actions<String>(context, actions: [for (final e in _paidMethods.entries) SheetAction(e.key, e.value)]);
                    if (m != null) setState(() => _collectMethod = m);
                  },
                ),
              ],
            ),
          if (_owes && o.b('release_with_balance'))
            Section(header: 'If not paid in full', children: [FieldRow(label: 'How the rest will be paid', controller: _outstanding, maxLines: 2)]),
        ],
        Section(children: [FieldRow(label: 'Note (customer can see it)', controller: _note, maxLines: 2)]),
        if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(32, 0, 32, 12), child: Text(_error!, style: T.footnote(context, color: AppColors.red))),
      ]),
    );
  }
}

/* ================================= note ================================== */

class ShopNoteScreen extends StatefulWidget {
  const ShopNoteScreen({super.key, required this.order});
  final Json order;

  @override
  State<ShopNoteScreen> createState() => _ShopNoteScreenState();
}

class _ShopNoteScreenState extends State<ShopNoteScreen> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool _visible = false;
  bool _busy = false;

  Future<void> _save() async {
    if (_note.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.noteShopOrder(widget.order.s('id'), _note.text.trim(), customerVisible: _visible));
    if (!mounted) return;
    if (r == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) => SheetPage(
        title: 'Add a Note',
        actionLabel: 'Add',
        busy: _busy,
        onAction: _save,
        child: ListView(children: [
          const SizedBox(height: 16),
          Section(children: [FieldRow(label: 'Note', controller: _note, maxLines: 4, autofocus: true)]),
          Section(
            footer: _visible ? 'Shown on the customer’s order page.' : 'Only staff see it.',
            children: [SwitchRow(title: 'Customer can see it', value: _visible, onChanged: (v) => setState(() => _visible = v))],
          ),
        ]),
      );
}

/* ============================ items & picking ============================ */

/// One line being edited: a size/colour with quantity and price.
class ItemDraft {
  ItemDraft({required this.variantId, required this.name, this.label, required this.price, this.qty = 1, this.stock, this.imageUrl, this.listPrice});
  final int variantId;
  final String name;
  final String? label;
  double price;
  final double? listPrice;
  int qty;
  final int? stock;
  final String? imageUrl;

  factory ItemDraft.fromVariant(Json v) => ItemDraft(
        variantId: v.i('id'),
        name: v.s('product'),
        label: v.so('label'),
        price: v.d('price'),
        listPrice: v.d('price'),
        stock: v.has('stock') ? v.i('stock') : null,
        imageUrl: v.so('image_url'),
      );

  Json toJson({bool withPrice = false}) => {'variant_id': variantId, 'quantity': qty, if (withPrice) 'unit_price': price};
}

/// Items with − / + steppers, a price tap (when allowed) and "Add item".
class ItemsEditor extends StatelessWidget {
  const ItemsEditor({super.key, required this.items, required this.onChanged, this.canChangePrice = false, this.header = 'Items'});
  final List<ItemDraft> items;
  final VoidCallback onChanged;
  final bool canChangePrice;
  final String header;

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (a, i) => a + i.price * i.qty);
    return Section(
      header: header,
      footer: items.isEmpty ? null : 'Items total ${Fmt.money(total)}',
      children: [
        for (final i in items)
          Cell(
            leading: Picture(i.imageUrl, width: 40, height: 40, radius: 8, icon: CupertinoIcons.tag),
            title: i.name,
            subtitle: [
              if (i.label != null) i.label!,
              Fmt.money(i.price),
              if (i.stock != null) (i.stock! <= 0 ? 'none in stock' : '${i.stock} in stock'),
            ].join(' · '),
            onTap: canChangePrice
                ? () async {
                    final v = await Dialogs.prompt(context,
                        title: 'Price for ${i.name}',
                        message: i.listPrice != null ? 'Shop price ${Fmt.money(i.listPrice)}' : null,
                        initial: Fmt.qty(i.price, max: 2),
                        keyboard: const TextInputType.numberWithOptions(decimal: true),
                        confirm: 'Set');
                    final n = Fmt.numOrNull(v);
                    if (n != null && n >= 0) {
                      i.price = n;
                      onChanged();
                    }
                  }
                : null,
            trailing: QtyStepper(
              value: i.qty,
              max: i.stock == null ? 999 : (i.stock! < 1 ? 1 : i.stock!),
              onChanged: (q) {
                if (q == 0) {
                  items.remove(i);
                } else {
                  i.qty = q;
                }
                onChanged();
              },
            ),
          ),
        Cell(
          icon: CupertinoIcons.plus,
          iconColor: AppColors.green,
          title: 'Add item',
          onTap: () async {
            final v = await present<Json>(context, const VariantPickerScreen());
            if (v == null) return;
            final have = items.where((x) => x.variantId == v.i('id')).firstOrNull;
            if (have != null) {
              have.qty++;
            } else {
              items.add(ItemDraft.fromVariant(v));
            }
            onChanged();
          },
        ),
      ],
    );
  }
}

/// Compact − n + control; going below 1 asks to remove (reports 0).
class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged, this.max = 999});
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget b(IconData icon, VoidCallback? on) => CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size(32, 32),
          onPressed: on == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  on();
                },
          child: Icon(icon, size: 22),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      b(value <= 1 ? CupertinoIcons.trash : CupertinoIcons.minus_circle, () => onChanged(value - 1)),
      SizedBox(width: 26, child: Text('$value', textAlign: TextAlign.center, style: T.headline(context))),
      b(CupertinoIcons.plus_circle, value >= max ? null : () => onChanged(value + 1)),
    ]);
  }
}

/// Search the house's sizes/colours (name, SKU or barcode) with price and free stock.
class VariantPickerScreen extends StatefulWidget {
  const VariantPickerScreen({super.key});

  @override
  State<VariantPickerScreen> createState() => _VariantPickerScreenState();
}

class _VariantPickerScreenState extends State<VariantPickerScreen> {
  List<Json>? _items;
  Object? _error;
  Timer? _debounce;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final q = _q;
    try {
      final r = await Repo.storeVariants(q: q.isEmpty ? null : q);
      if (!mounted || q != _q) return;
      setState(() {
        _items = r;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Add Item',
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: CupertinoSearchTextField(
            placeholder: 'Name, size, colour or SKU',
            autofocus: true,
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () {
                _q = v.trim();
                _load();
              });
            },
          ),
        ),
        Expanded(
          child: _items == null
              ? (_error != null ? ErrorView(error: _error!, onRetry: _load) : const Loading())
              : _items!.isEmpty
                  ? EmptyState(icon: CupertinoIcons.search, title: 'Nothing found', message: _q.isEmpty ? 'Add ready-made products on the web first.' : 'Nothing matches “$_q”.')
                  : ListView(children: [
                      Section(children: [
                        for (final v in _items!)
                          Cell(
                            leading: Picture(v.so('image_url'), width: 40, height: 40, radius: 8, icon: CupertinoIcons.tag),
                            title: v.s('product'),
                            subtitle: [if (v.so('label') != null) v.s('label'), v.s('sku')].join(' · '),
                            trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(Fmt.money(v['price']), style: T.money(context, 15)),
                              if (v.has('stock'))
                                Text(v.i('stock') <= 0 ? 'Sold out' : '${v.i('stock')} free',
                                    style: T.caption(context, color: v.i('stock') <= 0 ? AppColors.red : AppColors.secondary)),
                            ]),
                            onTap: () => Navigator.pop(context, v),
                          ),
                      ]),
                    ]),
        ),
      ]),
    );
  }
}

/* ============================ change an order ============================ */

/// Before confirming: quantities, items, delivery fee and discount (the customer's page updates).
class ReviseShopOrderScreen extends StatefulWidget {
  const ReviseShopOrderScreen({super.key, required this.order});
  final Json order;

  @override
  State<ReviseShopOrderScreen> createState() => _ReviseShopOrderScreenState();
}

class _ReviseShopOrderScreenState extends State<ReviseShopOrderScreen> {
  late final List<ItemDraft> _items = [
    for (final i in widget.order.l('items'))
      if (i.has('variant_id'))
        ItemDraft(variantId: i.i('variant_id'), name: i.s('name'), label: i.so('label'), price: i.d('unit_price'), listPrice: i.d('unit_price'),
            qty: i.i('quantity', 1), imageUrl: i.so('image_url')),
  ];
  late final _fee = TextEditingController(text: Fmt.qty(widget.order.d('shipping_total'), max: 2));
  late final _discount = TextEditingController(text: widget.order.d('discount_total') > 0 ? Fmt.qty(widget.order.d('discount_total'), max: 2) : '');

  @override
  void dispose() {
    for (final c in [_fee, _discount]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;
  String? _error;
  bool _pricesChanged = false;

  Future<void> _save() async {
    if (_items.isEmpty) {
      setState(() => _error = 'Keep at least one item, or cancel the order instead.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await Repo.reviseShopOrder(widget.order.s('id'), {
        'items': [for (final i in _items) i.toJson(withPrice: true)],
        if (widget.order.s('fulfilment') == 'delivery') 'shipping_fee': Fmt.numOrNull(_fee.text) ?? 0,
        'discount': Fmt.numOrNull(_discount.text) ?? 0,
      });
      if (!mounted) return;
      Toast.show(context, 'Order changed — send it to the customer again');
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lost = widget.order.l('items').where((i) => !i.has('variant_id')).toList();
    return SheetPage(
      title: 'Change Order',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        if (lost.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 10),
            child: Text('${lost.map((i) => i.s('name')).join(', ')} is no longer in the catalogue and will be removed.', style: T.footnote(context, color: AppColors.orange)),
          ),
        ItemsEditor(items: _items, canChangePrice: true, onChanged: () => setState(() => _pricesChanged = true)),
        Section(
          footer: 'A lower price or a bigger discount than your house allows needs someone who can override prices.',
          children: [
            if (widget.order.s('fulfilment') == 'delivery')
              FieldRow(label: 'Delivery fee', controller: _fee, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput,
                  suffix: Text(Fmt.symbol, style: T.body(context, color: AppColors.secondary))),
            FieldRow(label: 'Discount', controller: _discount, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput,
                placeholder: '0', suffix: Text(Fmt.symbol, style: T.body(context, color: AppColors.secondary))),
          ],
        ),
        if (_pricesChanged)
          Padding(padding: const EdgeInsets.fromLTRB(32, 0, 32, 8), child: Text('Tap Save to update the order.', style: T.footnote(context))),
        if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(32, 0, 32, 12), child: Text(_error!, style: T.footnote(context, color: AppColors.red))),
      ]),
    );
  }
}
