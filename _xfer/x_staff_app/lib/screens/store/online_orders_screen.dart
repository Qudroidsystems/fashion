import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';
import 'online_order_screen.dart';
import 'take_order_screen.dart';

/// Orders from the shop website and the ones reps take on WhatsApp — the same lists as
/// Online Store › Orders on the web (needs action, to confirm, receipts to check, to send…).
class OnlineOrdersScreen extends StatefulWidget {
  const OnlineOrdersScreen({super.key, this.initialTab = 'action'});
  final String initialTab;

  @override
  State<OnlineOrdersScreen> createState() => _OnlineOrdersScreenState();
}

class _OnlineOrdersScreenState extends State<OnlineOrdersScreen> {
  late String _tab = widget.initialTab;
  final _list = GlobalKey<PagedListPageState>();
  List<Json> _tabs = const [
    {'value': 'action', 'label': 'Needs action'},
    {'value': 'confirm', 'label': 'To confirm'},
    {'value': 'payments', 'label': 'Receipts to check'},
    {'value': 'fulfil', 'label': 'To pack & send'},
    {'value': 'transit', 'label': 'On the way / pickup'},
    {'value': 'card', 'label': 'Unpaid card checkouts'},
    {'value': 'done', 'label': 'Delivered'},
    {'value': 'cancelled', 'label': 'Cancelled'},
    {'value': 'all', 'label': 'All'},
  ];
  bool? _open;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    try {
      final s = await Repo.storeSummary();
      if (!mounted) return;
      setState(() {
        if (s.l('tabs').isNotEmpty) _tabs = s.l('tabs');
        _open = s.b('open');
      });
      Session.to.refreshOnline();
    } catch (_) {}
  }

  Future<void> _refresh() async {
    _loadSummary();
    await _list.currentState?.refresh();
  }

  Future<void> _openOrder(Json o, VoidCallback refresh) async {
    await push(context, OnlineOrderScreen(id: o.s('id'), number: o.s('number')));
    refresh();
    _loadSummary();
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    return PagedListPage(
      key: _list,
      title: 'Online Orders',
      previousPageTitle: 'Back',
      filterKey: _tab,
      searchPlaceholder: 'Number, name or phone',
      fetch: (page, q) => Repo.shopOrders(tab: _tab, q: q, page: page),
      trailing: s.can('Manage online orders')
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              child: const Icon(CupertinoIcons.add),
              onPressed: () async {
                final r = await present(context, const TakeOrderScreen());
                if (r is Json && mounted) {
                  _refresh();
                  push(context, OnlineOrderScreen(id: r.s('id'), number: r.s('number')));
                }
              },
            )
          : null,
      header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_open == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Panel(
              color: AppColors.orange.withValues(alpha: 0.12),
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 18, color: CupertinoDynamicColor.resolve(AppColors.orange, context)),
                const SizedBox(width: 10),
                Expanded(child: Text('The shop is closed to customers. Open it on the web in Online Store › Shop settings. You can still take WhatsApp orders here.', style: T.footnote(context, color: AppColors.label))),
              ]),
            ),
          ),
        TabChips(
          tabs: _tabs,
          value: _tab,
          onChanged: (v) {
            setState(() => _tab = v);
            _loadSummary();
          },
        ),
      ]),
      empty: EmptyState(
        icon: CupertinoIcons.bag_badge_plus,
        title: switch (_tab) {
          'action' => 'All caught up',
          'confirm' => 'Nothing to confirm',
          'payments' => 'No receipts to check',
          'fulfil' => 'Nothing to send',
          _ => 'No orders here',
        },
        message: _tab == 'action' ? 'New shop and WhatsApp orders that need someone appear here.' : null,
      ),
      itemBuilder: (context, o, refresh) => ShopOrderRow(o: o, onTap: () => _openOrder(o, refresh)),
    );
  }
}

/// Horizontally scrolling filter chips with counts (too many tabs for a segmented control).
class TabChips extends StatelessWidget {
  const TabChips({super.key, required this.tabs, required this.value, required this.onChanged});
  final List<Json> tabs;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tint = CupertinoDynamicColor.resolve(AppColors.tint, context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        itemCount: tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final t = tabs[i];
          final on = t.s('value') == value;
          final n = t.has('count') ? t.i('count') : null;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(t.s('value'));
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? tint : CupertinoDynamicColor.resolve(AppColors.card, context),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(t.s('label'), style: T.footnote(context, color: on ? CupertinoColors.white : AppColors.label, w: FontWeight.w600)),
                if (n != null && n > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: on ? CupertinoColors.white.withValues(alpha: 0.25) : CupertinoDynamicColor.resolve(AppColors.red, context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$n', style: T.caption2(context, color: CupertinoColors.white, w: FontWeight.w700)),
                  ),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }
}

class ShopOrderRow extends StatelessWidget {
  const ShopOrderRow({super.key, required this.o, this.onTap});
  final Json o;
  final VoidCallback? onTap;

  static IconData sourceIcon(Json o) {
    if (o.s('payment_method') == 'whatsapp' || o.s('source') == 'whatsapp') return CupertinoIcons.chat_bubble_2_fill;
    if (o.s('source') == 'phone') return CupertinoIcons.phone_fill;
    return CupertinoIcons.globe;
  }

  @override
  Widget build(BuildContext context) {
    final status = o.s('status');
    final balance = o.d('balance');
    return Cell(
      leading: Stack(clipBehavior: Clip.none, children: [
        Picture(o.so('image_url'), width: 40, height: 40, radius: 8, icon: CupertinoIcons.bag),
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: CupertinoDynamicColor.resolve(AppColors.card, context),
              shape: BoxShape.circle,
            ),
            child: Icon(sourceIcon(o), size: 12, color: CupertinoDynamicColor.resolve(AppColors.tint, context)),
          ),
        ),
      ]),
      title: o.s('name', o.s('number')),
      subtitle: [o.s('number'), o.s('items_text'), Fmt.relative(o.s('created_at'))].where((x) => x.isNotEmpty).join(' · '),
      trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Status.pill(status, label: o.so('status_label')),
        const SizedBox(height: 4),
        Text(Fmt.money(o['total']), style: T.money(context, 15)),
        if (o.b('proof_waiting'))
          Text('Receipt to check', style: T.caption(context, color: AppColors.orange, w: FontWeight.w600))
        else if (balance > 0 && status != 'cancelled')
          Text('${Fmt.money(balance)} to pay', style: T.caption(context))
        else if (o.s('payment_status') == 'paid')
          Text('Paid', style: T.caption(context, color: AppColors.green, w: FontWeight.w600)),
      ]),
      onTap: onTap,
    );
  }
}
