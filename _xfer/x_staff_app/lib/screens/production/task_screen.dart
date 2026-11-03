import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../services/photos.dart';
import '../../widgets/async.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';
import '../orders/order_screen.dart';

/// One workroom task: what to do, for which garment, its history, and the
/// start / hold / done buttons (photo evidence optional). Quality-check stages
/// open the checklist instead of "Done".
class TaskScreen extends StatefulWidget {
  const TaskScreen({super.key, required this.id});
  final String id;

  @override
  State<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends State<TaskScreen> {
  final _async = GlobalKey<AsyncState<Json>>();
  bool _busy = false;

  Future<void> _event(Json t, String type, {String? note, String? photo}) async {
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.taskEvent(t.s('id'), type, note: note, photo: photo));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      HapticFeedback.mediumImpact();
      Toast.show(context, switch (type) { 'start' => 'Started', 'hold' => 'On hold', 'complete' => 'Done', _ => 'Note added' });
      _async.currentState?.reload();
    }
  }

  Future<void> _complete(Json t) async {
    final choice = await Dialogs.actions<String>(context, title: 'Mark “${t.s('name')}” done?', actions: const [
      SheetAction('plain', 'Done', isDefault: true),
      SheetAction('photo', 'Done, with a Photo'),
      SheetAction('note', 'Done, with a Note'),
    ]);
    if (choice == null || !mounted) return;
    String? photo;
    String? note;
    if (choice == 'photo') {
      photo = await Photos.pick(context);
      if (photo == null) return;
    } else if (choice == 'note') {
      note = await Dialogs.prompt(context, title: 'Note', placeholder: 'What was done', confirm: 'Done');
      if (note == null) return;
    }
    if (mounted) _event(t, 'complete', note: note, photo: photo);
  }

  Future<void> _note(Json t) async {
    final withPhoto = await Dialogs.actions<bool>(context, actions: const [
      SheetAction(false, 'Write a Note'),
      SheetAction(true, 'Add a Photo'),
    ]);
    if (withPhoto == null || !mounted) return;
    String? photo;
    if (withPhoto) {
      photo = await Photos.pick(context);
      if (photo == null || !mounted) return;
    }
    if (!mounted) return;
    final note = await Dialogs.prompt(context, title: withPhoto ? 'Caption' : 'Note', placeholder: 'e.g. Lining attached', confirm: 'Add');
    if (note == null) return;
    _event(t, 'note', note: note, photo: photo);
  }

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      key: _async,
      load: () => Repo.task(widget.id),
      shell: (b) => DetailPage(title: 'Task', child: b),
      builder: (context, t, reload) {
        final status = t.s('status');
        final order = t.m('order');
        final garment = t.m('garment');
        final canWork = t.b('can_work');
        final (due, dueColor) = Status.due(t.so('due_date'), done: status == 'done');
        return DetailPage(
          title: t.s('number'),
          trailing: canWork || Session.to.can('Record quality check')
              ? CupertinoButton(padding: EdgeInsets.zero, onPressed: () => _note(t), child: const Icon(CupertinoIcons.text_bubble))
              : null,
          bottom: canWork ? _actions(t, status) : null,
          child: CustomScrollView(slivers: [
            CupertinoSliverRefreshControl(onRefresh: reload),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Status.pill(status, label: t.so('status_label')),
                    const SizedBox(width: 6),
                    if (t.s('priority') == 'rush') const Pill('Rush', color: AppColors.red),
                    if (t.s('kind') == 'alteration' || t.s('kind') == 'rework') ...[const SizedBox(width: 6), Pill(Fmt.words(t.s('kind')), color: AppColors.orange)],
                  ]),
                  const SizedBox(height: 10),
                  Text(t.s('name'), style: T.title1(context)),
                  if (garment.so('description') != null) ...[
                    const SizedBox(height: 4),
                    Text('${garment.s('description')}${garment.so('wearer') != null ? ' · for ${garment.s('wearer')}' : ''}', style: T.body(context, color: AppColors.secondary)),
                  ],
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: Fact('Due', due, color: t.b('overdue') ? AppColors.red : dueColor)),
                    Expanded(child: Fact('Assigned to', t.m('assigned_to').s('name', 'Anyone'))),
                  ]),
                ]),
              ),
            ),
            if (status == 'blocked' && t.has('waiting_on'))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Panel(
                    color: AppColors.grey.withValues(alpha: 0.12),
                    child: Row(children: [
                      const Icon(CupertinoIcons.hourglass, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Waiting on ${_waiting(t['waiting_on'])}', style: T.subhead(context, color: AppColors.label))),
                    ]),
                  ),
                ),
              ),
            if (t.so('reason') != null)
              SliverToBoxAdapter(child: Section(header: 'Why', children: [Cell(title: t.s('reason'), maxLines: 6)])),
            if (t.so('instructions') != null)
              SliverToBoxAdapter(child: Section(header: 'Instructions', children: [Cell(title: t.s('instructions'), maxLines: 30)])),
            SliverToBoxAdapter(
              child: Section(header: 'Order', children: [
                Cell(
                  icon: CupertinoIcons.bag,
                  title: '${order.s('number')}${order.so('title') != null ? ' · ${order.s('title')}' : ''}',
                  subtitle: order.so('promised_date') == null ? null : 'Promised ${Fmt.day(order.s('promised_date'))}',
                  onTap: Session.to.can('View order') ? () => push(context, OrderScreen(id: order.s('id'), number: order.s('number'))) : null,
                ),
              ]),
            ),
            if (t.l('checklist').isNotEmpty)
              SliverToBoxAdapter(
                child: Section(header: 'Checklist', children: [
                  for (final c in t.l('checklist')) Cell(icon: CupertinoIcons.checkmark_shield, iconColor: AppColors.teal, title: c.s('label'), value: c.b('required') ? 'Required' : null),
                ]),
              ),
            if (t.l('events').isNotEmpty)
              SliverToBoxAdapter(
                child: Section(header: 'History', children: [
                  for (final e in t.l('events'))
                    Cell(
                      leading: e.so('evidence_url') != null ? Picture(e.s('evidence_url'), width: 40, height: 40, radius: 8) : null,
                      icon: e.so('evidence_url') == null ? _eventIcon(e.s('type')) : null,
                      iconColor: Status.color(e.s('to')),
                      title: e.so('note') ?? Fmt.words(e.so('to') ?? e.s('type')),
                      subtitle: '${e.s('by', 'System')} · ${Fmt.dayTime(e.s('at'))}',
                      maxLines: 3,
                      onTap: e.so('evidence_url') == null ? null : () => push(context, _PhotoView(url: e.s('evidence_url'))),
                    ),
                ]),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
        );
      },
    );
  }

  String _waiting(dynamic w) {
    if (w is List) return w.map((x) => x is Map ? (x['name'] ?? x.toString()) : x.toString()).join(', ');
    if (w is Map) return (w['name'] ?? w.values.join(', ')).toString();
    return w.toString();
  }

  IconData _eventIcon(String type) => switch (type) {
        'start' || 'started' => CupertinoIcons.play_fill,
        'hold' => CupertinoIcons.pause_fill,
        'complete' || 'completed' => CupertinoIcons.checkmark_alt,
        'note' => CupertinoIcons.text_bubble,
        'assign' || 'assigned' => CupertinoIcons.person,
        _ => CupertinoIcons.circle,
      };

  Widget? _actions(Json t, String status) {
    final qc = t.s('type') == 'qc';
    switch (status) {
      case 'pending':
      case 'on_hold':
        return PrimaryButton(status == 'on_hold' ? 'Resume' : 'Start', icon: CupertinoIcons.play_fill, busy: _busy, onPressed: () => _event(t, 'start'));
      case 'in_progress':
        return Row(children: [
          Expanded(
            child: TintedButton('Hold', icon: CupertinoIcons.pause_fill, color: AppColors.orange, expand: true, onPressed: _busy
                ? null
                : () async {
                    final reason = await Dialogs.prompt(context, title: 'Put on hold', message: 'What is it waiting for?', placeholder: 'Waiting for lining', confirm: 'Hold');
                    if (reason != null) _event(t, 'hold', note: reason);
                  }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: qc
                ? PrimaryButton('Check', icon: CupertinoIcons.checkmark_shield, busy: _busy, color: AppColors.green, onPressed: () async {
                    final r = await present(context, QualityCheckScreen(task: t));
                    if (r != null) _async.currentState?.reload();
                  })
                : PrimaryButton('Done', icon: CupertinoIcons.checkmark_alt, busy: _busy, color: AppColors.green, onPressed: () => _complete(t)),
          ),
        ]);
      default:
        return null;
    }
  }
}

class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) => DetailPage(
        title: 'Photo',
        child: InteractiveViewer(child: Center(child: Image.network(url))),
      );
}

/// Run the stage's checklist. A failed required item creates rework for whoever
/// last worked on the garment.
class QualityCheckScreen extends StatefulWidget {
  const QualityCheckScreen({super.key, required this.task});
  final Json task;

  @override
  State<QualityCheckScreen> createState() => _QualityCheckScreenState();
}

class _QualityCheckScreenState extends State<QualityCheckScreen> {
  late final List<Json> _items = widget.task.l('checklist').isEmpty ? [{'label': 'Garment is acceptable', 'required': true}] : widget.task.l('checklist');
  late final List<bool?> _passed = List.filled(_items.length, null);
  late final List<TextEditingController> _notes = List.generate(_items.length, (_) => TextEditingController());
  final _issues = TextEditingController();

  @override
  void dispose() {
    _issues.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _save() async {
    if (_passed.any((p) => p == null)) {
      Toast.error(context, 'Mark every item as pass or fail.');
      return;
    }
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.qualityCheck({
          'task': widget.task.s('id'),
          'answers': [for (var i = 0; i < _items.length; i++) {'passed': _passed[i], if (_notes[i].text.trim().isNotEmpty) 'note': _notes[i].text.trim()}],
          if (_issues.text.trim().isNotEmpty) 'issues': _issues.text.trim(),
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      final pass = r.s('result') == 'passed' || r.s('result') == 'pass';
      Toast.show(context, pass ? 'Passed' : 'Failed · rework created',
          icon: pass ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.arrow_uturn_left_circle_fill, color: pass ? AppColors.green : AppColors.orange);
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Quality Check',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text('${widget.task.m('garment').s('description', widget.task.s('name'))} · ${widget.task.m('order').s('number')}', style: T.subhead(context)),
        ),
        for (var i = 0; i < _items.length; i++)
          Section(header: _items[i].b('required') ? 'Required' : null, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_items[i].s('label'), style: T.body(context)),
                const SizedBox(height: 10),
                CupertinoSlidingSegmentedControl<bool>(
                  groupValue: _passed[i],
                  thumbColor: _passed[i] == null
                      ? const CupertinoDynamicColor.withBrightness(color: Color(0xFFFFFFFF), darkColor: Color(0xFF636366))
                      : (_passed[i]! ? CupertinoColors.systemGreen : CupertinoColors.systemRed),
                  children: {
                    true: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 20), child: Text('Pass', style: TextStyle(color: _passed[i] == true ? CupertinoColors.white : null))),
                    false: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 20), child: Text('Fail', style: TextStyle(color: _passed[i] == false ? CupertinoColors.white : null))),
                  },
                  onValueChanged: (v) => setState(() => _passed[i] = v),
                ),
              ]),
            ),
            if (_passed[i] == false) FieldRow(label: 'What’s wrong', controller: _notes[i], placeholder: 'e.g. Hem uneven'),
          ]),
        Section(header: 'Other issues', children: [FieldRow(label: 'Issues', controller: _issues, maxLines: 3, placeholder: 'Optional')]),
        const SizedBox(height: 40),
      ]),
    );
  }
}
