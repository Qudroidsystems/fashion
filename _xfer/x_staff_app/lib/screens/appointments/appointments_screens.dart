import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/motion.dart';
import '../../widgets/ui.dart';
import '../customers/customer_screen.dart';
import '../customers/customers_screen.dart';
import '../orders/order_screen.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

Color _statusColor(Json e) => e.b('needs_outcome')
    ? AppColors.orange
    : switch (e.s('status')) {
        'done' => AppColors.green,
        'no_show' => AppColors.orange,
        'cancelled' => AppColors.grey,
        _ => AppColors.blue,
      };

/* ================================ the diary ================================ */

/// A week of appointments and fittings, by day. Swipe the week strip or use the arrows.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  DateTime _from = _day(DateTime.now());
  int _v = 0;

  void _shift(int days) {
    HapticFeedback.selectionClick();
    setState(() => _from = _from.add(Duration(days: days)));
  }

  bool get _isThisWeek => _sameDay(_from, _day(DateTime.now()));

  Future<void> _book() async {
    final r = await present<Json>(context, const BookAppointmentScreen());
    if (r != null && mounted) {
      setState(() => _v++);
      push(context, AppointmentScreen(id: r.s('id')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final to = _from.add(const Duration(days: 6));
    final range = '${DateFormat('d MMM').format(_from)} – ${DateFormat('d MMM').format(to)}';
    return DetailPage(
      title: 'Appointments',
      trailing: CupertinoButton(padding: EdgeInsets.zero, onPressed: _book, child: const Icon(CupertinoIcons.add)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
          child: Row(children: [
            CupertinoButton(padding: const EdgeInsets.all(8), onPressed: () => _shift(-7), child: const Icon(CupertinoIcons.chevron_left)),
            Expanded(
              child: Column(children: [
                Swap(child: Text(_isThisWeek ? 'Next 7 days' : range, key: ValueKey(range), style: T.headline(context))),
                if (!_isThisWeek)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 24),
                    onPressed: () => setState(() => _from = _day(DateTime.now())),
                    child: Text('Back to today', style: T.footnote(context, color: AppColors.tint)),
                  )
                else
                  Text(range, style: T.footnote(context)),
              ]),
            ),
            CupertinoButton(padding: const EdgeInsets.all(8), onPressed: () => _shift(7), child: const Icon(CupertinoIcons.chevron_right)),
          ]),
        ),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 500) _shift(v < 0 ? 7 : -7);
            },
            child: Async<List<Json>>(
              key: ValueKey('${Fmt.apiDate(_from)}$_v'),
              load: () => Repo.appointments(from: Fmt.apiDate(_from), days: 7),
              loading: const SkeletonList(rows: 6),
              builder: (context, days, reload) {
                if (days.isEmpty) {
                  return ListView(children: [
                    const EmptyState(icon: CupertinoIcons.calendar, title: 'Nothing booked', message: 'Tap + to book a consultation, measurement or collection.'),
                  ]);
                }
                var i = 0;
                return CustomScrollView(physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), slivers: [
                  CupertinoSliverRefreshControl(onRefresh: reload),
                  for (final d in days)
                    SliverToBoxAdapter(
                      child: Appear(
                        delay: Motion.stagger(i++, stepMs: 45),
                        child: Section(
                          header: _dayLabel(d.s('date')),
                          children: [
                            for (final e in d.l('entries'))
                              _EntryCell(e: e, onChanged: () => setState(() => _v++)),
                          ],
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 30)),
                ]);
              },
            ),
          ),
        ),
      ]),
    );
  }

  String _dayLabel(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    final today = _day(DateTime.now());
    if (_sameDay(d, today)) return 'Today';
    if (_sameDay(d, today.add(const Duration(days: 1)))) return 'Tomorrow';
    return DateFormat('EEEE d MMM').format(d);
  }
}

class _EntryCell extends StatelessWidget {
  const _EntryCell({required this.e, required this.onChanged});
  final Json e;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final at = Fmt.date(e.s('starts_at'));
    final fitting = e.s('kind') == 'fitting';
    return Cell(
      leading: Container(
        width: 52,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: CupertinoDynamicColor.resolve(fitting ? AppColors.purple : AppColors.tint, context).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(at == null ? '' : DateFormat('HH:mm').format(at), style: T.subhead(context, color: fitting ? AppColors.purple : AppColors.tint, w: FontWeight.w700)),
          Text('${e.i('duration_minutes')}m', style: T.caption2(context)),
        ]),
      ),
      title: e.m('customer').s('name', 'Customer'),
      subtitle: [
        fitting ? 'Fitting${e.s('title') != 'Fitting' ? ' · ${e.s('title')}' : ''}' : e.s('type_label'),
        if (e.so('staff') != null) 'with ${e.s('staff')}',
        if (e.m('order').isNotEmpty) e.m('order').s('number'),
      ].join(' · '),
      trailing: Pill(e.b('needs_outcome') ? 'Outcome?' : e.s('status_label'), color: _statusColor(e)),
      onTap: () async {
        if (fitting) {
          if (e.m('order').isNotEmpty) push(context, OrderScreen(id: e.m('order').s('id'), number: e.m('order').s('number')));
          return;
        }
        await push(context, AppointmentScreen(id: e.s('id')));
        onChanged();
      },
    );
  }
}

/* ================================ one appointment ============================ */

class AppointmentScreen extends StatefulWidget {
  const AppointmentScreen({super.key, required this.id});
  final String id;

  @override
  State<AppointmentScreen> createState() => _AppointmentScreenState();
}

class _AppointmentScreenState extends State<AppointmentScreen> {
  final _async = GlobalKey<AsyncState<Json>>();

  Future<void> _run(Future<Json> Function() action, String done) async {
    final r = await guard(context, action);
    if (r != null && mounted) {
      HapticFeedback.mediumImpact();
      Toast.show(context, done);
      _async.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      key: _async,
      load: () => Repo.appointment(widget.id),
      shell: (b) => DetailPage(title: 'Appointment', child: b),
      loading: const DetailPage(title: 'Appointment', child: SkeletonList(rows: 5, header: true)),
      builder: (context, a, reload) {
        final open = a.s('status') == 'booked';
        final c = a.m('customer');
        final at = Fmt.date(a.s('starts_at'));
        return DetailPage(
          title: a.s('type_label'),
          child: CustomScrollView(physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), slivers: [
            CupertinoSliverRefreshControl(onRefresh: reload),
            SliverToBoxAdapter(
              child: Appear(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Pill(a.b('needs_outcome') ? 'Needs outcome' : a.s('status_label'), color: _statusColor(a)),
                        const Spacer(),
                        Text(a.s('number'), style: T.caption(context)),
                      ]),
                      const SizedBox(height: 10),
                      Text(at == null ? '' : DateFormat('EEEE d MMMM').format(at), style: T.title3(context)),
                      Text(at == null ? '' : '${DateFormat.jm().format(at)} · ${a.i('duration_minutes')} minutes', style: T.subhead(context)),
                      const SizedBox(height: 14),
                      Pressable(
                        onTap: () => push(context, CustomerScreen(id: c.s('id'), name: c.s('name'))),
                        child: Row(children: [
                          Avatar(c.s('name'), size: 38),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.s('name'), style: T.headline(context)),
                            if (c.so('phone') != null) Text(c.s('phone'), style: T.footnote(context)),
                          ])),
                          if (c.so('phone') != null)
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => launchUrl(Uri.parse('tel:${c.s('phone')}')),
                              child: const Icon(CupertinoIcons.phone_circle_fill, size: 34),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            if (open)
              SliverToBoxAdapter(
                child: Appear(
                  delay: Motion.stagger(1),
                  child: Section(children: [
                    Cell(
                      icon: CupertinoIcons.checkmark_alt_circle_fill,
                      iconColor: AppColors.green,
                      title: 'Done',
                      onTap: () async {
                        final note = await Dialogs.prompt(context, title: 'How did it go?', placeholder: 'Optional notes', required: false, confirm: 'Save');
                        if (note != null) _run(() => Repo.appointmentStatus(widget.id, 'done', note: note), 'Marked as done');
                      },
                    ),
                    Cell(
                      icon: CupertinoIcons.person_crop_circle_badge_xmark,
                      iconColor: AppColors.orange,
                      title: 'Didn’t come',
                      onTap: () => _run(() => Repo.appointmentStatus(widget.id, 'no_show'), 'Marked as didn’t come'),
                    ),
                    Cell(
                      icon: CupertinoIcons.calendar_badge_plus,
                      iconColor: AppColors.blue,
                      title: 'Move it',
                      subtitle: 'The customer gets the new time',
                      onTap: () async {
                        final d = await Dialogs.pickDate(context, initial: at, min: DateTime.now(), withTime: true);
                        if (d != null) _run(() => Repo.rescheduleAppointment(widget.id, Fmt.apiDateTime(d)), 'Moved');
                      },
                    ),
                    Cell(
                      icon: CupertinoIcons.xmark_circle_fill,
                      iconColor: AppColors.grey,
                      title: 'Cancel it',
                      destructive: true,
                      onTap: () async {
                        final why = await Dialogs.prompt(context, title: 'Why is it cancelled?', placeholder: 'e.g. Customer travelling', confirm: 'Cancel Appointment');
                        if (why != null && why.isNotEmpty) _run(() => Repo.appointmentStatus(widget.id, 'cancelled', note: why), 'Cancelled');
                      },
                    ),
                  ]),
                ),
              ),
            SliverToBoxAdapter(
              child: Appear(
                delay: Motion.stagger(2),
                child: Section(header: 'Details', children: [
                  if (a.so('staff') != null) Cell(title: 'With', value: a.s('staff')),
                  if (a.so('branch') != null) Cell(title: 'Branch', value: a.s('branch')),
                  if (a.m('order').isNotEmpty)
                    Cell(title: 'Order', value: a.m('order').s('number'), onTap: () => push(context, OrderScreen(id: a.m('order').s('id'), number: a.m('order').s('number')))),
                  if (a.so('booked_by') != null) Cell(title: 'Booked by', value: a.s('booked_by')),
                  if (a.so('notes') != null) Cell(title: 'Notes', subtitle: a.s('notes'), maxLines: 3),
                  if (a.so('outcome') != null) Cell(title: 'What happened', subtitle: a.s('outcome'), maxLines: 3),
                  if (a.so('cancel_reason') != null) Cell(title: 'Why cancelled', subtitle: a.s('cancel_reason'), maxLines: 3),
                ]),
              ),
            ),
            if (a.l('messages').isNotEmpty)
              SliverToBoxAdapter(
                child: Appear(
                  delay: Motion.stagger(3),
                  child: Section(header: 'Messages to ${c.s('name').split(' ').first}', children: [
                    for (final m in a.l('messages'))
                      Cell(
                        title: m.s('label'),
                        subtitle: Fmt.dayTime(m.s('at')),
                        trailing: Pill(
                          switch (m.s('status')) { 'sent' => m.s('result', 'Sent'), 'failed' => 'Not sent', 'cancelled' => 'Stopped', _ => 'Will send' },
                          color: switch (m.s('status')) { 'sent' => AppColors.green, 'failed' => AppColors.red, 'cancelled' => AppColors.grey, _ => AppColors.blue },
                        ),
                      ),
                  ]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
        );
      },
    );
  }
}

/* ================================== book ================================== */

class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({super.key, this.customer});
  final Json? customer;

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  Json? _customer;
  String _type = 'consultation';
  DateTime? _at;
  int _minutes = 30;
  Json? _staff;
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  List<Json> _types = const [];
  List<Json> _people = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    Repo.appointmentMeta().then((m) {
      if (mounted) setState(() => _types = m.l('types'));
    }, onError: (_) {});
    Repo.staff().then((p) {
      if (mounted) setState(() => _people = p);
    }, onError: (_) {});
  }

  String get _typeLabel => _types.where((t) => t.s('value') == _type).map((t) => t.s('label')).firstOrNull ?? Fmt.words(_type);

  Future<void> _save({bool anyway = false}) async {
    if (_customer == null) return Toast.error(context, 'Choose the customer.');
    if (_at == null) return Toast.error(context, 'Choose the date and time.');
    setState(() => _busy = true);
    try {
      final r = await Repo.bookAppointment({
        'customer': _customer!.s('id'),
        'type': _type,
        'starts_at': Fmt.apiDateTime(_at!),
        'duration_minutes': _minutes,
        if (_staff != null) 'staff_id': _staff!.i('id'),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
        if (anyway) 'allow_clash': true,
      });
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      Toast.show(context, 'Booked. ${_customer!.s('name').split(' ').first} gets a confirmation.');
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final clash = e.field('starts_at');
      if (clash != null && clash.contains('already have')) {
        final ok = await Dialogs.confirm(context, title: 'They’re busy then', message: clash.replaceAll(RegExp(r' Choose another.*'), ''), confirm: 'Book Anyway');
        if (ok) _save(anyway: true);
      } else {
        Toast.error(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Book Appointment',
      actionLabel: 'Book',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 12),
        Section(children: [
          PickerRow(
            label: 'Customer',
            value: _customer?.s('name') ?? 'Choose',
            onTap: widget.customer != null
                ? () {}
                : () async {
                    final c = await CustomerPicker.pick(context);
                    if (c != null) setState(() => _customer = c);
                  },
          ),
          PickerRow(
            label: 'What for',
            value: _typeLabel,
            onTap: () async {
              if (_types.isEmpty) return;
              final r = await Dialogs.choose<Json>(context, title: 'What for', items: _types, label: (t) => t.s('label'), selected: _types.where((t) => t.s('value') == _type).firstOrNull);
              if (r != null) setState(() => _type = r.s('value'));
            },
          ),
        ]),
        Section(header: 'When', children: [
          PickerRow(
            label: 'Date and time',
            value: _at == null ? 'Choose' : DateFormat('EEE d MMM, h:mm a').format(_at!),
            onTap: () async {
              final now = DateTime.now();
              final d = await Dialogs.pickDate(context, initial: _at ?? DateTime(now.year, now.month, now.day + 1, 10), min: now, withTime: true);
              if (d != null) setState(() => _at = d);
            },
          ),
          PickerRow(
            label: 'How long',
            value: _minutes < 60 ? '$_minutes minutes' : '${_minutes ~/ 60}h${_minutes % 60 == 0 ? '' : ' ${_minutes % 60}m'}',
            onTap: () async {
              final m = await Dialogs.actions<int>(context, title: 'How long', actions: const [
                SheetAction(15, '15 minutes'),
                SheetAction(30, '30 minutes'),
                SheetAction(45, '45 minutes'),
                SheetAction(60, '1 hour'),
                SheetAction(90, '1½ hours'),
                SheetAction(120, '2 hours'),
              ]);
              if (m != null) setState(() => _minutes = m);
            },
          ),
          PickerRow(
            label: 'With',
            value: _staff?.s('name') ?? 'Anyone',
            onTap: () async {
              if (_people.isEmpty) return;
              final r = await Dialogs.choose<Json>(context, title: 'With', items: _people, label: (p) => p.s('name'), subtitle: (p) => p.s('job_title'), selected: _staff);
              if (r != null) setState(() => _staff = r);
            },
          ),
        ]),
        Section(
          footer: 'They get a confirmation now and a reminder the day before (as set in Customer messages on the website).',
          children: [FieldRow(label: 'Notes', controller: _notes, maxLines: 3, placeholder: 'e.g. Bride and two bridesmaids')],
        ),
      ]),
    );
  }
}
