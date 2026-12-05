import 'package:flutter/cupertino.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/lookups.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

/// Book a fitting for an order (optionally one garment). Reminders go out
/// before it at the house's chosen times.
class BookFittingScreen extends StatefulWidget {
  const BookFittingScreen({super.key, required this.order, this.line, this.reschedule});
  final Json order;
  final Json? line;

  /// When moving an existing fitting: the old one is marked rescheduled.
  final Json? reschedule;

  @override
  State<BookFittingScreen> createState() => _BookFittingScreenState();
}

class _BookFittingScreenState extends State<BookFittingScreen> {
  late DateTime _at = _defaultTime();
  int _minutes = 30;
  late Json? _line = widget.line;
  Json? _staff;
  List<Json> _team = [];
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  bool _busy = false;

  DateTime _defaultTime() {
    final t = DateTime.now().add(const Duration(days: 1));
    return DateTime(t.year, t.month, t.day, 11);
  }

  @override
  void initState() {
    super.initState();
    Repo.staff().then((s) {
      if (mounted) setState(() => _team = s);
    }).catchError((_) {});
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.bookFitting({
          'order': widget.order.s('id'),
          if (_line != null) 'line': _line!.i('id'),
          if (_staff != null) 'staff_id': _staff!.i('id'),
          'scheduled_at': Fmt.apiDateTime(_at),
          'duration_minutes': _minutes,
          if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
          if (widget.reschedule != null) 'reschedule': widget.reschedule!.s('id'),
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      Toast.show(context, 'Fitting booked for ${Fmt.dayTime(r.s('scheduled_at'))}');
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.order.l('lines').where((l) => l.s('kind') == 'bespoke').toList();
    return SheetPage(
      title: widget.reschedule != null ? 'Move Fitting' : 'Book Fitting',
      actionLabel: 'Book',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text('${widget.order.m('customer').s('name')} · ${widget.order.s('number')}', style: T.subhead(context)),
        ),
        SizedBox(
          height: 200,
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.dateAndTime,
            initialDateTime: _at,
            minimumDate: DateTime.now().subtract(const Duration(minutes: 5)),
            minuteInterval: 15,
            onDateTimeChanged: (d) => _at = d,
          ),
        ),
        Section(children: [
          PickerRow(
            label: 'Length',
            value: '$_minutes min',
            onTap: () async {
              final m = await Dialogs.actions<int>(context, actions: [for (final m in const [15, 30, 45, 60, 90]) SheetAction(m, '$m minutes')]);
              if (m != null) setState(() => _minutes = m);
            },
          ),
          if (lines.isNotEmpty)
            PickerRow(
              label: 'Garment',
              value: _line?.s('description') ?? 'Whole order',
              onTap: () async {
                final l = await Dialogs.choose<Json>(context, title: 'Garment', items: [{'id': 0, 'description': 'Whole order'}, ...lines], label: (x) => x.s('description'));
                if (l != null) setState(() => _line = l.i('id') == 0 ? null : l);
              },
            ),
          if (_team.isNotEmpty)
            PickerRow(
              label: 'With',
              value: _staff?.s('name') ?? 'Anyone',
              onTap: () async {
                final s = await Dialogs.choose<Json>(context, title: 'Staff', items: _team, label: (x) => x.s('name'), subtitle: (x) => x.s('job_title'));
                if (s != null) setState(() => _staff = s);
              },
            ),
          FieldRow(label: 'Notes', controller: _notes, maxLines: 2, placeholder: 'Optional'),
        ]),
      ]),
    );
  }
}

/// Record what happened at a fitting: attended or no-show; approved, or alterations needed.
class RecordFittingScreen extends StatefulWidget {
  const RecordFittingScreen({super.key, required this.fitting});
  final Json fitting;

  @override
  State<RecordFittingScreen> createState() => _RecordFittingScreenState();
}

class _RecordFittingScreenState extends State<RecordFittingScreen> {
  String _status = 'attended';
  String _outcome = 'approved';
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  final _alterations = <TextEditingController>[TextEditingController()];
  bool _busy = false;

  Future<void> _save() async {
    final alts = _alterations.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    if (_status == 'attended' && _outcome == 'alterations' && alts.isEmpty) {
      Toast.error(context, 'List at least one alteration.');
      return;
    }
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.recordFitting(widget.fitting.s('id'), {
          'status': _status,
          if (_status == 'attended') 'outcome': _outcome,
          if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
          if (_status == 'attended' && _outcome == 'alterations') 'alterations': [for (final a in alts) {'name': a}],
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      Toast.show(context, _status == 'no_show' ? 'Marked as no-show' : (_outcome == 'approved' ? 'Fitting approved' : 'Alterations sent to the workroom'));
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fitting;
    return SheetPage(
      title: 'Fitting',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.s('customer', 'Customer'), style: T.title2(context)),
            Text('${Fmt.dayTime(f.s('scheduled_at'))} · ${f.s('order')}', style: T.subhead(context)),
          ]),
        ),
        Segments<String>(value: _status, items: const {'attended': 'Attended', 'no_show': 'No-show'}, onChanged: (v) => setState(() => _status = v)),
        if (_status == 'attended') ...[
          Segments<String>(value: _outcome, items: const {'approved': 'Fits well', 'alterations': 'Needs changes'}, onChanged: (v) => setState(() => _outcome = v)),
          if (_outcome == 'alterations')
            Section(header: 'Alterations', footer: 'Each one becomes a workroom task that must be done before the garment is ready.', children: [
              for (var i = 0; i < _alterations.length; i++)
                FieldRow(label: '${i + 1}.', controller: _alterations[i], placeholder: 'e.g. Take in waist ½"', autofocus: i == _alterations.length - 1 && i > 0),
              Cell(
                icon: CupertinoIcons.add,
                iconColor: AppColors.green,
                title: 'Add another',
                titleColor: AppColors.tint,
                onTap: () => setState(() => _alterations.add(TextEditingController())),
              ),
            ]),
        ],
        Section(children: [FieldRow(label: 'Notes', controller: _notes, maxLines: 3, placeholder: 'Optional')]),
      ]),
    );
  }
}

/// Add an alteration or rework task to an order.
class AlterationScreen extends StatefulWidget {
  const AlterationScreen({super.key, required this.order, this.line});
  final Json order;
  final Json? line;

  @override
  State<AlterationScreen> createState() => _AlterationScreenState();
}

class _AlterationScreenState extends State<AlterationScreen> {
  final _name = TextEditingController();
  final _reason = TextEditingController();
  final _cost = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _reason, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  late String _party = Lookups.responsibleParties.keys.first;
  late String _treatment = Lookups.costTreatments.keys.first;
  late Json? _line = widget.line;
  bool _busy = false;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _reason.text.trim().isEmpty) {
      Toast.error(context, 'Say what to change and why.');
      return;
    }
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.alteration({
          'order': widget.order.s('id'),
          if (_line != null) 'line': _line!.i('id'),
          'name': _name.text.trim(),
          'reason': _reason.text.trim(),
          'responsible_party': _party,
          'cost_treatment': _treatment,
          if (Fmt.numOrNull(_cost.text) != null) 'cost': Fmt.numOrNull(_cost.text),
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      Toast.show(context, 'Alteration added');
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.order.l('lines');
    return SheetPage(
      title: 'Alteration',
      actionLabel: 'Add',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [
          FieldRow(label: 'Change', controller: _name, placeholder: 'Shorten sleeves', autofocus: true),
          FieldRow(label: 'Reason', controller: _reason, placeholder: 'Customer request'),
          if (lines.length > 1)
            PickerRow(
              label: 'Garment',
              value: _line?.s('description') ?? 'Choose',
              onTap: () async {
                final l = await Dialogs.choose<Json>(context, title: 'Garment', items: lines, label: (x) => x.s('description'));
                if (l != null) setState(() => _line = l);
              },
            ),
        ]),
        Section(header: 'Who pays', children: [
          PickerRow(
            label: 'Responsible',
            value: Lookups.responsibleParties[_party],
            onTap: () async {
              final v = await Dialogs.actions<String>(context, actions: [for (final e in Lookups.responsibleParties.entries) SheetAction(e.key, e.value)]);
              if (v != null) setState(() => _party = v);
            },
          ),
          PickerRow(
            label: 'Cost',
            value: Lookups.costTreatments[_treatment],
            onTap: () async {
              final v = await Dialogs.actions<String>(context, actions: [for (final e in Lookups.costTreatments.entries) SheetAction(e.key, e.value)]);
              if (v != null) setState(() => _treatment = v);
            },
          ),
          FieldRow(label: 'Amount', controller: _cost, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: 'Optional'),
        ]),
      ]),
    );
  }
}
