import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/lookups.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

/// Record money received toward an order (cash, transfer, card…). The server applies
/// it to the order's open invoices first; anything extra becomes customer credit.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.order});
  final Json order;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final _amount = TextEditingController(text: _suggest());
  final _reference = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_amount, _reference, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String _method = 'cash';
  DateTime _received = DateTime.now();
  bool _receivedSet = false;
  bool _busy = false;
  String? _error;

  /// One key for this payment, reused on every retry so it is saved once.
  final _key = Api.newKey();

  String _suggest() {
    final o = widget.order;
    final balance = o.d('balance');
    final deposit = o.d('deposit_required');
    final paid = o.d('paid');
    final v = deposit > paid ? deposit - paid : balance;
    return v > 0 ? Fmt.qty(v, max: 2) : '';
  }

  Future<void> _save({bool confirmDuplicate = false}) async {
    final amount = Fmt.numOrNull(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the amount received.');
      return;
    }
    if (_method != 'cash' && _reference.text.trim().isEmpty) {
      final go = await Dialogs.confirm(context, title: 'No reference', message: 'A bank or card reference helps match this payment later. Save without one?', confirm: 'Save');
      if (!go) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await Repo.recordPayment({
        'customer_id': widget.order.m('customer').s('id'),
        'order_id': widget.order.s('id'),
        'amount': amount,
        'method': _method,
        if (_reference.text.trim().isNotEmpty) 'reference': _reference.text.trim(),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        if (_receivedSet) 'received_at': _received.toUtc().toIso8601String(),
        if (confirmDuplicate) 'confirm_duplicate': true,
      }, key: confirmDuplicate ? '$_key-dup' : _key);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final extra = r.d('unallocated');
      Toast.show(context, extra > 0 ? '${Fmt.money(amount)} recorded · ${Fmt.money(extra)} kept as credit' : '${Fmt.money(amount)} recorded');
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final dup = e.code?.contains('duplicate') == true || e.fields.containsKey('confirm_duplicate') || (e.isConflict && e.message.toLowerCase().contains('reference'));
      if (dup) {
        final go = await Dialogs.confirm(context, title: 'Possible duplicate', message: '${e.message}\n\nRecord it anyway?', confirm: 'Record');
        if (go) _save(confirmDuplicate: true);
      } else {
        setState(() => _error = e.field('amount') ?? e.field('reference') ?? e.message);
      }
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
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
          child: Column(children: [
            Text('${o.s('number')} · ${o.m('customer').s('name')}', style: T.subhead(context)),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(Fmt.symbol, style: T.money(context, 34, color: AppColors.secondary)),
              IntrinsicWidth(
                child: CupertinoTextField.borderless(
                  controller: _amount,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: decimalInput,
                  placeholder: '0',
                  style: T.money(context, 44, w: FontWeight.w700),
                  placeholderStyle: T.money(context, 44, color: AppColors.tertiary, w: FontWeight.w700),
                  padding: EdgeInsets.zero,
                ),
              ),
            ]),
            const SizedBox(height: 6),
            Text('Balance ${Fmt.money(o['balance'])}', style: T.footnote(context)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              if (o.d('deposit_required') > o.d('paid'))
                _Chip('Deposit ${Fmt.money(o.d('deposit_required') - o.d('paid'))}', () => _amount.text = Fmt.qty(o.d('deposit_required') - o.d('paid'), max: 2)),
              if (o.d('balance') > 0) _Chip('Full ${Fmt.money(o['balance'])}', () => _amount.text = Fmt.qty(o['balance'], max: 2)),
            ]),
          ]),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
            child: Text(_error!, style: T.footnote(context, color: AppColors.red), textAlign: TextAlign.center),
          ),
        const SizedBox(height: 16),
        Section(header: 'How it was paid', children: [
          for (final m in Lookups.paymentMethods.entries)
            Cell(
              title: m.value,
              trailing: _method == m.key ? Icon(CupertinoIcons.check_mark, color: AppColors.tint, size: 20) : null,
              onTap: () => setState(() => _method = m.key),
            ),
        ]),
        Section(children: [
          FieldRow(label: 'Reference', controller: _reference, placeholder: _method == 'cash' ? 'Optional' : 'Bank / card reference', capitalization: TextCapitalization.characters),
          PickerRow(
            label: 'Received',
            value: Fmt.dayTime(_received),
            onTap: () async {
              final d = await Dialogs.pickDate(context, initial: _received, max: DateTime.now(), withTime: true);
              if (d != null) {
                setState(() {
                  _received = d.isAfter(DateTime.now()) ? DateTime.now() : d;
                  _receivedSet = true;
                });
              }
            },
          ),
          FieldRow(label: 'Notes', controller: _notes, maxLines: 2, placeholder: 'Optional'),
        ]),
        const SizedBox(height: 40),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(AppColors.tint, context).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label, style: T.footnote(context, color: AppColors.tint, w: FontWeight.w600)),
        ),
      );
}
