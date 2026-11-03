import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';
import '../catalogue/pickers.dart';
import '../customers/customers_screen.dart';

class _Line {
  _Line.bespoke(this.style, this.price, this.options) : kind = 'bespoke';
  _Line.readyMade(this.product, this.variant)
      : kind = 'ready_made',
        price = variant!.d('price'),
        options = const [];
  _Line.service(this.description, this.price, {this.charge = false})
      : kind = charge ? 'charge' : 'service',
        options = const [];

  final String kind;
  Json? style;
  Json? product;
  Json? variant;
  String? description;
  bool charge = false;
  double price;
  final List<Json> options;
  final Set<String> chosen = {};
  double qty = 1;
  String instructions = '';

  String get title => switch (kind) {
        'bespoke' => style!.s('name'),
        'ready_made' => '${product!.s('name')}${variant!.so('label') != null ? ' · ${variant!.s('label')}' : ''}',
        _ => description ?? 'Item',
      };

  double get unit => price + options.where((o) => chosen.contains(o.s('label'))).fold<double>(0, (a, o) => a + o.d('amount'));
  double get total => unit * qty;

  Json toJson() => {
        'kind': kind,
        if (kind == 'bespoke') 'style': style!.s('id'),
        if (kind == 'bespoke' && chosen.isNotEmpty) 'options': chosen.toList(),
        if (kind == 'ready_made') 'sku': variant!.s('sku'),
        if (kind == 'service' || kind == 'charge') ...{'description': description, 'unit_price': price},
        'quantity': qty,
        if (instructions.trim().isNotEmpty) 'instructions': instructions.trim(),
      };
}

/// Build an order: customer, garments (made-to-measure styles with add-ons,
/// ready-made items, services), dates and notes. Prices shown are estimates;
/// the server works out the real totals.
class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key, this.customer, this.quotation = false});
  final Json? customer;

  /// Make a quotation instead of an order.
  final bool quotation;

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  late Json? _customer = widget.customer;
  final _lines = <_Line>[];
  final _title = TextEditingController();
  final _discount = TextEditingController();
  final _customerNotes = TextEditingController();
  final _internalNotes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_title, _discount, _customerNotes, _internalNotes]) {
      c.dispose();
    }
    super.dispose();
  }

  DateTime? _promised;
  DateTime? _event;
  bool _rush = false;
  bool _busy = false;
  final _key = Api.newKey();

  double get _subtotal => _lines.fold(0, (a, l) => a + l.total);

  Future<void> _addLine() async {
    final kind = await Dialogs.actions<String>(context, title: 'Add', actions: const [
      SheetAction('bespoke', 'Made-to-measure style'),
      SheetAction('ready_made', 'Ready-made item'),
      SheetAction('service', 'Service (e.g. alteration)'),
      SheetAction('charge', 'Other charge (e.g. delivery)'),
    ]);
    if (kind == null || !mounted) return;
    if (kind == 'bespoke') {
      final style = await StylePicker.pick(context);
      if (style == null || !mounted) return;
      final detail = await guard(context, () => Repo.style(style.s('id')));
      if (detail == null) return;
      final v = detail.m('version');
      final line = _Line.bespoke(detail, v.d('base_price', detail.d('base_price')), v.l('price_options'));
      setState(() => _lines.add(line));
      if (line.options.isNotEmpty && mounted) _editLine(line);
    } else if (kind == 'ready_made') {
      final pick = await ProductPicker.pick(context);
      if (pick == null) return;
      setState(() => _lines.add(_Line.readyMade(pick.$1, pick.$2)));
    } else {
      final desc = await Dialogs.prompt(context, title: kind == 'charge' ? 'Charge' : 'Service', placeholder: kind == 'charge' ? 'Delivery to Lekki' : 'Hemming', confirm: 'Next');
      if (desc == null || !mounted) return;
      final price = await Dialogs.prompt(context, title: 'Price', message: desc, placeholder: '0', keyboard: const TextInputType.numberWithOptions(decimal: true), confirm: 'Add');
      final p = Fmt.numOrNull(price);
      if (p == null) return;
      setState(() => _lines.add(_Line.service(desc, p, charge: kind == 'charge')));
    }
  }

  Future<void> _editLine(_Line l) async {
    await present(context, _LineEditor(line: l));
    setState(() {});
  }

  Future<void> _save({required bool confirm}) async {
    if (_customer == null) {
      Toast.error(context, 'Choose a customer first.');
      return;
    }
    if (_lines.isEmpty) {
      Toast.error(context, 'Add at least one item.');
      return;
    }
    setState(() => _busy = true);
    final body = {
      'customer_id': _customer!.s('id'),
      if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
      if (_promised != null) (widget.quotation ? 'valid_until' : 'promised_date'): Fmt.apiDate(_promised!),
      if (_event != null) 'event_date': Fmt.apiDate(_event!),
      'priority': _rush ? 'rush' : 'normal',
      if (Fmt.numOrNull(_discount.text) != null) 'order_discount': Fmt.numOrNull(_discount.text),
      if (_customerNotes.text.trim().isNotEmpty) 'customer_notes': _customerNotes.text.trim(),
      if (_internalNotes.text.trim().isNotEmpty) 'internal_notes': _internalNotes.text.trim(),
      'lines': _lines.map((l) => l.toJson()).toList(),
      if (widget.quotation) 'send': confirm else 'confirm': confirm,
    };
    try {
      final r = widget.quotation ? await Api.I.post('/quotations', body: body, key: _key) : await Api.I.post('/orders', body: body, key: _key);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final data = r.m('data');
      Toast.show(context, widget.quotation ? 'Quotation ${data.s('number')} saved' : (confirm ? 'Order ${data.s('number')} confirmed' : 'Draft ${data.s('number')} saved'));
      Navigator.pop(context, data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      Toast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quotation;
    return SheetPage(
      title: q ? 'New Quotation' : 'New Order',
      actionLabel: q ? 'Save' : 'Draft',
      busy: _busy,
      onAction: () => _save(confirm: false),
      child: Column(children: [
        Expanded(
          child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
            const SizedBox(height: 16),
            Section(header: 'Customer', children: [
              if (_customer == null)
                Cell(
                  icon: CupertinoIcons.person_crop_circle_badge_plus,
                  title: 'Choose customer',
                  titleColor: AppColors.tint,
                  onTap: () async {
                    final c = await CustomerPicker.pick(context);
                    if (c != null) setState(() => _customer = c);
                  },
                )
              else
                Cell(
                  leading: Avatar(_customer!.s('name'), size: 36),
                  title: _customer!.s('name'),
                  subtitle: [_customer!.s('customer_number'), _customer!.s('phone')].where((x) => x.isNotEmpty).join(' · '),
                  trailing: widget.customer == null ? Text('Change', style: T.body(context, color: AppColors.tint)) : null,
                  onTap: widget.customer != null
                      ? null
                      : () async {
                          final c = await CustomerPicker.pick(context);
                          if (c != null) setState(() => _customer = c);
                        },
                ),
            ]),
            Section(header: 'Items', footer: _lines.isEmpty ? null : 'Estimated. Final prices, add-ons and discounts are worked out when you save.', children: [
              for (final l in _lines)
                Cell(
                  icon: switch (l.kind) { 'bespoke' => CupertinoIcons.scissors, 'ready_made' => CupertinoIcons.tag, _ => CupertinoIcons.wrench },
                  iconColor: switch (l.kind) { 'bespoke' => AppColors.indigoSys, 'ready_made' => AppColors.teal, _ => AppColors.grey },
                  title: '${l.qty == 1 ? '' : '${Fmt.qty(l.qty)} × '}${l.title}',
                  subtitle: [if (l.chosen.isNotEmpty) l.chosen.join(', '), if (l.instructions.isNotEmpty) l.instructions].join(' · '),
                  value: Fmt.money(l.total),
                  onTap: () async {
                    final a = await Dialogs.actions<String>(context, title: l.title, actions: const [
                      SheetAction('edit', 'Edit'),
                      SheetAction('remove', 'Remove', destructive: true),
                    ]);
                    if (a == 'edit') _editLine(l);
                    if (a == 'remove') setState(() => _lines.remove(l));
                  },
                ),
              Cell(icon: CupertinoIcons.add, iconColor: AppColors.green, title: 'Add item', titleColor: AppColors.tint, onTap: _addLine),
            ]),
            Section(header: 'Details', children: [
              FieldRow(label: 'Title', controller: _title, placeholder: 'e.g. Wedding outfit'),
              PickerRow(
                label: q ? 'Valid until' : 'Promised for',
                value: _promised == null ? null : Fmt.day(_promised),
                placeholder: q ? 'House default' : 'Not set',
                onTap: () async {
                  final d = await Dialogs.pickDate(context, initial: _promised ?? DateTime.now().add(const Duration(days: 14)), min: DateTime.now().subtract(const Duration(days: 1)));
                  if (d != null) setState(() => _promised = d);
                },
              ),
              PickerRow(
                label: 'Event date',
                value: _event == null ? null : Fmt.day(_event),
                placeholder: 'Optional',
                onTap: () async {
                  final d = await Dialogs.pickDate(context, initial: _event ?? _promised ?? DateTime.now().add(const Duration(days: 21)));
                  if (d != null) setState(() => _event = d);
                },
              ),
              SwitchRow(title: 'Rush', subtitle: 'Goes to the top of the workroom', value: _rush, onChanged: (v) => setState(() => _rush = v)),
              if (Session.to.can('Override price'))
                FieldRow(label: 'Discount', controller: _discount, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: Fmt.symbol),
            ]),
            Section(header: 'Notes', children: [
              FieldRow(label: 'Notes for the customer', controller: _customerNotes, maxLines: 2),
              FieldRow(label: 'Internal notes', controller: _internalNotes, maxLines: 2),
            ]),
            const SizedBox(height: 24),
          ]),
        ),
        BottomBar(
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Estimated total', style: T.caption(context)),
                Text(Fmt.money(_subtotal - (Fmt.numOrNull(_discount.text) ?? 0)), style: T.money(context, 22, w: FontWeight.w700)),
              ]),
            ),
            SizedBox(
              width: 170,
              child: PrimaryButton(q ? 'Save & Send' : 'Confirm Order', busy: _busy, onPressed: () => _save(confirm: true)),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _LineEditor extends StatefulWidget {
  const _LineEditor({required this.line});
  final _Line line;

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late final _qty = TextEditingController(text: Fmt.qty(widget.line.qty));
  late final _instructions = TextEditingController(text: widget.line.instructions);

  @override
  void dispose() {
    for (final c in [_qty, _instructions]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    return SheetPage(
      title: l.title,
      actionLabel: 'Done',
      onAction: () {
        l.qty = (Fmt.numOrNull(_qty.text) ?? 1).clamp(0.01, 9999).toDouble();
        l.instructions = _instructions.text;
        Navigator.pop(context);
      },
      child: ListView(children: [
        const SizedBox(height: 16),
        if (l.kind == 'bespoke' && l.options.isNotEmpty)
          Section(header: 'Add-ons', footer: 'Base price ${Fmt.money(l.price)}', children: [
            for (final o in l.options)
              Cell(
                title: o.s('label'),
                value: o.d('amount') > 0 ? '+${Fmt.money(o['amount'])}' : null,
                trailing: l.chosen.contains(o.s('label')) ? Icon(CupertinoIcons.check_mark, color: AppColors.tint, size: 20) : const SizedBox(width: 20),
                onTap: () => setState(() => l.chosen.contains(o.s('label')) ? l.chosen.remove(o.s('label')) : l.chosen.add(o.s('label'))),
              ),
          ]),
        Section(children: [
          FieldRow(label: 'Quantity', controller: _qty, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput),
          FieldRow(label: 'Instructions for the workroom', controller: _instructions, maxLines: 3, placeholder: 'Fabric, lining, length, anything special'),
        ]),
      ]),
    );
  }
}
