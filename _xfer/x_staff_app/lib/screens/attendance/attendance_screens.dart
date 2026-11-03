import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/motion.dart';
import '../../widgets/ui.dart';
import 'scan_screen.dart';

String hoursMinutes(int m) => m <= 0 ? '—' : (m < 60 ? '$m min' : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m');

/// Opens the scanner and returns the result (so callers can refresh).
Future<Json?> scanAttendance(BuildContext context) async {
  HapticFeedback.selectionClick();
  final r = await Navigator.of(context, rootNavigator: true).push<Json>(
    CupertinoPageRoute(fullscreenDialog: true, builder: (_) => const ScanAttendanceScreen()),
  );
  return r;
}

/* ============================== today card =============================== */

/// "You're in since 8:05 AM · 3h 12m" with a big Scan button. Used on Today and in the drawer.
class AttendanceTodayCard extends StatelessWidget {
  const AttendanceTodayCard({super.key, required this.today, required this.onScanned, this.compact = false});
  final Json today;
  final VoidCallback onScanned;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final status = today.s('status', 'absent');
    final inNow = status == 'in';
    final color = inNow ? AppColors.green : (status == 'out' ? AppColors.indigoSys : AppColors.orange);
    final title = switch (status) {
      'in' => 'You’re in',
      'out' => 'You’ve left',
      _ => 'Not clocked in',
    };
    final sub = switch (status) {
      'in' => 'Since ${Fmt.time(today.s('first_in'))}${today.i('worked_minutes') > 0 ? ' · ${hoursMinutes(today.i('worked_minutes'))}' : ''}',
      'out' => 'Left at ${Fmt.time(today.s('last_out'))} · ${hoursMinutes(today.i('worked_minutes'))} today',
      _ => 'Scan the code at the entrance when you arrive',
    };
    final c = CupertinoDynamicColor.resolve(color, context);
    return Panel(
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: Row(children: [
        Swap(
          child: Container(
            key: ValueKey(status),
            width: compact ? 38 : 46,
            height: compact ? 38 : 46,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(
              inNow ? CupertinoIcons.person_crop_circle_badge_checkmark : (status == 'out' ? CupertinoIcons.moon_fill : CupertinoIcons.clock),
              color: c,
              size: compact ? 20 : 24,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: compact ? T.headline(context) : T.title3(context)),
            const SizedBox(height: 2),
            Text(sub, style: T.footnote(context), maxLines: 2, overflow: TextOverflow.ellipsis),
            if (today.i('late_minutes') > 0)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('${today.i('late_minutes')} min late today', style: T.caption(context, color: AppColors.orange, w: FontWeight.w600)),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        CupertinoButton(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 8 : 10),
          color: CupertinoDynamicColor.resolve(AppColors.tint, context),
          borderRadius: BorderRadius.circular(22),
          onPressed: () async {
            final r = await scanAttendance(context);
            if (r != null) onScanned();
          },
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(CupertinoIcons.qrcode_viewfinder, color: CupertinoColors.white, size: 18),
            const SizedBox(width: 6),
            Text(inNow ? 'Leave' : 'Scan', style: T.subhead(context, color: CupertinoColors.white, w: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

/* ============================== my attendance ============================ */

class MyAttendanceScreen extends StatefulWidget {
  const MyAttendanceScreen({super.key});

  @override
  State<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<MyAttendanceScreen> {
  int _v = 0;

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      key: ValueKey(_v),
      load: () => Repo.myAttendance(days: 31),
      shell: (b) => DetailPage(title: 'My Attendance', child: b),
      loading: const DetailPage(title: 'My Attendance', child: SkeletonList(rows: 6, header: true)),
      builder: (context, d, reload) {
        final days = d.l('days');
        final worked = days.fold<int>(0, (a, x) => a + x.i('worked_minutes'));
        final late = days.where((x) => x.i('late_minutes') > 0).length;
        final st = d.m('settings');
        return DetailPage(
          title: 'My Attendance',
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverRefreshControl(onRefresh: () async => setState(() => _v++)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Appear(child: AttendanceTodayCard(today: d.m('today'), onScanned: () => setState(() => _v++))),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Appear(
                    delay: Motion.stagger(1),
                    child: Row(children: [
                      Expanded(child: Metric(label: 'Days in', value: '${days.length}', caption: 'Last 31 days', icon: CupertinoIcons.calendar)),
                      const SizedBox(width: 10),
                      Expanded(child: Metric(label: 'Time in', value: hoursMinutes(worked), icon: CupertinoIcons.timer, color: AppColors.green)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Metric(
                          label: 'Late',
                          value: '$late',
                          caption: st.has('start_time') ? 'Starts ${st.s('start_time')}' : null,
                          icon: CupertinoIcons.alarm,
                          color: late > 0 ? AppColors.orange : AppColors.grey,
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              if (days.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(icon: CupertinoIcons.qrcode, title: 'No scans yet', message: 'Your days will show here after you scan the entrance code.'),
                )
              else ...[
                const SliverToBoxAdapter(child: Heading('Recent days')),
                SliverToBoxAdapter(
                  child: Section(children: [
                    for (var i = 0; i < days.length; i++)
                      Appear(
                        delay: Motion.stagger(i + 2),
                        child: _DayCell(day: days[i]),
                      ),
                  ]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day});
  final Json day;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(day.s('date'));
    return Cell(
      leading: _DateBadge(date: d),
      title: d == null ? day.s('date') : DateFormat('EEEE').format(d),
      subtitle: [
        'In ${Fmt.time(day.s('first_in'))}',
        if (day.so('last_out') != null) 'out ${Fmt.time(day.s('last_out'))}' else if (day.s('status') == 'in') 'no scan out',
      ].join(' · '),
      trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(hoursMinutes(day.i('worked_minutes')), style: T.money(context, 15)),
        if (day.i('late_minutes') > 0) ...[
          const SizedBox(height: 3),
          Pill('${day.i('late_minutes')} min late', color: AppColors.orange),
        ],
      ]),
      onTap: () => push(context, _EventsScreen(title: d == null ? 'Day' : DateFormat('EEE d MMM').format(d), person: day)),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date});
  final DateTime? date;

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: CupertinoDynamicColor.resolve(AppColors.tint, context).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(date == null ? '' : DateFormat('MMM').format(date!).toUpperCase(), style: T.caption2(context, color: AppColors.tint, w: FontWeight.w700)),
          Text(date == null ? '' : '${date!.day}', style: T.headline(context, color: AppColors.tint)),
        ]),
      );
}

/// The scans behind one person's day.
class _EventsScreen extends StatelessWidget {
  const _EventsScreen({required this.title, required this.person});
  final String title;
  final Json person;

  @override
  Widget build(BuildContext context) {
    final events = person.l('events');
    return DetailPage(
      title: title,
      child: ListView(children: [
        const SizedBox(height: 16),
        if (person.so('name') != null && person.has('avatar_url')) ...[
          Center(child: Avatar(person.s('name'), size: 64, imageUrl: person.so('avatar_url'))),
          const SizedBox(height: 8),
          Text(person.s('name'), style: T.title3(context), textAlign: TextAlign.center),
          if (person.so('job_title') != null) Text(person.s('job_title'), style: T.subhead(context), textAlign: TextAlign.center),
          const SizedBox(height: 16),
        ],
        Section(children: [
          Cell(title: 'Time in', value: hoursMinutes(person.i('worked_minutes'))),
          if (person.i('late_minutes') > 0) Cell(title: 'Late', value: '${person.i('late_minutes')} min'),
        ]),
        Section(
          header: 'Scans',
          footer: events.any((e) => e.s('method') == 'manual') ? 'Entries marked “added by a manager” were added for a missed scan.' : null,
          children: [
            if (events.isEmpty) const Cell(title: 'No scans'),
            for (var i = 0; i < events.length; i++)
              Appear(
                delay: Motion.stagger(i),
                child: Cell(
                  leading: IconTile(
                    events[i].s('direction') == 'in' ? CupertinoIcons.arrow_down_right : CupertinoIcons.arrow_up_left,
                    color: events[i].s('direction') == 'in' ? AppColors.green : AppColors.indigoSys,
                  ),
                  title: '${events[i].s('direction') == 'in' ? 'Came in' : 'Left'} · ${Fmt.time(events[i].s('at'))}',
                  subtitle: [
                    switch (events[i].s('method')) { 'manual' => 'Added by a manager', 'qr_static' => 'Printed code', _ => 'Entrance screen' },
                    if (events[i].so('branch') != null) events[i].s('branch'),
                    if (events[i].so('note') != null) events[i].s('note'),
                  ].join(' · '),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

/* ================================ who's in ================================ */

class WhosInScreen extends StatefulWidget {
  const WhosInScreen({super.key});

  @override
  State<WhosInScreen> createState() => _WhosInScreenState();
}

class _WhosInScreenState extends State<WhosInScreen> {
  DateTime _date = DateTime.now();
  String _filter = 'all';
  int _v = 0;

  bool get _isToday {
    final n = DateTime.now();
    return _date.year == n.year && _date.month == n.month && _date.day == n.day;
  }

  void _shift(int days) {
    final next = _date.add(Duration(days: days));
    if (next.isAfter(DateTime.now())) return;
    HapticFeedback.selectionClick();
    setState(() => _date = next);
  }

  @override
  Widget build(BuildContext context) {
    final canFix = Session.to.can('Manage attendance');
    return Async<Json>(
      key: ValueKey('${Fmt.apiDate(_date)}$_v'),
      load: () => Repo.attendanceDay(date: Fmt.apiDate(_date)),
      shell: (b) => DetailPage(title: 'Who’s In', child: b),
      loading: DetailPage(title: 'Who’s In', child: Column(children: [_dateBar(context), const Expanded(child: SkeletonList(rows: 7))])),
      builder: (context, d, reload) {
        final c = d.m('counts');
        final all = d.l('staff');
        final rows = switch (_filter) {
          'in' => all.where((r) => r.s('status') == 'in').toList(),
          'out' => all.where((r) => r.s('status') == 'out').toList(),
          'absent' => all.where((r) => r.s('status') == 'absent').toList(),
          'late' => all.where((r) => r.i('late_minutes') > 0).toList(),
          _ => all,
        };
        return DetailPage(
          title: 'Who’s In',
          trailing: canFix
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  child: const Icon(CupertinoIcons.plus),
                  onPressed: () async {
                    final ok = await present<bool>(context, _AddScanScreen(staff: all, date: _date));
                    if (ok == true) setState(() => _v++);
                  },
                )
              : null,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverRefreshControl(onRefresh: () async => setState(() => _v++)),
              SliverToBoxAdapter(child: _dateBar(context)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(children: [
                    _CountTile(label: _isToday ? 'In now' : 'Came in', value: _isToday ? c.i('in') : c.i('in') + c.i('out'), color: AppColors.green, selected: _filter == 'in', onTap: () => setState(() => _filter = _filter == 'in' ? 'all' : 'in')),
                    const SizedBox(width: 8),
                    _CountTile(label: 'Left', value: c.i('out'), color: AppColors.indigoSys, selected: _filter == 'out', onTap: () => setState(() => _filter = _filter == 'out' ? 'all' : 'out')),
                    const SizedBox(width: 8),
                    _CountTile(label: _isToday ? 'Not in' : 'Absent', value: c.i('absent'), color: AppColors.orange, selected: _filter == 'absent', onTap: () => setState(() => _filter = _filter == 'absent' ? 'all' : 'absent')),
                    const SizedBox(width: 8),
                    _CountTile(label: 'Late', value: c.i('late'), color: AppColors.red, selected: _filter == 'late', onTap: () => setState(() => _filter = _filter == 'late' ? 'all' : 'late')),
                  ]),
                ),
              ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: CupertinoIcons.person_2,
                    title: _filter == 'all' ? 'No staff' : 'Nobody here',
                    message: _filter == 'all' ? 'Active staff will appear here.' : 'Tap the tile again to see everyone.',
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Section(children: [
                    for (var i = 0; i < rows.length; i++)
                      Appear(key: ValueKey('${_filter}_${rows[i].i('user_id')}'), delay: Motion.stagger(i), child: _PersonCell(r: rows[i], today: _isToday, date: _date)),
                  ]),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _dateBar(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Row(children: [
          CupertinoButton(padding: const EdgeInsets.all(8), onPressed: () => _shift(-1), child: const Icon(CupertinoIcons.chevron_left)),
          Expanded(
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () async {
                final p = await Dialogs.pickDate(context, initial: _date, max: DateTime.now());
                if (p != null) setState(() => _date = p);
              },
              child: Column(children: [
                Text(_isToday ? 'Today' : DateFormat('EEEE').format(_date), style: T.headline(context)),
                Text(DateFormat('d MMMM y').format(_date), style: T.footnote(context)),
              ]),
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(8),
            onPressed: _isToday ? null : () => _shift(1),
            child: const Icon(CupertinoIcons.chevron_right),
          ),
        ]),
      );
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.value, required this.color, required this.selected, required this.onTap});
  final String label;
  final int value;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CupertinoDynamicColor.resolve(color, context);
    return Expanded(
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.curve,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? c.withValues(alpha: 0.16) : CupertinoDynamicColor.resolve(AppColors.card, context),
            borderRadius: BorderRadius.circular(Gap.radius),
            border: Border.all(color: selected ? c : const Color(0x00000000), width: 1.5),
          ),
          child: Column(children: [
            CountUp(value: value.toDouble(), format: (v) => '${v.round()}', style: T.money(context, 22, color: c, w: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label, style: T.caption(context, w: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}

class _PersonCell extends StatelessWidget {
  const _PersonCell({required this.r, required this.today, required this.date});
  final Json r;
  final bool today;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final status = r.s('status');
    final (label, color) = switch (status) {
      'in' => (today ? 'In' : 'No scan out', today ? AppColors.green : AppColors.orange),
      'out' => ('Left', AppColors.indigoSys),
      _ => (today ? 'Not in' : 'Absent', AppColors.grey),
    };
    return Cell(
      leading: Stack(clipBehavior: Clip.none, children: [
        Avatar(r.s('name'), size: 40, imageUrl: r.so('avatar_url')),
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: CupertinoDynamicColor.resolve(status == 'in' && today ? AppColors.green : (status == 'absent' ? AppColors.grey : AppColors.indigoSys), context),
              shape: BoxShape.circle,
              border: Border.all(color: CupertinoDynamicColor.resolve(AppColors.card, context), width: 2),
            ),
          ),
        ),
      ]),
      title: r.s('name'),
      subtitle: status == 'absent'
          ? (r.so('job_title') ?? '')
          : [
              'In ${Fmt.time(r.s('first_in'))}',
              if (r.so('last_out') != null) 'out ${Fmt.time(r.s('last_out'))}',
              if (r.i('worked_minutes') > 0) hoursMinutes(r.i('worked_minutes')),
            ].join(' · '),
      trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Pill(label, color: color),
        if (r.i('late_minutes') > 0) ...[const SizedBox(height: 3), Text('${r.i('late_minutes')} min late', style: T.caption(context, color: AppColors.red, w: FontWeight.w600))],
      ]),
      onTap: r.l('events').isEmpty ? null : () => push(context, _EventsScreen(title: DateFormat('EEE d MMM').format(date), person: r)),
    );
  }
}

/// A manager adds a scan someone forgot (kept, with their name, as a correction).
class _AddScanScreen extends StatefulWidget {
  const _AddScanScreen({required this.staff, required this.date});
  final List<Json> staff;
  final DateTime date;

  @override
  State<_AddScanScreen> createState() => _AddScanScreenState();
}

class _AddScanScreenState extends State<_AddScanScreen> {
  Json? _who;
  String _direction = 'in';
  late DateTime _at = () {
    final n = DateTime.now();
    final d = widget.date;
    final same = d.year == n.year && d.month == n.month && d.day == n.day;
    return same ? n : DateTime(d.year, d.month, d.day, 8);
  }();
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _save() async {
    if (_who == null) return Toast.error(context, 'Choose who.');
    if (_note.text.trim().isEmpty) return Toast.error(context, 'Say why, e.g. “phone was flat”.');
    setState(() => _busy = true);
    final ok = await guard(context, () => Repo.attendanceAdd({
          'user_id': _who!.i('user_id'),
          'direction': _direction,
          'at': Fmt.apiDateTime(_at),
          'note': _note.text.trim(),
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok != null) {
      Toast.show(context, 'Added');
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Add a Missed Scan',
      actionLabel: 'Add',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [
          PickerRow(
            label: 'Who',
            value: _who?.s('name') ?? 'Choose',
            onTap: () async {
              final p = await Dialogs.choose<Json>(context, title: 'Who', items: widget.staff, label: (j) => j.s('name'));
              if (p != null) setState(() => _who = p);
            },
          ),
        ]),
        Segments<String>(value: _direction, items: const {'in': 'Came in', 'out': 'Left'}, onChanged: (v) => setState(() => _direction = v)),
        Section(children: [
          PickerRow(
            label: 'Time',
            value: DateFormat('EEE d MMM, h:mm a').format(_at),
            onTap: () => showCupertinoModalPopup<void>(
              context: context,
              builder: (_) => Container(
                height: 280,
                color: CupertinoDynamicColor.resolve(AppColors.card, context),
                child: SafeArea(
                  top: false,
                  child: CupertinoDatePicker(
                    initialDateTime: _at,
                    maximumDate: DateTime.now(),
                    onDateTimeChanged: (v) => setState(() => _at = v),
                  ),
                ),
              ),
            ),
          ),
        ]),
        Section(footer: 'Scans can’t be changed or deleted. This is kept as a correction with your name.', children: [
          FieldRow(label: 'Why', controller: _note, capitalization: TextCapitalization.sentences),
        ]),
      ]),
    );
  }
}
