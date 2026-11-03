import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/ui.dart';
import 'store_forms.dart';

/// A rep takes an order from a WhatsApp chat, a call or Instagram: the customer, the items
/// (stock is held), pickup or delivery, how they'll pay — then sends it back on WhatsApp.
class TakeOrderScreen extends StatelessWidget {
  const TakeOrderScreen({super.key});

  @override
  Widget build(BuildContext context) => Async<Json>(
        load: Repo.storeMeta,
        shell: (b) => SheetPage(title: 'Take an Order', child: b),
        builder: (context, meta, _) => _TakeOrderForm(meta: meta),
      );
}

class _TakeOrderForm extends StatefulWidget {
  const _TakeOrderForm({required this.meta});
  final Json meta;

  @override
  State<_TakeOrderForm> createState() => _TakeOrderFormState();
}

class _TakeOrderFormState extends State<_TakeOrderForm> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _line1 = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _fee = TextEditingController();
  final _discount = TextEditingController();
  final _note = TextEditingController();
  final _paid = TextEditingController();
  final _paidRef = TextEditingController();

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _line1, _city, _state, _fee, _discount, _note, _paid, _paidRef]) {
      c.dispose();
    }
    super.dispose();
  }

  final _items = <ItemDraft>[];
  String _fulfilment = 'pickup';
  late int? _branch = widget.meta.l('branches').isEmpty ? null : widget.meta.l('branches').first.i('id');
  String _method = 'whatsapp';
  String _source = 'whatsapp';
  String _paidMethod = 'bank_transfer';
  bool _confirm = false;
  bool _busy = false;
  Map<String, List<String>> _errors = {};
  String? _error;

  /// Kept for the whole form, so a retry after a dropped connection never saves twice.
  final _key = Api.newKey();

  Map<String, String> _opts(String k) => {for (final o in widget.meta.l(k)) o.s('value'): o.s('label')};

  double get _itemsTotal => _items.fold(0.0, (a, i) => a + i.price * i.qty);

  Future<void> _save() async {
    if (_items.isEmpty) {
      setState(() => _error = 'Add at least one item.');
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
      _error = null;
    });
    final paid = Fmt.numOrNull(_paid.text) ?? 0.0;
    try {
      final r = await Repo.takeShopOrder({
        'first_name': _first.text.trim(),
        if (_last.text.trim().isNotEmpty) 'last_name': _last.text.trim(),
        'phone': _phone.text.trim(),
        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
        'fulfilment': _fulfilment,
        if (_fulfilment == 'pickup') 'pickup_branch_id': _branch,
        if (_fulfilment == 'delivery') ...{
          'address_line1': _line1.text.trim(),
          'city': _city.text.trim(),
          if (_state.text.trim().isNotEmpty) 'state': _state.text.trim(),
          if (_fee.text.trim().isNotEmpty) 'shipping_fee': Fmt.numOrNull(_fee.text) ?? 0,
        },
        if (_discount.text.trim().isNotEmpty) 'discount': Fmt.numOrNull(_discount.text) ?? 0,
        'payment_method': _method,
        'source': _source,
        if (_note.text.trim().isNotEmpty) 'customer_note': _note.text.trim(),
        'confirm': _confirm || paid > 0,
        'items': [for (final i in _items) i.toJson(withPrice: widget.meta.b('can_override_price'))],
        if (paid > 0) 'paid_amount': paid,
        if (paid > 0) 'paid_method': _paidMethod,
        if (paid > 0 && _paidRef.text.trim().isNotEmpty) 'paid_reference': _paidRef.text.trim(),
      }, key: _key);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final link = r.m('whatsapp').so('customer_link');
      if (link != null) {
        final send = await Dialogs.confirm(context,
            title: 'Order ${r.s('number')} saved',
            message: 'Send the customer the order and how to pay on WhatsApp now?',
            confirm: 'Open WhatsApp');
        if (send) await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
      }
      if (mounted) Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = e.fields;
        _error = e.fields.isEmpty || e.fields.keys.any((k) => k.startsWith('items') || k == 'discount') ? e.message : null;
      });
    }
  }

  String? _err(String k) => _errors[k]?.first;

  Future<void> _pick(String title, Map<String, String> opts, String current, ValueChanged<String> set) async {
    final v = await Dialogs.actions<String>(context, title: title, actions: [for (final e in opts.entries) SheetAction(e.key, e.value, isDefault: e.key == current)]);
    if (v != null && mounted) setState(() => set(v));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meta;
    final branches = m.l('branches');
    final states = m.strings('states');
    final money = TextInputType.numberWithOptions(decimal: true);
    final cur = Text(Fmt.symbol, style: T.body(context, color: AppColors.secondary));
    return SheetPage(
      title: 'Take an Order',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(header: 'Customer', children: [
          FieldRow(label: 'First name', controller: _first, capitalization: TextCapitalization.words, autofocus: true, error: _err('first_name')),
          FieldRow(label: 'Last name', controller: _last, capitalization: TextCapitalization.words, placeholder: 'Optional'),
          FieldRow(label: 'Phone', controller: _phone, keyboard: TextInputType.phone, placeholder: 'WhatsApp number', error: _err('phone')),
          FieldRow(label: 'E-mail', controller: _email, keyboard: TextInputType.emailAddress, capitalization: TextCapitalization.none, placeholder: 'Optional', error: _err('email')),
        ]),
        ItemsEditor(items: _items, canChangePrice: m.b('can_override_price'), onChanged: () => setState(() {})),
        Segments<String>(
          value: _fulfilment,
          items: const {'pickup': 'Pickup', 'delivery': 'Delivery'},
          onChanged: (v) => setState(() => _fulfilment = v),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        ),
        if (_fulfilment == 'pickup')
          Section(children: [
            PickerRow(
              label: 'Collect at',
              value: branches.where((b) => b.i('id') == _branch).map((b) => b.s('name')).firstOrNull,
              onTap: () async {
                final b = await Dialogs.choose<Json>(context, title: 'Branch', items: branches, label: (b) => b.s('name'), subtitle: (b) => b.s('address'));
                if (b != null && mounted) setState(() => _branch = b.i('id'));
              },
            ),
          ])
        else
          Section(footer: 'Leave the fee empty to use your delivery zones.', children: [
            FieldRow(label: 'Address', controller: _line1, error: _err('address_line1')),
            FieldRow(label: 'Town / city', controller: _city, capitalization: TextCapitalization.words, error: _err('city')),
            if (states.isEmpty)
              FieldRow(label: 'State', controller: _state, capitalization: TextCapitalization.words)
            else
              PickerRow(
                label: 'State',
                value: _state.text.isEmpty ? null : _state.text,
                onTap: () async {
                  final s = await Dialogs.choose<String>(context, title: 'State', items: states, label: (s) => s, selected: _state.text);
                  if (s != null && mounted) setState(() => _state.text = s);
                },
              ),
            FieldRow(label: 'Delivery fee', controller: _fee, keyboard: money, inputFormatters: decimalInput, placeholder: 'From zones', suffix: cur),
          ]),
        Section(header: 'Payment', children: [
          PickerRow(label: 'How they’ll pay', value: _opts('payment_methods')[_method], onTap: () => _pick('How will they pay?', _opts('payment_methods'), _method, (v) => _method = v)),
          PickerRow(label: 'Order came by', value: _opts('sources')[_source], onTap: () => _pick('Where did the order come from?', _opts('sources'), _source, (v) => _source = v)),
          FieldRow(label: 'Discount', controller: _discount, keyboard: money, inputFormatters: decimalInput, placeholder: '0', suffix: cur, error: _err('discount')),
        ]),
        if (m.b('can_record_payment'))
          Section(
            header: 'Already paid?',
            footer: 'If they’ve paid, the order is confirmed straight away.',
            children: [
              FieldRow(label: 'Amount', controller: _paid, keyboard: money, inputFormatters: decimalInput, placeholder: 'Not yet', suffix: cur, onChanged: (_) => setState(() {})),
              if ((Fmt.numOrNull(_paid.text) ?? 0) > 0) ...[
                PickerRow(
                  label: 'How',
                  value: _opts('paid_methods')[_paidMethod],
                  onTap: () => _pick('How was it paid?', _opts('paid_methods'), _paidMethod, (v) => _paidMethod = v),
                ),
                FieldRow(label: 'Reference', controller: _paidRef, capitalization: TextCapitalization.characters, placeholder: 'Optional'),
              ],
            ],
          ),
        Section(
          footer: _confirm ? 'Confirmed now: the customer is created and the items leave the shelf.' : 'Not confirmed: the items are held for a few days while you agree payment.',
          children: [
            SwitchRow(title: 'Confirm the order now', value: _confirm || (Fmt.numOrNull(_paid.text) ?? 0) > 0, onChanged: (Fmt.numOrNull(_paid.text) ?? 0) > 0 ? null : (v) => setState(() => _confirm = v)),
            FieldRow(label: 'Note (customer can see it)', controller: _note, maxLines: 2),
          ],
        ),
        if (_items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 4, 32, 4),
            child: Text('Items ${Fmt.money(_itemsTotal)}${(Fmt.numOrNull(_discount.text) ?? 0) > 0 ? ' − discount' : ''}${_fulfilment == 'delivery' ? ' + delivery' : ''}',
                style: T.footnote(context)),
          ),
        if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(32, 8, 32, 12), child: Text(_error!, style: T.footnote(context, color: AppColors.red))),
        const SizedBox(height: 24),
      ]),
    );
  }
}
