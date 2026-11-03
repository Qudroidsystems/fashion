import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/motion.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';
import '../attendance/attendance_screens.dart';
import '../customers/customer_form_screen.dart';
import '../customers/customer_screen.dart';
import '../inventory/item_screen.dart';
import '../more/notifications_screen.dart';
import '../orders/new_order_screen.dart';
import '../orders/order_screen.dart';
import '../orders/orders_screen.dart';
import '../pos/till_screen.dart';
import '../production/fittings_screen.dart';
import '../store/online_orders_screen.dart';

/// The house at a glance: money, what's due, the workroom, stock and follow-ups.
/// Each block appears only when the person's role and the plan allow it.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Json? _data;
  Json? _attendance;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _loadAttendance();
    try {
      final d = await Repo.dashboard();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
    Session.to.refreshUnread();
  }

  /// Attendance is optional: an older server without it simply hides the card.
  Future<void> _loadAttendance() async {
    try {
      final a = await Repo.myAttendance(days: 1);
      if (mounted) setState(() => _attendance = a.m('today'));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    final d = _data ?? {};
    return LargeTitlePage(
      title: 'Today',
      onRefresh: _load,
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => push(context, const NotificationsScreen()),
        child: const Icon(CupertinoIcons.bell),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              '${DateFormat('EEEE d MMMM').format(DateTime.now())} · ${s.houseName}',
              style: T.subhead(context, w: FontWeight.w500),
            ),
          ),
        ),
        SliverToBoxAdapter(child: Appear(child: _QuickActions(onChanged: _load))),
        if (_attendance != null)
          SliverToBoxAdapter(
            child: Appear(
              delay: Motion.stagger(1),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: AttendanceTodayCard(today: _attendance!, onScanned: _loadAttendance),
              ),
            ),
          ),
        if (_loading && _data == null)
          const SliverToBoxAdapter(child: SkeletonList(rows: 4, leading: false, header: true))
        else if (_data == null && _error != null && !(_error is ApiException && (_error as ApiException).isNotFound))
          SliverToBoxAdapter(child: Appear(child: ErrorView(error: _error!, onRetry: _load)))
        else
          ..._blocks(d).indexed.map((e) => SliverToBoxAdapter(child: Appear(delay: Motion.stagger(e.$1 + 1, stepMs: 60), child: e.$2))),
      ],
    );
  }
}

extension on _TodayScreenState {
  List<Widget> _blocks(Json d) => [
        if (d.has('money')) _MoneyCard(money: d.m('money'), chart: d.l('chart')),
        if (d.has('orders')) _OrdersBlock(orders: d.m('orders')),
        if (d.has('online')) _OnlineBlock(online: d.m('online')),
        if (d.has('my_work') || d.l('fittings_today').isNotEmpty) _MyWork(work: d.m('my_work'), fittings: d.l('fittings_today')),
        if (d.l('due_soon').isNotEmpty) _DueSoon(items: d.l('due_soon')),
        if (d.l('workload').isNotEmpty) _Workload(rows: d.l('workload')),
        if (d.l('low_stock').isNotEmpty) _LowStock(rows: d.l('low_stock')),
        if (d.l('follow_ups').isNotEmpty) _FollowUps(rows: d.l('follow_ups')),
        if (_data == null)
          const EmptyState(
            icon: CupertinoIcons.chart_bar_square,
            title: 'Your day at a glance',
            message: 'Update the platform to see money, orders due and the workroom here.',
          ),
      ];
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    final items = <Widget>[
      if (s.can('Create order'))
        QuickAction(
          icon: CupertinoIcons.plus_rectangle_on_rectangle,
          label: 'New order',
          onTap: () async {
            final r = await present(context, const NewOrderScreen());
            if (r is Json && context.mounted) {
              onChanged();
              push(context, OrderScreen(id: r.s('id'), number: r.s('number')));
            }
          },
        ),
      if (s.can('Create customer') || s.can('Update customer'))
        QuickAction(
          icon: CupertinoIcons.person_badge_plus,
          label: 'Customer',
          onTap: () async {
            final r = await present(context, const CustomerFormScreen());
            if (r is Json && context.mounted) push(context, CustomerScreen(id: r.s('id'), name: r.s('name')));
          },
        ),
      if (s.can('Manage fitting'))
        QuickAction(icon: CupertinoIcons.calendar, label: 'Fittings', onTap: () => push(context, const FittingsScreen())),
      if (s.can('Use POS'))
        QuickAction(icon: CupertinoIcons.cart, label: 'Till', onTap: () => present(context, const TillScreen())),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 10), items[i]],
      ]),
    );
  }
}

class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.money, required this.chart});
  final Json money;
  final List<Json> chart;

  @override
  Widget build(BuildContext context) {
    final values = chart.map((c) => c.d('amount')).toList();
    final labels = chart.map((c) => c.so('label') ?? Fmt.dayShort(c.s('date'))).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Collected today', style: T.footnote(context, w: FontWeight.w500)),
            const SizedBox(height: 2),
            CountUp(
              value: (money['collected_today'] as num?)?.toDouble() ?? double.tryParse('${money['collected_today']}') ?? 0,
              format: Fmt.money,
              style: T.money(context, 34, w: FontWeight.w700),
            ),
            if (money.has('collected_month'))
              Text('${Fmt.money(money['collected_month'])} this month', style: T.subhead(context)),
            if (values.isNotEmpty) ...[
              const SizedBox(height: 16),
              BarChart(values: values, labels: labels, height: 90),
            ],
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          if (money.has('owed'))
            Expanded(
              child: Metric(
                label: 'Owed to you',
                value: Fmt.money(money['owed'], compact: true),
                caption: money.has('owed_handed_over') ? '${Fmt.money(money['owed_handed_over'], compact: true)} on collected garments' : null,
                icon: CupertinoIcons.hourglass,
                color: AppColors.orange,
              ),
            ),
          if (money.has('owed') && money.has('deposits_held')) const SizedBox(width: 10),
          if (money.has('deposits_held'))
            Expanded(
              child: Metric(
                label: 'Deposits held',
                value: Fmt.money(money['deposits_held'], compact: true),
                caption: money.has('sales_earned') ? '${Fmt.money(money['sales_earned'], compact: true)} earned this month' : null,
                icon: CupertinoIcons.lock_shield,
                color: AppColors.teal,
              ),
            ),
        ]),
      ]),
    );
  }
}

class _OrdersBlock extends StatelessWidget {
  const _OrdersBlock({required this.orders});
  final Json orders;

  @override
  Widget build(BuildContext context) {
    final pipeline = orders.l('pipeline');
    final colors = {for (final p in pipeline) p.s('status'): Status.color(p.s('status'))};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Heading('Orders', action: 'See All', onAction: () => push(context, const OrdersScreen(standalone: true))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Expanded(
            child: Metric(
              label: 'Open',
              value: '${orders.i('open')}',
              icon: CupertinoIcons.bag,
              onTap: () => push(context, const OrdersScreen(standalone: true)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Metric(
              label: 'Due this week',
              value: '${orders.i('due_this_week')}',
              icon: CupertinoIcons.calendar_today,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Metric(
              label: 'Late',
              value: '${orders.i('late')}',
              icon: CupertinoIcons.exclamationmark_triangle,
              color: orders.i('late') > 0 ? AppColors.red : AppColors.grey,
            ),
          ),
        ]),
      ),
      if (pipeline.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SplitBar(parts: [for (final p in pipeline) (p.d('count'), colors[p.s('status')]!)]),
              const SizedBox(height: 12),
              Wrap(spacing: 14, runSpacing: 8, children: [
                for (final p in pipeline)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: CupertinoDynamicColor.resolve(colors[p.s('status')]!, context), shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text('${p.s('label')} ', style: T.footnote(context)),
                    Text(p.s('count'), style: T.footnote(context, color: AppColors.label, w: FontWeight.w600)),
                  ]),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

class _MyWork extends StatelessWidget {
  const _MyWork({required this.work, required this.fittings});
  final Json work;
  final List<Json> fittings;

  @override
  Widget build(BuildContext context) {
    final open = work.i('open');
    final done = work.i('done_today');
    final overdue = work.i('overdue');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Heading('Your work'),
      if (work.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Panel(
            child: Row(children: [
              Ring(
                progress: open + done == 0 ? 0 : done / (open + done),
                color: AppColors.green,
                child: Text('$done', style: T.headline(context)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${Fmt.plural(open, 'task')} open', style: T.headline(context)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      '$done done today',
                      if (work.i('due_today') > 0) '${work.i('due_today')} due today',
                      if (overdue > 0) '$overdue overdue',
                    ].join(' · '),
                    style: T.subhead(context, color: overdue > 0 ? AppColors.red : null),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      if (fittings.isNotEmpty) ...[
        const SizedBox(height: 10),
        Section(header: 'Fittings today', children: [
          for (final f in fittings)
            Cell(
              leading: _TimeBadge(time: f.s('scheduled_at')),
              title: f.s('customer', 'Customer'),
              subtitle: [f.s('order'), if (f.so('garment') != null) f.s('garment')].where((x) => x.isNotEmpty).join(' · '),
              trailing: Status.pill(f.s('status')),
              onTap: () => push(context, const FittingsScreen()),
            ),
        ]),
      ],
    ]);
  }
}

class _TimeBadge extends StatelessWidget {
  const _TimeBadge({required this.time});
  final String time;

  @override
  Widget build(BuildContext context) {
    final d = Fmt.date(time);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: CupertinoDynamicColor.resolve(AppColors.tint, context).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(d == null ? '' : DateFormat('HH:mm').format(d), style: T.caption(context, color: AppColors.tint, w: FontWeight.w700)),
    );
  }
}

class _DueSoon extends StatelessWidget {
  const _DueSoon({required this.items});
  final List<Json> items;

  @override
  Widget build(BuildContext context) {
    return Section(header: 'Due soon', children: [
      for (final o in items.take(8))
        Builder(builder: (context) {
          final (text, color) = Status.due(o.s('promised_date'));
          return Cell(
            title: o.m('customer').s('name', o.s('number')),
            subtitle: '${o.s('number')}${o.so('title') != null ? ' · ${o.s('title')}' : ''}',
            trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(text, style: T.footnote(context, color: color, w: FontWeight.w600)),
              const SizedBox(height: 3),
              Status.pill(o.s('status'), label: o.so('status_label')),
            ]),
            onTap: () => push(context, OrderScreen(id: o.s('id'), number: o.s('number'))),
          );
        }),
    ]);
  }
}

class _Workload extends StatelessWidget {
  const _Workload({required this.rows});
  final List<Json> rows;

  @override
  Widget build(BuildContext context) {
    final max = rows.fold<int>(1, (a, r) => r.i('open') > a ? r.i('open') : a);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Heading('Workroom load'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Panel(
          child: Column(children: [
            for (final r in rows.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Avatar(r.s('name'), size: 28),
                  const SizedBox(width: 10),
                  SizedBox(width: 90, child: Text(r.s('name'), style: T.subhead(context, color: AppColors.label), overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SplitBar(height: 8, parts: [
                      ((r.i('open') - r.i('overdue')).toDouble(), AppColors.tint),
                      (r.d('overdue'), AppColors.red),
                      ((max - r.i('open')).toDouble(), const Color(0x00000000)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  Text('${r.i('open')}', style: T.money(context, 15)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}

class _LowStock extends StatelessWidget {
  const _LowStock({required this.rows});
  final List<Json> rows;

  @override
  Widget build(BuildContext context) {
    return Section(header: 'Running low', children: [
      for (final r in rows.take(6))
        Cell(
          icon: CupertinoIcons.cube_box,
          iconColor: AppColors.orange,
          title: r.s('item'),
          subtitle: [r.so('branch'), 'reorder at ${Fmt.qty(r['reorder_level'])} ${r.s('unit')}'].whereType<String>().join(' · '),
          value: '${Fmt.qty(r['available'])} ${r.s('unit')}',
          onTap: r.so('item_id') == null ? null : () => push(context, ItemScreen(id: r.s('item_id'), name: r.s('item'))),
        ),
    ]);
  }
}

class _FollowUps extends StatelessWidget {
  const _FollowUps({required this.rows});
  final List<Json> rows;

  @override
  Widget build(BuildContext context) {
    return Section(header: 'Follow-ups', children: [
      for (final f in rows.take(6))
        Cell(
          icon: CupertinoIcons.phone_arrow_up_right,
          iconColor: f.b('overdue') ? AppColors.red : AppColors.blue,
          title: f.s('title'),
          subtitle: [f.m('customer').s('name'), if (f.so('due_at') != null) Fmt.relative(f.s('due_at'))].where((x) => x.isNotEmpty).join(' · '),
          onTap: f.m('customer').so('id') == null
              ? null
              : () => push(context, CustomerScreen(id: f.m('customer').s('id'), name: f.m('customer').s('name'))),
        ),
    ]);
  }
}

/// Online shop and WhatsApp orders waiting for someone.
class _OnlineBlock extends StatelessWidget {
  const _OnlineBlock({required this.online});
  final Json online;

  @override
  Widget build(BuildContext context) {
    final confirm = online.i('to_confirm');
    final receipts = online.i('receipts');
    final send = online.i('to_send');
    void open(String tab) => push(context, OnlineOrdersScreen(initialTab: tab));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Heading('Online orders', action: 'See All', onAction: () => open('action')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Expanded(
            child: Metric(
              label: 'To confirm',
              value: '$confirm',
              icon: CupertinoIcons.chat_bubble_2,
              color: confirm > 0 ? AppColors.orange : AppColors.grey,
              onTap: () => open('confirm'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Metric(
              label: 'Receipts',
              value: '$receipts',
              icon: CupertinoIcons.doc_text_viewfinder,
              color: receipts > 0 ? AppColors.red : AppColors.grey,
              onTap: () => open('payments'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Metric(
              label: 'To send',
              value: '$send',
              icon: CupertinoIcons.cube_box,
              color: send > 0 ? AppColors.blue : AppColors.grey,
              onTap: () => open('fulfil'),
            ),
          ),
        ]),
      ),
      if (online.i('today') > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text('${Fmt.plural(online.i('today'), 'online order')} today · ${Fmt.money(online['today_total'])}', style: T.footnote(context)),
        ),
    ]);
  }
}
