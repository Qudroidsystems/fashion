import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/lookups.dart';
import '../../data/repository.dart';
import '../../services/photos.dart';
import '../../widgets/async.dart';
import '../../widgets/bar_chart.dart';
import '../../widgets/status.dart';
import '../../widgets/ui.dart';
import '../catalogue/pickers.dart';
import '../customers/customers_screen.dart';

/// Weddings, events and bulk projects.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final _list = GlobalKey<PagedListPageState>();

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      key: _list,
      title: 'Projects',
      grouped: false,
      searchPlaceholder: 'Name or number',
      fetch: (page, q) => Repo.projects(q: q, page: page),
      trailing: Session.to.can('Manage project')
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              child: const Icon(CupertinoIcons.add),
              onPressed: () async {
                final r = await present(context, const _NewProject());
                if (r is Json && context.mounted) {
                  _list.currentState?.refresh();
                  push(context, ProjectScreen(id: r.s('id'), name: r.s('name')));
                }
              },
            )
          : null,
      empty: const EmptyState(icon: CupertinoIcons.sparkles, title: 'No projects', message: 'Weddings, events and uniform jobs with many people appear here.'),
      itemBuilder: (context, p, refresh) {
        final days = Fmt.daysUntil(p.so('event_date'));
        return Panel(
          onTap: () async {
            await push(context, ProjectScreen(id: p.s('id'), name: p.s('name')));
            refresh();
          },
          child: Row(children: [
            Container(
              width: 54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: CupertinoDynamicColor.resolve(AppColors.hibiscus, context).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(children: [
                Text(days == null ? '—' : '${days.abs()}', style: T.title3(context, color: AppColors.hibiscus)),
                Text(days == null ? 'no date' : (days >= 0 ? 'days to go' : 'days ago'), style: T.caption2(context, color: AppColors.hibiscus), textAlign: TextAlign.center),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.s('name'), style: T.headline(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text([Lookups.projectTypes[p.s('type')] ?? Fmt.words(p.s('type')), p.m('client').s('name')].where((x) => x.isNotEmpty).join(' · '), style: T.subhead(context)),
                const SizedBox(height: 4),
                Row(children: [
                  Status.pill(p.s('status')),
                  const SizedBox(width: 6),
                  Text(p.so('event_date') == null ? '' : Fmt.day(p.s('event_date')), style: T.footnote(context)),
                ]),
              ]),
            ),
            const CupertinoListTileChevron(),
          ]),
        );
      },
    );
  }
}

class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.id, this.name});
  final String id;
  final String? name;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  final _async = GlobalKey<AsyncState<Json>>();
  String _tab = 'people';

  Future<void> _reload() async => _async.currentState?.reload();

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    return Async<Json>(
      key: _async,
      load: () => Repo.project(widget.id),
      shell: (b) => DetailPage(title: widget.name ?? 'Project', child: b),
      builder: (context, p, reload) {
        final g = p.m('garments');
        final total = g.i('total', g.i('count'));
        final ready = g.i('ready') + g.i('delivered');
        return DetailPage(
          title: p.s('number'),
          trailing: s.can('Manage project')
              ? CupertinoButton(padding: EdgeInsets.zero, child: const Icon(CupertinoIcons.plus_circle), onPressed: () => _addMenu(p))
              : null,
          child: CustomScrollView(slivers: [
            CupertinoSliverRefreshControl(onRefresh: reload),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Status.pill(p.s('status')), const SizedBox(width: 6), Pill(Lookups.projectTypes[p.s('type')] ?? Fmt.words(p.s('type')), color: AppColors.hibiscus)]),
                  const SizedBox(height: 8),
                  Text(p.s('name'), style: T.title1(context)),
                  Text([p.m('client').s('name'), if (p.so('venue') != null) p.s('venue')].where((x) => x.isNotEmpty).join(' · '), style: T.subhead(context)),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Panel(
                  child: Row(children: [
                    Ring(progress: total == 0 ? 0 : ready / total, color: AppColors.hibiscus, size: 64, child: Text(total == 0 ? '0%' : '${(ready / total * 100).round()}%', style: T.footnote(context, color: AppColors.label, w: FontWeight.w700))),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$ready of ${Fmt.plural(total, 'garment')} ready', style: T.headline(context)),
                        const SizedBox(height: 4),
                        Text([
                          if (p.so('event_date') != null) 'Event ${Fmt.day(p.s('event_date'))}',
                          if (p.so('delivery_date') != null) 'Hand-over ${Fmt.day(p.s('delivery_date'))}',
                        ].join('\n'), style: T.subhead(context)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
            if (p.has('money')) SliverToBoxAdapter(child: _money(p.m('money'))),
            SliverToBoxAdapter(
              child: Segments<String>(
                value: _tab,
                items: const {'people': 'People', 'milestones': 'Milestones'},
                onChanged: (v) => setState(() => _tab = v),
              ),
            ),
            SliverToBoxAdapter(child: _tab == 'people' ? _people(p) : _milestones(p)),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
        );
      },
    );
  }

  Widget _money(Json m) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(children: [
        Expanded(child: Metric(label: 'Contract', value: Fmt.money(m['contract_amount'] ?? m['contract'] ?? m['garment_value'], compact: true))),
        const SizedBox(width: 10),
        Expanded(child: Metric(label: 'Collected', value: Fmt.money(m['collected'], compact: true), color: AppColors.green)),
        const SizedBox(width: 10),
        Expanded(child: Metric(label: 'Owed', value: Fmt.money(m['outstanding'] ?? m['owed'], compact: true), color: AppColors.orange)),
      ]),
    );
  }

  Widget _people(Json p) {
    final people = p.l('participants');
    if (people.isEmpty) {
      return EmptyState(
        icon: CupertinoIcons.person_3,
        title: 'No people yet',
        message: 'Add the bride, groom, bridesmaids or staff who need garments.',
        actionLabel: Session.to.can('Manage project') ? 'Add People' : null,
        onAction: () => _addPeople(p),
      );
    }
    final groups = <String, List<Json>>{};
    for (final x in people) {
      groups.putIfAbsent(x.s('group', 'Everyone'), () => []).add(x);
    }
    return Column(children: [
      for (final e in groups.entries)
        Section(header: '${e.key} · ${e.value.length}', children: [
          for (final x in e.value)
            Cell(
              leading: Avatar(x.s('name'), size: 36),
              title: x.s('name'),
              subtitle: [
                if (x.so('role') != null) x.s('role'),
                if (x.s('pays') == 'self') 'Pays for self',
                ...x.l('garments').map((g) => '${g.s('description')} (${Fmt.words(g.s('status'))})'),
              ].join(' · '),
              trailing: x.l('garments').isEmpty
                  ? (Session.to.can('Manage project') ? Text('Add garment', style: T.footnote(context, color: AppColors.tint)) : null)
                  : Icon(
                      x.l('garments').every((g) => g.b('measured')) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.resize,
                      size: 18,
                      color: CupertinoDynamicColor.resolve(x.l('garments').every((g) => g.b('measured')) ? AppColors.green : AppColors.tertiary, context),
                    ),
              onTap: Session.to.can('Manage project') ? () => _addGarment(p, [x]) : null,
            ),
        ]),
    ]);
  }

  Widget _milestones(Json p) {
    final ms = p.l('milestones');
    if (ms.isEmpty) return const EmptyState(icon: CupertinoIcons.flag, title: 'No milestones');
    return Section(footer: 'The client sees a milestone only after it is published.', children: [
      for (final m in ms)
        Cell(
          icon: m.s('status') == 'done' || m.s('status') == 'completed' ? CupertinoIcons.checkmark_alt : CupertinoIcons.flag,
          iconColor: Status.color(m.s('status')),
          title: m.s('name'),
          subtitle: [if (m.so('due_date') != null) Fmt.day(m.s('due_date')), Fmt.words(m.s('status')), if (m.b('published')) 'Published'].join(' · '),
          trailing: !m.b('published') && Session.to.can('Publish project update')
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  child: const Text('Publish'),
                  onPressed: () async {
                    final ok = await Dialogs.confirm(context, title: 'Publish “${m.s('name')}”?', message: 'The client can see it on their progress page and gets an e-mail.', confirm: 'Publish');
                    if (!ok || !mounted) return;
                    final r = await guard(context, () => Repo.publishMilestone(p.s('id'), m.i('id')));
                    if (r != null && mounted) {
                      Toast.show(context, 'Published');
                      _reload();
                    }
                  },
                )
              : null,
        ),
    ]);
  }

  Future<void> _addMenu(Json p) async {
    final c = await Dialogs.actions<String>(context, actions: const [
      SheetAction('people', 'Add People'),
      SheetAction('garment', 'Add Garment for a Group'),
      SheetAction('milestone', 'Add Milestone'),
      SheetAction('update', 'Post an Update'),
    ]);
    if (!mounted || c == null) return;
    switch (c) {
      case 'people': {
        return _addPeople(p);
      }
      case 'garment': {
        final people = p.l('participants');
        if (people.isEmpty) return _addPeople(p);
        final groups = {for (final x in people) x.s('group', 'Everyone')}.toList();
        final g = await Dialogs.choose<String>(context, title: 'Who gets it', items: ['Everyone', ...groups.where((x) => x != 'Everyone')], label: (x) => x);
        if (g == null) return;
        return _addGarment(p, g == 'Everyone' ? people : people.where((x) => x.s('group', 'Everyone') == g).toList());
      }
      case 'milestone': {
        final name = await Dialogs.prompt(context, title: 'Milestone', placeholder: 'Fabric bought', confirm: 'Next');
        if (name == null || !mounted) return;
        final due = await Dialogs.pickDate(context);
        if (!mounted) return;
        final r = await guard(context, () => Repo.addMilestone(p.s('id'), {'name': name, if (due != null) 'due_date': Fmt.apiDate(due), 'customer_visible': true}));
        if (r != null && mounted) _reload();
      }
      case 'update': {
        final r = await present(context, _PostUpdate(project: p));
        if (r != null) _reload();
      }
    }
  }

  Future<void> _addPeople(Json p) async {
    final r = await present(context, _AddPeople(project: p));
    if (r != null) _reload();
  }

  Future<void> _addGarment(Json p, List<Json> people) async {
    final kind = await Dialogs.actions<String>(context, title: 'Garment for ${people.length == 1 ? people.first.s('name') : Fmt.plural(people.length, 'person', 'people')}', actions: const [
      SheetAction('style', 'Made-to-measure style'),
      SheetAction('sku', 'Ready-made item'),
      SheetAction('service', 'Other'),
    ]);
    if (kind == null || !mounted) return;
    final body = <String, dynamic>{'participants': people.map((x) => x.i('id')).toList()};
    if (kind == 'style') {
      final st = await StylePicker.pick(context);
      if (st == null) return;
      body['style'] = st.s('id');
    } else if (kind == 'sku') {
      final pr = await ProductPicker.pick(context);
      if (pr == null) return;
      body['sku'] = pr.$2.s('sku');
    } else {
      final d = await Dialogs.prompt(context, title: 'Description', placeholder: 'Gele tying', confirm: 'Next');
      if (d == null || !mounted) return;
      final price = await Dialogs.prompt(context, title: 'Price each', keyboard: const TextInputType.numberWithOptions(decimal: true), confirm: 'Add', required: false);
      body['description'] = d;
      if (Fmt.numOrNull(price) != null) body['unit_price'] = Fmt.numOrNull(price);
    }
    if (!mounted) return;
    final r = await guard(context, () => Repo.addGarments(p.s('id'), body));
    if (r != null && mounted) {
      Toast.show(context, '${Fmt.plural(r.length, 'garment')} added');
      _reload();
    }
  }
}

class _NewProject extends StatefulWidget {
  const _NewProject();

  @override
  State<_NewProject> createState() => _NewProjectState();
}

class _NewProjectState extends State<_NewProject> {
  final _name = TextEditingController();
  final _venue = TextEditingController();
  final _contract = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _venue, _contract]) {
      c.dispose();
    }
    super.dispose();
  }

  String _type = 'wedding';
  Json? _client;
  DateTime? _event;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'New Project',
      actionLabel: 'Create',
      busy: _busy,
      onAction: () async {
        if (_name.text.trim().isEmpty || _client == null) {
          Toast.error(context, 'Give it a name and choose the client.');
          return;
        }
        setState(() => _busy = true);
        final r = await guard(context, () => Repo.createProject({
              'name': _name.text.trim(),
              'type': _type,
              'customer': _client!.s('id'),
              if (_event != null) 'event_date': Fmt.apiDate(_event!),
              if (_venue.text.trim().isNotEmpty) 'venue': _venue.text.trim(),
              if (Fmt.numOrNull(_contract.text) != null) 'contract_amount': Fmt.numOrNull(_contract.text),
            }));
        if (!context.mounted) return;
        setState(() => _busy = false);
        if (r != null) Navigator.pop(context, r);
      },
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [
          FieldRow(label: 'Name', controller: _name, placeholder: 'Ade & Tola’s wedding', autofocus: true, capitalization: TextCapitalization.words),
          PickerRow(
            label: 'Type',
            value: Lookups.projectTypes[_type],
            onTap: () async {
              final t = await Dialogs.actions<String>(context, actions: [for (final e in Lookups.projectTypes.entries) SheetAction(e.key, e.value)]);
              if (t != null) setState(() => _type = t);
            },
          ),
          PickerRow(
            label: 'Client',
            value: _client?.s('name'),
            onTap: () async {
              final c = await CustomerPicker.pick(context);
              if (c != null) setState(() => _client = c);
            },
          ),
          PickerRow(
            label: 'Event date',
            value: _event == null ? null : Fmt.day(_event),
            onTap: () async {
              final d = await Dialogs.pickDate(context, initial: _event ?? DateTime.now().add(const Duration(days: 60)), min: DateTime.now().subtract(const Duration(days: 1)));
              if (d != null) setState(() => _event = d);
            },
          ),
          FieldRow(label: 'Venue', controller: _venue, placeholder: 'Optional'),
          FieldRow(label: 'Contract amount', controller: _contract, keyboard: const TextInputType.numberWithOptions(decimal: true), inputFormatters: decimalInput, placeholder: Fmt.symbol),
        ]),
      ]),
    );
  }
}

class _AddPeople extends StatefulWidget {
  const _AddPeople({required this.project});
  final Json project;

  @override
  State<_AddPeople> createState() => _AddPeopleState();
}

class _AddPeopleState extends State<_AddPeople> {
  final _list = TextEditingController();
  final _group = TextEditingController();

  @override
  void dispose() {
    for (final c in [_list, _group]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _self = false;
  bool _busy = false;

  List<Json> _parse() => _list.text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .map((l) {
        final parts = l.split(',').map((p) => p.trim()).toList();
        return <String, dynamic>{
          'name': parts[0],
          if (parts.length > 1 && parts[1].isNotEmpty) 'phone': parts[1],
          if (parts.length > 2 && parts[2].isNotEmpty) 'role': parts[2],
          if (_group.text.trim().isNotEmpty) 'group_name': _group.text.trim(),
          'pays': _self ? 'self' : 'client',
        };
      })
      .toList();

  @override
  Widget build(BuildContext context) {
    final people = _parse();
    return SheetPage(
      title: 'Add People',
      actionLabel: people.isEmpty ? null : 'Add ${people.length}',
      busy: _busy,
      onAction: () async {
        setState(() => _busy = true);
        final r = await guard(context, () => Repo.addParticipants(widget.project.s('id'), people));
        if (!context.mounted) return;
        setState(() => _busy = false);
        if (r != null) {
          Toast.show(context, '${Fmt.plural(r.length, 'person', 'people')} added');
          Navigator.pop(context, r);
        }
      },
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(
          footer: 'One person per line: name, phone, role — e.g.\nAmaka Obi, 08031234567, Bridesmaid',
          children: [FieldRow(label: 'People', controller: _list, maxLines: 8, placeholder: 'Name, phone, role', onChanged: (_) => setState(() {}), capitalization: TextCapitalization.words)],
        ),
        Section(children: [
          FieldRow(label: 'Group', controller: _group, placeholder: 'e.g. Bridesmaids', capitalization: TextCapitalization.words),
          SwitchRow(title: 'They pay for themselves', subtitle: 'Aso-ebi: each gets their own order', value: _self, onChanged: (v) => setState(() => _self = v)),
        ]),
      ]),
    );
  }
}

class _PostUpdate extends StatefulWidget {
  const _PostUpdate({required this.project});
  final Json project;

  @override
  State<_PostUpdate> createState() => _PostUpdateState();
}

class _PostUpdateState extends State<_PostUpdate> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void dispose() {
    for (final c in [_title, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _photos = [];
  bool _publish = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final canPublish = Session.to.can('Publish project update');
    return SheetPage(
      title: 'Update',
      actionLabel: 'Post',
      busy: _busy,
      onAction: () async {
        if (_body.text.trim().isEmpty) {
          Toast.error(context, 'Write the update.');
          return;
        }
        setState(() => _busy = true);
        final r = await guard(context, () => Repo.postUpdate(widget.project.s('id'), body: _body.text.trim(), title: _title.text.trim(), publish: _publish && canPublish, photos: _photos));
        if (!context.mounted) return;
        setState(() => _busy = false);
        if (r != null) {
          Toast.show(context, _publish ? 'Published to the client' : 'Saved for review');
          Navigator.pop(context, r);
        }
      },
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [
          FieldRow(label: 'Title', controller: _title, placeholder: 'Optional'),
          FieldRow(label: 'What’s new', controller: _body, maxLines: 5, placeholder: 'All six bridesmaids’ dresses are cut'),
        ]),
        Section(children: [
          Cell(
            icon: CupertinoIcons.photo_on_rectangle,
            iconColor: AppColors.blue,
            title: _photos.isEmpty ? 'Add photos' : Fmt.plural(_photos.length, 'photo'),
            titleColor: AppColors.tint,
            onTap: () async {
              final p = await Photos.pickMany(context);
              if (p.isNotEmpty) setState(() => _photos = p);
            },
          ),
          if (canPublish) SwitchRow(title: 'Publish now', subtitle: 'The client sees it and is e-mailed', value: _publish, onChanged: (v) => setState(() => _publish = v)),
        ]),
      ]),
    );
  }
}
