import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';
import '../customers/customer_screen.dart';
import '../orders/order_screen.dart';
import 'store_forms.dart';

/// One online / WhatsApp order: confirm it, check the transfer receipt, take the money,
/// send it to the customer on WhatsApp, pack, send or hand over — or cancel.
class OnlineOrderScreen extends StatefulWidget {
  const OnlineOrderScreen({super.key, required this.id, this.number});
  final String id;
  final String? number;

  @override
  State<OnlineOrderScreen> createState() => _OnlineOrderScreenState();
}

class _OnlineOrderScreenState extends State<OnlineOrderScreen> {
  final _async = GlobalKey<AsyncState<Json>>();

  Future<void> _reload() async {
    await _async.currentState?.reload();
    Session.to.refreshOnline();
  }

  /// Runs a change, shows [done] and reloads.
  Future<void> _do(Future<Json> Function() call, String done) async {
    final r = await guard(context, call);
    if (r != null && mounted) {
      HapticFeedback.mediumImpact();
      Toast.show(context, done);
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      key: _async,
      load: () => Repo.shopOrder(widget.id),
      shell: (b) => DetailPage(title: widget.number ?? 'Online order', previousPageTitle: 'Back', child: b),
      builder: (context, o, reload) => DetailPage(
        title: o.s('number'),
        previousPageTitle: 'Back',
        trailing: CupertinoButton(padding: EdgeInsets.zero, onPressed: () => _menu(o), child: const Icon(CupertinoIcons.ellipsis_circle)),
        bottom: _primary(o),
        child: CustomScrollView(slivers: [
          CupertinoSliverRefreshControl(onRefresh: reload),
          SliverToBoxAdapter(child: _header(o)),
          SliverToBoxAdapter(child: _contact(o)),
          if (o.has('proof')) SliverToBoxAdapter(child: _proof(o)),
          SliverToBoxAdapter(child: _items(o)),
          SliverToBoxAdapter(child: _money(o)),
          SliverToBoxAdapter(child: _fulfilment(o)),
          if (o.has('order') || o.has('customer')) SliverToBoxAdapter(child: _links(o)),
          SliverToBoxAdapter(child: _history(o)),
          const SliverToBoxAdapter(child: SizedBox(height: 30)),
        ]),
      ),
    );
  }

  /* -------------------------------- blocks -------------------------------- */

  Widget _header(Json o) {
    final waiting = o.s('status') == 'awaiting_confirmation';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            Status.pill(o.s('status'), label: o.so('status_label')),
            Status.pill(o.s('payment_status'), label: o.so('payment_status_label')),
            Pill(o.s('payment_method_label'), color: AppColors.grey),
          ]),
          const SizedBox(height: 12),
          Text(o.s('name'), style: T.title2(context)),
          const SizedBox(height: 2),
          Text(
            [
              switch (o.s('source')) { 'whatsapp' => 'WhatsApp order', 'phone' => 'Phone order', 'instagram' => 'Instagram order', 'walk_in' => 'Walk-in', 'web' => 'Shop website', _ => 'Taken by staff' },
              Fmt.dayTime(o.s('created_at')),
              if (o.so('taken_by') != null) 'by ${o.s('taken_by')}',
            ].join(' · '),
            style: T.subhead(context),
          ),
          if (o.so('expires_at') != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Icon(CupertinoIcons.timer, size: 15, color: CupertinoDynamicColor.resolve(AppColors.orange, context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Stock held until ${Fmt.dayTime(o.s('expires_at'))}. ${waiting ? 'Confirm it before then or it is cancelled.' : 'Unpaid card checkout.'}',
                    style: T.footnote(context, color: AppColors.orange)),
              ),
            ]),
          ],
          if (o.s('status') == 'cancelled' && o.so('cancel_reason') != null) ...[
            const SizedBox(height: 10),
            Text('Cancelled: ${o.s('cancel_reason')}', style: T.footnote(context, color: AppColors.red)),
          ],
        ]),
      ),
    );
  }

  Widget _contact(Json o) {
    final wa = o.m('whatsapp');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        QuickAction(icon: CupertinoIcons.phone_fill, label: 'Call', onTap: () => launchUrl(Uri.parse('tel:${o.s('phone').replaceAll(RegExp(r'[^0-9+]'), '')}'))),
        const SizedBox(width: 8),
        QuickAction(
          icon: CupertinoIcons.chat_bubble_2_fill,
          label: 'WhatsApp',
          onTap: wa.so('customer_link') == null ? null : () => _sendWhatsApp(o),
        ),
        const SizedBox(width: 8),
        QuickAction(
          icon: CupertinoIcons.share,
          label: 'Share link',
          onTap: () => SharePlus.instance.share(ShareParams(text: 'Your order ${o.s('number')}: ${o.s('order_url')}')),
        ),
        const SizedBox(width: 8),
        QuickAction(
          icon: CupertinoIcons.doc_on_doc,
          label: 'Copy link',
          onTap: () {
            Clipboard.setData(ClipboardData(text: o.s('order_url')));
            Toast.show(context, 'Order link copied');
          },
        ),
      ]),
    );
  }

  Future<void> _sendWhatsApp(Json o) async {
    final link = o.m('whatsapp').s('customer_link');
    final ok = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      Clipboard.setData(ClipboardData(text: o.m('whatsapp').s('customer_text')));
      Toast.show(context, 'WhatsApp isn’t installed — the message was copied instead');
    }
  }

  Widget _proof(Json o) {
    final p = o.m('proof');
    final can = o.m('can');
    final waiting = o.s('payment_status') == 'pending';
    return Section(
      header: waiting ? 'Transfer receipt to check' : 'Transfer receipt',
      footer: waiting ? 'Check your bank app for ${Fmt.money(o['balance'])} before confirming.' : null,
      children: [
        if (p.so('url') != null && !p.b('is_pdf'))
          Pressable(
            onTap: () => present(context, ImageViewer(url: p.s('url'), title: 'Receipt')),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Picture(p.s('url'), height: 220, width: double.infinity, radius: 10),
            ),
          ),
        if (p.so('url') != null && p.b('is_pdf'))
          Cell(icon: CupertinoIcons.doc_fill, iconColor: AppColors.red, title: 'Receipt (PDF)', onTap: () => launchUrl(Uri.parse(p.s('url')), mode: LaunchMode.externalApplication)),
        if (p.so('reference') != null) Cell(title: 'Reference', value: p.s('reference')),
        if (p.so('uploaded_at') != null) Cell(title: 'Sent', value: Fmt.dayTime(p.s('uploaded_at'))),
        if (waiting && can.b('pay'))
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(children: [
              Expanded(child: TintedButton('Money received', icon: CupertinoIcons.checkmark_circle, color: AppColors.green, expand: true, onPressed: () => _pay(o))),
              const SizedBox(width: 8),
              Expanded(child: TintedButton('Not received', icon: CupertinoIcons.xmark_circle, color: AppColors.red, expand: true, onPressed: () => _rejectProof(o))),
            ]),
          ),
      ],
    );
  }

  Widget _items(Json o) {
    final can = o.m('can');
    return Section(
      header: 'Items · ${Fmt.plural(o.i('items_count'), 'piece')}',
      children: [
        for (final i in o.l('items'))
          Cell(
            leading: Picture(i.so('image_url'), width: 40, height: 40, radius: 8, icon: CupertinoIcons.tag),
            title: '${i.i('quantity') > 1 ? '${i.i('quantity')} × ' : ''}${i.s('name')}',
            subtitle: [if (i.so('label') != null) i.s('label'), if (i.so('sku') != null) i.s('sku'), '${Fmt.money(i['unit_price'])} each'].join(' · '),
            value: Fmt.money(i['line_total']),
          ),
        if (can.b('revise'))
          Cell(
            icon: CupertinoIcons.pencil,
            iconColor: AppColors.tint,
            title: 'Change items, delivery or discount',
            onTap: () async {
              final r = await present(context, ReviseShopOrderScreen(order: o));
              if (r != null) _reload();
            },
          ),
      ],
    );
  }

  Widget _money(Json o) {
    final total = o.d('total');
    final paid = o.d('paid');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Panel(
        child: Column(children: [
          _line('Subtotal', Fmt.money(o['subtotal'])),
          if (o.d('discount_total') > 0) _line('Discount${o.so('coupon_code') != null ? ' (${o.s('coupon_code')})' : ''}', '−${Fmt.money(o['discount_total'])}'),
          if (o.s('fulfilment') == 'delivery') _line(o.s('shipping_label', 'Delivery'), o.d('shipping_total') > 0 ? Fmt.money(o['shipping_total']) : 'Free'),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Fact('Total', Fmt.money(total))),
            Expanded(child: Fact('Paid', Fmt.money(paid), color: AppColors.green)),
            Expanded(child: Fact('To pay', Fmt.money(o['balance']), color: o.d('balance') > 0 ? AppColors.orange : AppColors.label, align: CrossAxisAlignment.end)),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Stack(children: [
                Container(color: CupertinoDynamicColor.resolve(AppColors.fill, context)),
                FractionallySizedBox(
                  widthFactor: total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0),
                  child: Container(color: CupertinoDynamicColor.resolve(AppColors.green, context)),
                ),
              ]),
            ),
          ),
          if (o.m('can').b('pay') && o.s('payment_status') != 'pending') ...[
            const SizedBox(height: 12),
            TintedButton('Record Payment', icon: CupertinoIcons.money_dollar_circle, expand: true, onPressed: () => _pay(o)),
          ],
        ]),
      ),
    );
  }

  Widget _line(String a, String b) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [Expanded(child: Text(a, style: T.subhead(context))), Text(b, style: T.money(context, 15, w: FontWeight.w500))]),
      );

  Widget _fulfilment(Json o) {
    final pickup = o.s('fulfilment') == 'pickup';
    final a = o.m('address');
    final b = o.m('pickup_branch');
    return Section(header: pickup ? 'Pickup' : 'Delivery', children: [
      if (pickup)
        Cell(icon: CupertinoIcons.building_2_fill, iconColor: AppColors.teal, title: b.s('name', 'Branch'), subtitle: b.so('address'))
      else
        Cell(
          icon: CupertinoIcons.location_solid,
          iconColor: AppColors.blue,
          title: [a.s('line1'), if (a.so('line2') != null) a.s('line2')].join(', '),
          subtitle: [a.s('city'), a.s('state')].where((x) => x.isNotEmpty).join(', '),
          maxLines: 2,
          onTap: a.so('text') == null ? null : () => launchUrl(Uri.parse('https://maps.google.com/?q=${Uri.encodeComponent(a.s('text'))}'), mode: LaunchMode.externalApplication),
        ),
      if (o.so('courier') != null || o.so('tracking_number') != null)
        Cell(title: 'Courier', value: [o.s('courier'), o.s('tracking_number')].where((x) => x.isNotEmpty).join(' · ')),
      if (o.so('customer_note') != null) Cell(title: 'Customer’s note', subtitle: o.s('customer_note'), maxLines: 3),
    ]);
  }

  Widget _links(Json o) => Section(children: [
        if (o.has('order'))
          Cell(
            icon: CupertinoIcons.doc_text_fill,
            iconColor: AppColors.indigoSys,
            title: 'Order ${o.m('order').s('number')}',
            subtitle: 'Payments, handover and history',
            onTap: Session.to.can('View order') ? () => push(context, OrderScreen(id: o.m('order').s('id'), number: o.m('order').s('number'))) : null,
          ),
        if (o.has('customer'))
          Cell(
            icon: CupertinoIcons.person_fill,
            iconColor: AppColors.pink,
            title: o.m('customer').s('name'),
            subtitle: o.m('customer').so('number'),
            onTap: Session.to.can('View customer') ? () => push(context, CustomerScreen(id: o.m('customer').s('id'), name: o.m('customer').s('name'))) : null,
          ),
      ]);

  Widget _history(Json o) {
    final events = o.l('events');
    return Section(header: 'History', children: [
      if (o.m('can').b('note'))
        Cell(
          icon: CupertinoIcons.plus_bubble_fill,
          iconColor: AppColors.grey,
          title: 'Add a note',
          onTap: () => _note(o),
        ),
      for (final e in events.take(15))
        Cell(
          icon: switch (e.s('type')) { 'payment' => CupertinoIcons.money_dollar_circle_fill, 'note' => CupertinoIcons.text_bubble_fill, _ => CupertinoIcons.circle_fill },
          iconColor: e.s('type') == 'payment' ? AppColors.green : (e.s('type') == 'note' ? AppColors.grey : Status.color(e.s('status'))),
          title: e.so('status_label') ?? (e.s('type') == 'note' ? 'Note' : Fmt.words(e.s('type'))),
          subtitle: [
            if (e.so('note') != null) e.s('note'),
            [Fmt.dayTime(e.s('at')), if (e.so('by') != null) e.s('by'), if (e.b('customer_visible') && e.s('type') == 'note') 'customer can see'].join(' · '),
          ].join('\n'),
          maxLines: 2,
        ),
    ]);
  }

  /* -------------------------------- actions ------------------------------- */

  static const _advanceLabels = {
    'processing': 'Mark as Being Prepared',
    'ready_for_pickup': 'Ready for Pickup',
    'shipped': 'Mark as Sent',
    'delivered': 'Mark as Delivered',
  };

  String _advanceLabel(Json o, String to) => to == 'delivered' && o.s('fulfilment') == 'pickup' ? 'Mark as Collected' : (_advanceLabels[to] ?? Fmt.words(to));

  Widget? _primary(Json o) {
    final can = o.m('can');
    if (can.b('accept')) {
      return PrimaryButton(
        o.d('paid') > 0 ? 'Confirm Order' : 'Confirm Order (payment later)',
        icon: CupertinoIcons.checkmark_seal_fill,
        onPressed: () => _accept(o),
      );
    }
    if (o.s('payment_status') == 'pending' && can.b('pay')) {
      return PrimaryButton('Check Receipt & Record Payment', icon: CupertinoIcons.money_dollar_circle_fill, color: AppColors.green, onPressed: () => _pay(o));
    }
    if (can.b('advance') && o.l('next_statuses').isNotEmpty) {
      final next = o.l('next_statuses');
      // "Being prepared" is optional; offer the step that moves the parcel along.
      final main = next.firstWhere((n) => n.s('value') != 'processing', orElse: () => next.first).s('value');
      return PrimaryButton(_advanceLabel(o, main), icon: CupertinoIcons.cube_box_fill, onPressed: () => _advance(o, main));
    }
    return null;
  }

  Future<void> _menu(Json o) async {
    final can = o.m('can');
    final choice = await Dialogs.actions<String>(context, title: o.s('number'), actions: [
      if (can.b('accept')) const SheetAction('accept', 'Confirm Order'),
      if (o.m('whatsapp').so('customer_link') != null) const SheetAction('whatsapp', 'Send Order to Customer on WhatsApp'),
      if (can.b('pay')) const SheetAction('pay', 'Record Payment'),
      if (can.b('reject_proof')) const SheetAction('reject', 'Receipt Not Matched'),
      if (can.b('revise')) const SheetAction('revise', 'Change Items'),
      if (can.b('advance')) for (final n in o.l('next_statuses')) SheetAction('to:${n.s('value')}', _advanceLabel(o, n.s('value'))),
      if (can.b('note')) const SheetAction('note', 'Add a Note'),
      const SheetAction('copy', 'Copy Customer’s Order Link'),
      if (can.b('cancel')) const SheetAction('cancel', 'Cancel Order', destructive: true),
    ]);
    if (choice == null || !mounted) return;
    if (choice.startsWith('to:')) return _advance(o, choice.substring(3));
    switch (choice) {
      case 'accept':
        return _accept(o);
      case 'whatsapp':
        return _sendWhatsApp(o);
      case 'pay':
        return _pay(o);
      case 'reject':
        return _rejectProof(o);
      case 'revise': {
        final r = await present(context, ReviseShopOrderScreen(order: o));
        if (r != null) _reload();
      }
      case 'note':
        return _note(o);
      case 'copy': {
        Clipboard.setData(ClipboardData(text: o.s('order_url')));
        Toast.show(context, 'Order link copied');
      }
      case 'cancel':
        return _cancel(o);
    }
  }

  Future<void> _accept(Json o) async {
    final ok = await Dialogs.confirm(context,
        title: 'Confirm ${o.s('number')}?',
        message: 'This creates the customer and a confirmed order, and takes the items off the shelf.'
            '${o.d('balance') > 0 ? ' ${Fmt.money(o['balance'])} is still to be paid.' : ''}',
        confirm: 'Confirm');
    if (!ok || !mounted) return;
    await _do(() => Repo.acceptShopOrder(o.s('id')), 'Order confirmed');
    if (mounted && o.s('payment_method') == 'whatsapp') {
      final send = await Dialogs.confirm(context, title: 'Tell the customer?', message: 'Send them the order and how to pay on WhatsApp.', confirm: 'Open WhatsApp');
      if (send && mounted) {
        final fresh = await guard(context, () => Repo.shopOrder(o.s('id')));
        if (fresh != null && mounted) _sendWhatsApp(fresh);
      }
    }
  }

  Future<void> _pay(Json o) async {
    final r = await present(context, ShopPaymentScreen(order: o));
    if (r != null) _reload();
  }

  Future<void> _rejectProof(Json o) async {
    final reason = await Dialogs.prompt(context,
        title: 'Receipt not matched',
        message: 'The customer is told by e-mail and can send it again.',
        placeholder: 'e.g. No transfer of this amount yet',
        confirm: 'Send',
        destructive: true);
    if (reason == null || !mounted) return;
    await _do(() => Repo.rejectShopProof(o.s('id'), reason), 'The customer was told');
  }

  Future<void> _advance(Json o, String to) async {
    final r = await present(context, AdvanceShopOrderScreen(order: o, to: to, title: _advanceLabel(o, to)));
    if (r != null) _reload();
  }

  Future<void> _note(Json o) async {
    final r = await present(context, ShopNoteScreen(order: o));
    if (r != null) _reload();
  }

  Future<void> _cancel(Json o) async {
    final reason = await Dialogs.prompt(context,
        title: 'Cancel ${o.s('number')}?',
        message: o.d('paid') > 0
            ? 'The items go back on sale. ${Fmt.money(o['paid'])} paid stays as the customer’s credit — refund it from Payments if needed.'
            : 'The items go back on sale and the customer is told.',
        placeholder: 'Reason',
        confirm: 'Cancel Order',
        destructive: true);
    if (reason == null || !mounted) return;
    await _do(() => Repo.cancelShopOrder(o.s('id'), reason), 'Order cancelled');
  }
}

/// Full-screen picture (a transfer receipt, a product photo) with pinch to zoom.
class ImageViewer extends StatelessWidget {
  const ImageViewer({super.key, required this.url, this.title = ''});
  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.black,
      navigationBar: CupertinoNavigationBar(
        middle: Text(title, style: const TextStyle(color: CupertinoColors.white)),
        backgroundColor: const Color(0xCC000000),
        automaticallyImplyLeading: false,
        leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: () => Navigator.pop(context), child: const Text('Done')),
        border: null,
      ),
      child: SafeArea(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(CupertinoIcons.photo, color: CupertinoColors.systemGrey, size: 48)),
          ),
        ),
      ),
    );
  }
}
