import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  const PurchaseOrdersScreen({super.key});

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  String _status = 'pending_approval';

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      title: 'Purchase Orders',
      previousPageTitle: 'Stock',
      filterKey: _status,
      fetch: (page, q) => Repo.purchaseOrders(status: _status == 'all' ? null : _status, page: page),
      header: Segments<String>(
        value: _status,
        items: const {'pending_approval': 'To approve', 'approved': 'To receive', 'all': 'All'},
        onChanged: (v) => setState(() => _status = v),
      ),
      itemBuilder: (context, po, refresh) => Cell(
        icon: CupertinoIcons.cart,
        iconColor: Status.color(po.s('status')),
        title: po.s('supplier', po.s('number')),
        subtitle: [po.s('number'), po.s('branch'), if (po.so('expected_date') != null) 'expected ${Fmt.dayShort(po.s('expected_date'))}'].join(' · '),
        trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Status.pill(po.s('status')),
          if (po.has('total')) ...[const SizedBox(height: 3), Text(Fmt.money(po['total']), style: T.caption(context))],
        ]),
        onTap: () async {
          await push(context, PurchaseOrderScreen(id: po.s('id'), number: po.s('number')));
          refresh();
        },
      ),
    );
  }
}

class PurchaseOrderScreen extends StatefulWidget {
  const PurchaseOrderScreen({super.key, required this.id, this.number});
  final String id;
  final String? number;

  @override
  State<PurchaseOrderScreen> createState() => _PurchaseOrderScreenState();
}

class _PurchaseOrderScreenState extends State<PurchaseOrderScreen> {
  final _async = GlobalKey<AsyncState<Json>>();
  bool _busy = false;

  Future<void> _do(Future<Json> Function() call, String done) async {
    setState(() => _busy = true);
    final r = await guard(context, call);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      Toast.show(context, done);
      _async.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    return Async<Json>(
      key: _async,
      load: () => Repo.purchaseOrder(widget.id),
      shell: (b) => DetailPage(title: widget.number ?? 'Purchase order', child: b),
      builder: (context, po, reload) {
        final status = po.s('status');
        Widget? action;
        if (status == 'draft' && s.can('Manage purchase order')) {
          action = PrimaryButton('Send for Approval', busy: _busy, onPressed: () => _do(() => Repo.submitPurchaseOrder(po.s('id')), 'Sent for approval'));
        } else if (status == 'pending_approval' && s.can('Approve purchase order')) {
          action = PrimaryButton('Approve', busy: _busy, color: AppColors.green, onPressed: () => _do(() => Repo.approvePurchaseOrder(po.s('id')), 'Approved'));
        } else if ((status == 'approved' || status == 'partially_received') && s.can('Manage inventory')) {
          action = PrimaryButton('Receive Goods', busy: _busy, onPressed: () async {
            final r = await present(context, _ReceiveScreen(po: po));
            if (r != null) reload();
          });
        }
        return DetailPage(
          title: po.s('number'),
          bottom: action,
          child: ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Status.pill(status),
                const SizedBox(height: 8),
                Text(po.s('supplier'), style: T.title2(context)),
                Text([po.s('branch'), 'ordered ${Fmt.day(po.s('order_date'))}', if (po.so('expected_date') != null) 'expected ${Fmt.day(po.s('expected_date'))}'].join(' · '),
                    style: T.subhead(context)),
              ]),
            ),
            Section(header: 'Items', children: [
              for (final l in po.l('lines'))
                Cell(
                  title: l.s('item'),
                  subtitle: '${Fmt.qty(l['received_quantity'])} of ${Fmt.qty(l['quantity'])} ${l.s('unit')} received${l.has('unit_cost') ? ' · ${Fmt.money(l['unit_cost'])} each' : ''}',
                  trailing: l.d('outstanding') > 0 ? Text('${Fmt.qty(l['outstanding'])} to come', style: T.footnote(context, color: AppColors.orange)) : const Icon(CupertinoIcons.checkmark_alt, size: 18),
                ),
              if (po.has('total')) Cell(title: 'Total', trailing: Text(Fmt.money(po['total']), style: T.money(context, 17))),
            ]),
          ]),
        );
      },
    );
  }
}

class _ReceiveScreen extends StatefulWidget {
  const _ReceiveScreen({required this.po});
  final Json po;

  @override
  State<_ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<_ReceiveScreen> {
  late final _rows = [
    for (final l in widget.po.l('lines').where((l) => l.d('outstanding') > 0)) (l, TextEditingController(text: Fmt.qty(l['outstanding'])), TextEditingController()),
  ];
  final _ref = TextEditingController();

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _save() async {
    final lines = [
      for (final r in _rows)
        if ((Fmt.numOrNull(r.$2.text) ?? 0) > 0)
          {'purchase_order_line_id': r.$1.i('id'), 'quantity': Fmt.numOrNull(r.$2.text), if (r.$3.text.trim().isNotEmpty) 'lot_no': r.$3.text.trim()},
    ];
    if (lines.isEmpty) {
      Toast.error(context, 'Enter what arrived.');
      return;
    }
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.receiveGoods({
          'purchase_order_id': widget.po.s('id'),
          if (_ref.text.trim().isNotEmpty) 'supplier_reference': _ref.text.trim(),
          'lines': lines,
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      Toast.show(context, 'Received · ${r.s('number')}');
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Receive Goods',
      actionLabel: 'Receive',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [FieldRow(label: 'Delivery note no.', controller: _ref, placeholder: 'Optional', capitalization: TextCapitalization.characters)]),
        for (final r in _rows)
          Section(header: r.$1.s('item'), children: [
            FieldRow(label: 'Arrived (${r.$1.s('unit')})', controller: r.$2, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput),
            FieldRow(label: 'Roll / lot no.', controller: r.$3, placeholder: 'If tracked', capitalization: TextCapitalization.characters),
          ]),
      ]),
    );
  }
}
