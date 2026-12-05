import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../services/photos.dart';
import '../../widgets/async.dart';
import '../../widgets/motion.dart';
import '../../widgets/ui.dart';
import '../customers/customer_screen.dart';
import '../customers/customers_screen.dart';
import 'scan_code_screen.dart';

/* =============================== shared bits =============================== */

Color materialStatusColor(Json m) => m.b('overdue')
    ? AppColors.red
    : switch (m.s('status')) {
        'held' => AppColors.blue,
        'in_use' => AppColors.purple,
        'returned' => AppColors.green,
        'written_off' => AppColors.red,
        _ => AppColors.grey,
      };

/// Kinds, purposes, units and messaging channels, loaded once.
class MaterialMeta {
  static Json? _cache;
  static Future<Json> get() async => _cache ??= await Repo.materialsMeta();
  static List<Json> list(Json meta, String key) => meta.l(key);
}

/// Opens the right screen for a scanned tag.
Future<void> scanMaterialTag(BuildContext context) async {
  final code = await Navigator.of(context, rootNavigator: true).push<String>(
    CupertinoPageRoute(fullscreenDialog: true, builder: (_) => const ScanCodeScreen(title: 'Scan a tag', hint: 'Point the camera at the QR code on the item’s tag.')),
  );
  if (code == null || !context.mounted) return;
  final m = await guard(context, () => Repo.materialLookup(code));
  if (m != null && context.mounted) push(context, MaterialScreen(id: m.s('id'), number: m.s('number')));
}

class MaterialCell extends StatelessWidget {
  const MaterialCell({super.key, required this.m, this.onChanged, this.showCustomer = true});
  final Json m;
  final VoidCallback? onChanged;
  final bool showCustomer;

  @override
  Widget build(BuildContext context) {
    return Cell(
      leading: m.so('photo') != null
          ? Picture(m.s('photo'), width: 44, height: 44, radius: 9)
          : IconTile(m.s('kind') == 'garment' ? CupertinoIcons.person_crop_square : CupertinoIcons.square_stack_3d_up, color: AppColors.teal, size: 40),
      title: m.s('summary'),
      subtitle: [
        m.s('number'),
        if (showCustomer) m.m('customer').s('name'),
        if (m.so('location') != null) m.s('location'),
      ].where((x) => x.isNotEmpty).join(' · '),
      trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Pill(m.b('overdue') ? 'Give back' : m.s('status_label'), color: materialStatusColor(m)),
        if (m.b('with_house')) ...[
          const SizedBox(height: 3),
          Text('${m.i('days_held')}d', style: T.caption(context)),
        ],
      ]),
      onTap: () async {
        await push(context, MaterialScreen(id: m.s('id'), number: m.s('number')));
        onChanged?.call();
      },
    );
  }
}

/* ================================ the list ================================ */

class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({super.key});

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  String _show = 'with_house';
  final _list = GlobalKey<PagedListPageState>();

  @override
  Widget build(BuildContext context) {
    final canManage = Session.to.can('Manage customer materials');
    return PagedListPage(
      key: _list,
      title: 'Customer Materials',
      searchPlaceholder: 'Tag, customer, item, shelf',
      filterKey: _show,
      fetch: (page, q) => Repo.materials(show: _show, q: q, page: page),
      header: Segments<String>(
        value: _show,
        items: const {'with_house': 'With us', 'overdue': 'Give back', 'returned': 'Returned'},
        onChanged: (v) => setState(() => _show = v),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        CupertinoButton(padding: EdgeInsets.zero, onPressed: () => scanMaterialTag(context), child: const Icon(CupertinoIcons.qrcode_viewfinder)),
        if (canManage)
          CupertinoButton(
            padding: const EdgeInsets.only(left: 12),
            child: const Icon(CupertinoIcons.add),
            onPressed: () async {
              final r = await present<Json>(context, const ReceiveMaterialScreen());
              if (r != null && context.mounted) {
                _list.currentState?.refresh();
                push(context, MaterialScreen(id: r.s('id'), number: r.s('number')));
              }
            },
          ),
      ]),
      empty: EmptyState(
        icon: CupertinoIcons.archivebox,
        title: _show == 'overdue' ? 'Nothing to give back' : 'Nothing here',
        message: _show == 'with_house' ? 'Fabric and garments customers leave with you appear here. Tap + to receive one.' : 'All clear.',
      ),
      itemBuilder: (context, m, refresh) => MaterialCell(m: m, onChanged: refresh),
    );
  }
}

/* ============================ section for others =========================== */

/// "Materials with us" on a customer or an order, with a Receive button.
class MaterialsSection extends StatefulWidget {
  const MaterialsSection({super.key, required this.customer, this.orderId});
  final Json customer;
  final String? orderId;

  @override
  State<MaterialsSection> createState() => _MaterialsSectionState();
}

class _MaterialsSectionState extends State<MaterialsSection> {
  late Future<PageOf<Json>> _f = _load();

  Future<PageOf<Json>> _load() => Repo.materials(show: 'with_house', customer: widget.customer.s('id'), order: widget.orderId);

  void _refresh() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) {
    final canManage = Session.to.can('Manage customer materials');
    return FutureBuilder<PageOf<Json>>(
      future: _f,
      builder: (context, snap) {
        final items = snap.data?.items ?? const <Json>[];
        if (snap.hasError || (!snap.hasData && !canManage)) return const SizedBox.shrink();
        if (items.isEmpty && !canManage) return const SizedBox.shrink();
        return Appear(
          child: Section(
            header: widget.orderId == null ? 'Materials with us' : 'Customer’s materials',
            footer: items.isNotEmpty && widget.orderId == null ? 'Things ${widget.customer.s('name').split(' ').first} left with you. They’re reminded to collect them.' : null,
            children: [
              for (final m in items) MaterialCell(m: m, showCustomer: false, onChanged: _refresh),
              if (canManage)
                Cell(
                  icon: CupertinoIcons.tray_arrow_down_fill,
                  iconColor: AppColors.teal,
                  title: items.isEmpty ? 'Receive fabric or a garment' : 'Receive another item',
                  titleColor: AppColors.tint,
                  onTap: () async {
                    final r = await present<Json>(context, ReceiveMaterialScreen(customer: widget.customer, orderId: widget.orderId));
                    if (r != null) _refresh();
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

/* ================================ detail ================================== */

class MaterialScreen extends StatefulWidget {
  const MaterialScreen({super.key, required this.id, this.number});
  final String id;
  final String? number;

  @override
  State<MaterialScreen> createState() => _MaterialScreenState();
}

class _MaterialScreenState extends State<MaterialScreen> {
  final _async = GlobalKey<AsyncState<Json>>();

  Future<void> _reload() async => _async.currentState?.reload();

  Future<void> _run(Future<Json?> Function() action, String done) async {
    final r = await guard(context, action);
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
      load: () => Repo.material(widget.id),
      shell: (b) => DetailPage(title: widget.number ?? 'Item', child: b),
      loading: DetailPage(title: widget.number ?? 'Item', child: const SkeletonList(rows: 5, header: true)),
      builder: (context, m, reload) {
        final canManage = Session.to.can('Manage customer materials');
        final withUs = m.b('with_house');
        final photos = m.strings('photos');
        return DetailPage(
          title: m.s('number'),
          bottom: canManage && withUs
              ? PrimaryButton('Give Back', icon: CupertinoIcons.hand_raised_fill, onPressed: () async {
                  final ok = await present<bool>(context, GiveBackScreen(material: m));
                  if (ok == true) _reload();
                })
              : null,
          child: CustomScrollView(physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()), slivers: [
            CupertinoSliverRefreshControl(onRefresh: reload),
            SliverToBoxAdapter(
              child: Appear(
                child: _Gallery(
                  photos: photos,
                  canAdd: canManage && photos.length < 6,
                  onAdd: () async {
                    final p = await Photos.several(context, max: 6 - photos.length);
                    if (p.isNotEmpty) _run(() => Repo.addMaterialPhotos(m.s('id'), p), p.length == 1 ? 'Photo added' : '${p.length} photos added');
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(child: Appear(delay: Motion.stagger(1), child: _summary(m))),
            if (canManage && withUs) SliverToBoxAdapter(child: Appear(delay: Motion.stagger(2), child: _actions(m))),
            SliverToBoxAdapter(child: Appear(delay: Motion.stagger(3), child: _details(m))),
            if (m.l('messages').isNotEmpty || withUs) SliverToBoxAdapter(child: Appear(delay: Motion.stagger(4), child: _reminders(m))),
            SliverToBoxAdapter(child: Appear(delay: Motion.stagger(5), child: _history(m))),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
        );
      },
    );
  }

  Widget _summary(Json m) {
    final c = m.m('customer');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Pill(m.s('status_label'), color: materialStatusColor(m)),
            if (m.b('overdue')) ...[const SizedBox(width: 6), const Pill('Should go back', color: AppColors.red, filled: true)],
            const Spacer(),
            Text(m.s('kind_label'), style: T.caption(context)),
          ]),
          const SizedBox(height: 10),
          Text(m.s('summary'), style: T.title3(context)),
          if (m.so('condition_notes') != null) ...[const SizedBox(height: 4), Text(m.s('condition_notes'), style: T.subhead(context))],
          const SizedBox(height: 12),
          Pressable(
            onTap: () => push(context, _customerScreen(c)),
            child: Row(children: [
              Avatar(c.s('name'), size: 36),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.s('name'), style: T.headline(context)),
                if (c.so('phone') != null) Text(c.s('phone'), style: T.footnote(context)),
              ])),
              const CupertinoListTileChevron(),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Fact('Where', m.so('location') ?? '—')),
            Expanded(child: Fact(m.b('with_house') ? 'With us' : 'Kept', '${m.i('days_held')} ${m.i('days_held') == 1 ? 'day' : 'days'}')),
            Expanded(child: Fact('Collect by', Fmt.day(m.so('collect_by'), empty: '—'), align: CrossAxisAlignment.end)),
          ]),
        ]),
      ),
    );
  }

  Widget _customerScreen(Json c) => CustomerScreen(id: c.s('id'), name: c.s('name'));

  Widget _actions(Json m) {
    final inUse = m.s('status') == 'in_use';
    return Section(children: [
      Cell(
        icon: inUse ? CupertinoIcons.archivebox_fill : CupertinoIcons.scissors,
        iconColor: inUse ? AppColors.blue : AppColors.purple,
        title: inUse ? 'Back in store' : 'Take to the workroom',
        subtitle: inUse ? 'Put it back on a shelf' : 'Say who has it now',
        onTap: () async {
          final where = await Dialogs.prompt(context,
              title: inUse ? 'Where is it now?' : 'Who has it?', placeholder: inUse ? 'e.g. Shelf B2' : 'e.g. With Bisi (cutting)', required: false, confirm: 'Move');
          if (where == null) return;
          _run(() => Repo.moveMaterial(m.s('id'), inUse ? 'held' : 'in_use', location: where.isEmpty ? null : where), inUse ? 'Back in store' : 'In the workroom');
        },
      ),
      Cell(
        icon: CupertinoIcons.bell_fill,
        iconColor: AppColors.orange,
        title: 'Remind ${m.m('customer').s('name').split(' ').first} to collect',
        onTap: () => remindCustomer(context, m.m('customer'), whatsappLink: m.so('whatsapp_link')).then((ok) {
          if (ok) _reload();
        }),
      ),
      Cell(
        icon: CupertinoIcons.text_bubble_fill,
        iconColor: AppColors.grey,
        title: 'Add a note',
        onTap: () async {
          final n = await Dialogs.prompt(context, title: 'Note', placeholder: 'e.g. Customer will come on Saturday', confirm: 'Add');
          if (n != null && n.isNotEmpty) _run(() => Repo.noteMaterial(m.s('id'), n), 'Note added');
        },
      ),
      Cell(
        icon: CupertinoIcons.checkmark_seal_fill,
        iconColor: AppColors.grey,
        title: 'Nothing to give back',
        subtitle: 'All used in the garment, or lost',
        onTap: () async {
          final how = await Dialogs.actions<String>(context, title: 'Nothing to give back?', actions: const [
            SheetAction('used', 'All used in the garment'),
            SheetAction('written_off', 'Lost or damaged', destructive: true),
          ]);
          if (how == null || !mounted) return;
          final note = await Dialogs.prompt(context,
              title: how == 'used' ? 'Anything to add?' : 'What happened?', placeholder: how == 'used' ? 'Optional' : 'Required', required: how != 'used', confirm: 'Save');
          if (note == null) return;
          _run(() => Repo.closeMaterial(m.s('id'), how, note), how == 'used' ? 'Marked as used up' : 'Written off');
        },
      ),
    ]);
  }

  Widget _details(Json m) {
    return Section(header: 'Details', children: [
      Cell(title: 'Tag', value: m.s('number')),
      Cell(title: 'Brought', value: m.s('purpose_label')),
      if (m.has('order') && m.m('order').isNotEmpty) Cell(title: 'Order', value: m.m('order').s('number')),
      Cell(title: 'Received', value: Fmt.dayTime(m.s('received_at'))),
      if (m.so('received_by') != null) Cell(title: 'Received by', value: m.s('received_by')),
      if (m.so('branch') != null) Cell(title: 'Branch', value: m.s('branch')),
      if (m.so('returned_at') != null) ...[
        Cell(title: m.s('status') == 'returned' ? 'Given back' : m.s('status_label'), value: Fmt.dayTime(m.s('returned_at'))),
        if (m.so('returned_to') != null) Cell(title: 'Collected by', value: [m.s('returned_to'), if (m.so('returned_to_phone') != null) m.s('returned_to_phone')].join(' · ')),
        if (m.d('returned_quantity') > 0) Cell(title: 'Left over', value: '${Fmt.qty(m['returned_quantity'])} ${m.s('unit')}'),
        if (m.so('return_note') != null) Cell(title: 'Note', subtitle: m.s('return_note')),
      ],
    ]);
  }

  Widget _reminders(Json m) {
    final msgs = m.l('messages');
    return Section(
      header: 'Reminders',
      footer: m.b('with_house')
          ? (m.so('next_reminder') != null
              ? 'Next automatic reminder ${Fmt.day(m.s('next_reminder'))}.'
              : m.so('due_on') == null
                  ? (m.has('order') && m.m('order').isNotEmpty ? 'Reminders start once the order is handed over.' : 'Reminders start when it’s due.')
                  : 'No more automatic reminders.')
          : null,
      children: [
        if (msgs.isEmpty) const Cell(title: 'No reminders sent yet'),
        for (final l in msgs)
          Cell(
            title: '${l.s('channel_label')} · ${Fmt.dayTime(l.s('at'))}',
            subtitle: l.so('error'),
            trailing: Pill(Fmt.words(l.s('status')), color: l.s('status') == 'sent' ? AppColors.green : (l.s('status') == 'failed' ? AppColors.red : AppColors.grey)),
          ),
      ],
    );
  }

  Widget _history(Json m) {
    final ev = m.l('events');
    return Section(header: 'History', children: [
      for (final e in ev)
        Cell(
          leading: IconTile(
            switch (e.s('event')) {
              'received' => CupertinoIcons.tray_arrow_down_fill,
              'returned' => CupertinoIcons.hand_raised_fill,
              'reminded' => CupertinoIcons.bell_fill,
              'photo' => CupertinoIcons.camera_fill,
              'note' => CupertinoIcons.text_bubble_fill,
              'in_use' => CupertinoIcons.scissors,
              'written_off' => CupertinoIcons.exclamationmark_triangle_fill,
              _ => CupertinoIcons.arrow_right_arrow_left,
            },
            color: switch (e.s('event')) { 'returned' || 'received' => AppColors.green, 'reminded' => AppColors.orange, 'written_off' => AppColors.red, _ => AppColors.grey },
            size: 30,
          ),
          title: e.s('label'),
          subtitle: [if (e.so('detail') != null) e.s('detail'), '${Fmt.dayTime(e.s('at'))} · ${e.so('by') ?? 'Automatic'}'].join('\n'),
          maxLines: 1,
        ),
    ]);
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.photos, required this.canAdd, required this.onAdd});
  final List<String> photos;
  final bool canAdd;
  final VoidCallback onAdd;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;
  final _pages = PageController(viewportFraction: 0.88);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos;
    if (p.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Panel(
          onTap: widget.canAdd ? widget.onAdd : null,
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(children: [
            Icon(CupertinoIcons.camera_fill, size: 34, color: CupertinoDynamicColor.resolve(AppColors.tint, context)),
            const SizedBox(height: 8),
            Text(widget.canAdd ? 'Take a photo of it' : 'No photos', style: T.headline(context)),
            if (widget.canAdd) Text('So anyone can find it and agree its condition', style: T.footnote(context)),
          ]),
        ),
      );
    }
    final count = p.length + (widget.canAdd ? 1 : 0);
    return Column(children: [
      const SizedBox(height: 12),
      SizedBox(
        height: 260,
        child: PageView.builder(
          controller: _pages,
          itemCount: count,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: i == p.length
                ? Panel(
                    onTap: widget.onAdd,
                    child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(CupertinoIcons.camera_fill, size: 30, color: CupertinoDynamicColor.resolve(AppColors.tint, context)),
                      const SizedBox(height: 6),
                      Text('Add photo', style: T.headline(context, color: AppColors.tint)),
                    ])),
                  )
                : Pressable(
                    onTap: () => Navigator.of(context, rootNavigator: true).push(CupertinoPageRoute(fullscreenDialog: true, builder: (_) => _PhotoViewer(url: p[i]))),
                    child: Hero(tag: p[i], child: Picture(p[i], height: 260, width: double.infinity, radius: 16)),
                  ),
          ),
        ),
      ),
      if (count > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: Motion.fast,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: CupertinoDynamicColor.resolve(i == _page ? AppColors.tint : AppColors.fill, context),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ),
    ]);
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
        backgroundColor: CupertinoColors.black,
        navigationBar: CupertinoNavigationBar(
          backgroundColor: const Color(0x99000000),
          border: null,
          leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: () => Navigator.pop(context), child: const Text('Done', style: TextStyle(color: CupertinoColors.white))),
        ),
        child: Center(child: InteractiveViewer(maxScale: 5, child: Hero(tag: url, child: Image.network(url, fit: BoxFit.contain)))),
      );
}

/* ================================ remind ================================== */

/// Choose how to remind the customer, then send. Returns true if anything went.
Future<bool> remindCustomer(BuildContext context, Json customer, {String? whatsappLink}) async {
  final meta = await guard(context, MaterialMeta.get);
  if (meta == null || !context.mounted) return false;
  final r = await present<bool>(context, _RemindScreen(customer: customer, channels: meta.l('channels'), whatsappLink: whatsappLink));
  return r == true;
}

class _RemindScreen extends StatefulWidget {
  const _RemindScreen({required this.customer, required this.channels, this.whatsappLink});
  final Json customer;
  final List<Json> channels;
  final String? whatsappLink;

  @override
  State<_RemindScreen> createState() => _RemindScreenState();
}

class _RemindScreenState extends State<_RemindScreen> {
  late final Set<String> _on = {for (final c in widget.channels) if (c.b('ready')) c.s('value')};
  bool _busy = false;

  Future<void> _send() async {
    if (_on.isEmpty) return Toast.error(context, 'Choose at least one way.');
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.remindAboutMaterials(widget.customer.s('id'), _on.toList()));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == null) return;
    final sent = r.strings('sent');
    final problems = r.l('results').where((x) => x.s('status') != 'sent').map((x) => '${x.s('label')}: ${x.s('error')}').toList();
    if (sent.isNotEmpty) {
      HapticFeedback.mediumImpact();
      Toast.show(context, 'Reminder sent');
      if (problems.isNotEmpty) await Dialogs.alert(context, 'Some didn’t go', problems.join('\n'));
      if (mounted) Navigator.pop(context, true);
    } else {
      await Dialogs.alert(context, 'Nothing was sent', problems.join('\n'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.customer.s('name').split(' ').first;
    return SheetPage(
      title: 'Remind $first',
      actionLabel: 'Send',
      busy: _busy,
      onAction: _send,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(
          header: 'Send by',
          footer: 'The message lists everything of $first’s still with you and asks them to collect it. Customers who said no to a channel aren’t messaged on it.',
          children: [
            for (final c in widget.channels)
              SwitchRow(
                title: c.b('ready') ? c.s('label') : '${c.s('label')} — not set up',
                value: _on.contains(c.s('value')),
                onChanged: c.b('ready') ? (v) => setState(() => v ? _on.add(c.s('value')) : _on.remove(c.s('value'))) : null,
              ),
          ],
        ),
        if (widget.whatsappLink != null)
          Section(footer: 'Opens WhatsApp on this phone with the message ready, so you send it yourself.', children: [
            Cell(
              icon: CupertinoIcons.chat_bubble_2_fill,
              iconColor: AppColors.green,
              title: 'Send from my WhatsApp',
              onTap: () => launchUrl(Uri.parse(widget.whatsappLink!), mode: LaunchMode.externalApplication),
            ),
          ]),
      ]),
    );
  }
}

/* ============================== give it back ============================== */

class GiveBackScreen extends StatefulWidget {
  const GiveBackScreen({super.key, required this.material});
  final Json material;

  @override
  State<GiveBackScreen> createState() => _GiveBackScreenState();
}

class _GiveBackScreenState extends State<GiveBackScreen> {
  late final List<Json> _items = [widget.material, ...widget.material.l('others')];
  late final Set<String> _chosen = {widget.material.s('id')};
  late final Map<String, TextEditingController> _left = {for (final m in _items) if (m.d('quantity') > 0) m.s('id'): TextEditingController()};
  late final _to = TextEditingController(text: widget.material.m('customer').s('name'));
  late final _phone = TextEditingController(text: widget.material.m('customer').s('phone'));
  final _note = TextEditingController();

  @override
  void dispose() {
    for (final c in [_to, _phone, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;

  Future<void> _save() async {
    if (_chosen.isEmpty) return Toast.error(context, 'Tick what is going back.');
    if (_to.text.trim().isEmpty) return Toast.error(context, 'Who collected it?');
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.returnMaterials({
          'materials': _chosen.toList(),
          'returned_to': _to.text.trim(),
          if (_phone.text.trim().isNotEmpty) 'returned_to_phone': _phone.text.trim(),
          if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
          'quantities': {for (final e in _left.entries) if (_chosen.contains(e.key) && e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()},
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      HapticFeedback.heavyImpact();
      Toast.show(context, _chosen.length == 1 ? 'Given back' : '${_chosen.length} items given back');
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Give Back',
      actionLabel: 'Done',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 12),
        Section(
          header: 'Going back',
          footer: _items.length > 1 ? 'Also tick the customer’s other items going back now.' : null,
          children: [
            for (final m in _items) ...[
              Cell(
                leading: m.so('photo') != null ? Picture(m.s('photo'), width: 40, height: 40, radius: 8) : null,
                title: m.s('summary'),
                subtitle: [m.s('number'), if (m.so('location') != null) m.s('location')].join(' · '),
                trailing: Icon(
                  _chosen.contains(m.s('id')) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                  color: CupertinoDynamicColor.resolve(_chosen.contains(m.s('id')) ? AppColors.tint : AppColors.tertiary, context),
                ),
                onTap: () => setState(() => _chosen.contains(m.s('id')) ? _chosen.remove(m.s('id')) : _chosen.add(m.s('id'))),
              ),
              if (_chosen.contains(m.s('id')) && _left.containsKey(m.s('id')))
                FieldRow(label: 'Left over', controller: _left[m.s('id')]!, keyboard: const TextInputType.numberWithOptions(decimal: true), placeholder: '${m.s('unit')} (optional)'),
            ],
          ],
        ),
        Section(header: 'Collected by', children: [
          FieldRow(label: 'Name', controller: _to, capitalization: TextCapitalization.words),
          FieldRow(label: 'Phone', controller: _phone, keyboard: TextInputType.phone, placeholder: 'Optional'),
          FieldRow(label: 'Note', controller: _note, placeholder: 'Optional'),
        ]),
      ]),
    );
  }
}

/* ================================ receive ================================= */

class ReceiveMaterialScreen extends StatefulWidget {
  const ReceiveMaterialScreen({super.key, this.customer, this.orderId});
  final Json? customer;
  final String? orderId;

  @override
  State<ReceiveMaterialScreen> createState() => _ReceiveMaterialScreenState();
}

class _ReceiveMaterialScreenState extends State<ReceiveMaterialScreen> {
  Json? _customer;
  Json? _order;
  List<Json> _orders = [];
  String _kind = 'fabric';
  String _purpose = 'sew';
  String _unit = 'yd';
  DateTime? _collectBy;
  final _desc = TextEditingController();
  final _colour = TextEditingController();
  final _qty = TextEditingController();
  final _location = TextEditingController();
  final _condition = TextEditingController();

  @override
  void dispose() {
    for (final c in [_desc, _colour, _qty, _location, _condition]) {
      c.dispose();
    }
    super.dispose();
  }

  final List<String> _photos = [];
  bool _busy = false;
  Json _meta = const {};

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    if (_customer != null) _loadOrders();
    MaterialMeta.get().then((m) {
      if (mounted) setState(() => _meta = m);
    }, onError: (_) {});
  }

  Future<void> _loadOrders() async {
    try {
      final p = await Repo.orders(customer: _customer!.s('id'));
      if (!mounted) return;
      setState(() {
        _orders = p.items.where((o) => !['closed', 'cancelled'].contains(o.s('status'))).toList();
        if (widget.orderId != null) _order = _orders.where((o) => o.s('id') == widget.orderId).firstOrNull;
      });
    } catch (_) {}
  }

  String _label(String key, String value) =>
      _meta.l(key).where((x) => x.s('value') == value).map((x) => x.s('label')).firstOrNull ?? Fmt.words(value);

  Future<void> _choose(String key, String title, String current, ValueChanged<String> set) async {
    final items = _meta.l(key);
    if (items.isEmpty) return;
    final r = await Dialogs.choose<Json>(context, title: title, items: items, label: (x) => x.s('label'), selected: items.where((x) => x.s('value') == current).firstOrNull);
    if (r != null) setState(() => set(r.s('value')));
  }

  Future<void> _addPhotos() async {
    final p = await Photos.several(context, max: 6 - _photos.length);
    if (p.isNotEmpty) {
      HapticFeedback.selectionClick();
      setState(() => _photos.addAll(p));
    }
  }

  Future<void> _save() async {
    if (_customer == null) return Toast.error(context, 'Choose the customer.');
    if (_desc.text.trim().isEmpty) return Toast.error(context, 'Describe what was left with you.');
    if (_photos.isEmpty) {
      final go = await Dialogs.confirm(context, title: 'No photo?', message: 'A photo makes it easy to find and to agree its condition when it goes back.', confirm: 'Save Without');
      if (!go || !mounted) return;
    }
    setState(() => _busy = true);
    final fields = <String, String>{
      'customer': _customer!.s('id'),
      if (_order != null) 'order': _order!.s('id'),
      'kind': _kind,
      'purpose': _purpose,
      'description': _desc.text.trim(),
      if (_colour.text.trim().isNotEmpty) 'colour': _colour.text.trim(),
      if (_qty.text.trim().isNotEmpty) ...{'quantity': _qty.text.trim(), 'unit': _unit},
      if (_location.text.trim().isNotEmpty) 'location': _location.text.trim(),
      if (_condition.text.trim().isNotEmpty) 'condition_notes': _condition.text.trim(),
      if (_collectBy != null) 'collect_by': Fmt.apiDate(_collectBy!),
    };
    final r = await guard(context, () => Repo.receiveMaterial(fields, _photos));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      HapticFeedback.heavyImpact();
      await Dialogs.alert(context, 'Tag it: ${r.s('number')}', 'Write ${r.s('number')} on a tag and pin it to the item, or print the tag from the website.');
      if (mounted) Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Receive Item',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 12),
        _photoStrip(),
        Section(children: [
          PickerRow(
            label: 'Customer',
            value: _customer?.s('name') ?? 'Choose',
            onTap: widget.customer != null
                ? () {}
                : () async {
                    final c = await CustomerPicker.pick(context);
                    if (c != null) {
                      setState(() {
                        _customer = c;
                        _order = null;
                        _orders = [];
                      });
                      _loadOrders();
                    }
                  },
          ),
          if (_customer != null)
            PickerRow(
              label: 'For order',
              value: _order?.s('number') ?? 'Not yet',
              onTap: () async {
                if (_orders.isEmpty) return Toast.show(context, 'No open orders for this customer', icon: CupertinoIcons.info_circle_fill);
                final r = await Dialogs.choose<Json>(context, title: 'Order', items: _orders, label: (o) => o.s('number'), subtitle: (o) => o.so('title') ?? Fmt.words(o.s('status')), selected: _order);
                if (r != null) setState(() => _order = r);
              },
            ),
        ]),
        Section(header: 'What it is', children: [
          PickerRow(label: 'Kind', value: _label('kinds', _kind), onTap: () => _choose('kinds', 'Kind', _kind, (v) => _kind = v)),
          PickerRow(label: 'Brought', value: _label('purposes', _purpose), onTap: () => _choose('purposes', 'Brought', _purpose, (v) => _purpose = v)),
          FieldRow(label: 'Description', controller: _desc, placeholder: 'e.g. Swiss voile lace', capitalization: TextCapitalization.sentences),
          FieldRow(label: 'Colour', controller: _colour, placeholder: 'Optional', capitalization: TextCapitalization.sentences),
          FieldRow(label: 'Quantity', controller: _qty, keyboard: const TextInputType.numberWithOptions(decimal: true), placeholder: 'Optional'),
          PickerRow(label: 'Unit', value: _label('units', _unit), onTap: () => _choose('units', 'Unit', _unit, (v) => _unit = v)),
        ]),
        Section(header: 'Condition', footer: 'Stains, tears, and anything that came with it — buttons, a bag, the receipt.', children: [
          FieldRow(label: 'Notes', controller: _condition, maxLines: 3, placeholder: 'e.g. Small stain near the hem'),
        ]),
        Section(header: 'Keeping it', children: [
          FieldRow(label: 'Where', controller: _location, placeholder: 'e.g. Shelf B2, bag 14', capitalization: TextCapitalization.sentences),
          PickerRow(
            label: 'Collect by',
            value: _collectBy == null ? 'Optional' : DateFormat('EEE d MMM y').format(_collectBy!),
            onTap: () async {
              final d = await Dialogs.pickDate(context, initial: _collectBy ?? DateTime.now().add(const Duration(days: 14)), min: DateTime.now());
              if (d != null) setState(() => _collectBy = d);
            },
          ),
        ]),
        const SizedBox(height: 40),
      ]),
    );
  }

  Widget _photoStrip() {
    return SizedBox(
      height: 112,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
        if (_photos.length < 6)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Pressable(
              onTap: _addPhotos,
              child: Container(
                width: 100,
                decoration: BoxDecoration(
                  color: CupertinoDynamicColor.resolve(AppColors.tint, context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(CupertinoIcons.camera_fill, color: CupertinoDynamicColor.resolve(AppColors.tint, context), size: 28),
                  const SizedBox(height: 6),
                  Text(_photos.isEmpty ? 'Take photo' : 'Add more', style: T.footnote(context, color: AppColors.tint, w: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        for (var i = 0; i < _photos.length; i++)
          Appear(
            key: ValueKey(_photos[i]),
            scale: true,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(_photos[i]), width: 100, height: 112, fit: BoxFit.cover)),
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => setState(() => _photos.removeAt(i)),
                    child: Container(
                      decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                      padding: const EdgeInsets.all(3),
                      child: const Icon(CupertinoIcons.xmark, color: CupertinoColors.white, size: 14),
                    ),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
