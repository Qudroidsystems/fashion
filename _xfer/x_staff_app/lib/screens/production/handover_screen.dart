import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/lookups.dart';
import '../../data/repository.dart';
import '../../services/photos.dart';
import '../../widgets/ui.dart';

/// Hand finished garments to the customer (collection) or a courier (delivery),
/// with who received them and how it was confirmed.
class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key, required this.order});
  final Json order;

  @override
  State<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends State<HandoverScreen> {
  late final List<Json> _lines = widget.order.l('lines').where((l) => l.s('status') != 'cancelled' && l.s('status') != 'delivered').toList();
  late final Set<int> _chosen = _lines.where((l) => l.s('status') == 'ready' || l.so('status') == null).map((l) => l.i('id')).toSet();
  String _method = 'collection';
  late final _recipient = TextEditingController(text: widget.order.m('customer').s('name'));
  final _phone = TextEditingController();
  final _relationship = TextEditingController();
  final _ref = TextEditingController();
  final _address = TextEditingController();
  final _conditions = TextEditingController();

  @override
  void dispose() {
    for (final c in [_recipient, _phone, _relationship, _ref, _address, _conditions]) {
      c.dispose();
    }
    super.dispose();
  }

  late String _confirmation = Lookups.handoverConfirmations.keys.first;
  String? _photo;
  bool _busy = false;

  /// The customer's items still with the house, to give back with the garments.
  List<Json> _materials = [];
  final Set<String> _giveBack = {};

  @override
  void initState() {
    super.initState();
    if (Session.to.can('Manage customer materials')) {
      Repo.materials(customer: widget.order.m('customer').s('id')).then((p) {
        if (!mounted) return;
        setState(() {
          _materials = p.items;
          _giveBack.addAll(p.items.where((m) => m.m('order').s('id') == widget.order.s('id')).map((m) => m.s('id')));
        });
      }, onError: (_) {});
    }
  }

  double get _balance => widget.order.d('balance');

  Future<void> _save() async {
    if (_chosen.isEmpty) {
      Toast.error(context, 'Choose what is being handed over.');
      return;
    }
    if (_recipient.text.trim().isEmpty) {
      Toast.error(context, 'Who received it?');
      return;
    }
    if (_balance > 0 && _conditions.text.trim().isEmpty) {
      final go = await Dialogs.confirm(context,
          title: '${Fmt.money(_balance)} is still owed',
          message: 'The house may not allow release with a balance. If it does, write down the terms agreed.',
          confirm: 'Try Anyway');
      if (!go || !mounted) return;
    }
    setState(() => _busy = true);
    final fields = <String, String>{
      'order': widget.order.s('id'),
      'method': _method,
      'recipient_name': _recipient.text.trim(),
      'confirmation': _confirmation,
      if (_phone.text.trim().isNotEmpty) 'recipient_phone': _phone.text.trim(),
      if (_relationship.text.trim().isNotEmpty) 'relationship': _relationship.text.trim(),
      if (_ref.text.trim().isNotEmpty) 'confirmation_ref': _ref.text.trim(),
      if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
      if (_conditions.text.trim().isNotEmpty) 'outstanding_conditions': _conditions.text.trim(),
    };
    var i = 0;
    for (final id in _chosen) {
      fields['lines[${i++}]'] = '$id';
    }
    var j = 0;
    for (final id in _giveBack) {
      fields['material_ids[${j++}]'] = id;
    }
    final r = await guard(context, () => Repo.handover(fields, photo: _photo));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      HapticFeedback.heavyImpact();
      Toast.show(context, 'Handed over · ${r.s('number')}');
      Navigator.pop(context, r);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: 'Hand Over',
      actionLabel: 'Done',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 12),
        Segments<String>(value: _method, items: const {'collection': 'Collected', 'delivery': 'Delivered'}, onChanged: (v) => setState(() => _method = v)),
        Section(header: 'Items', children: [
          for (final l in _lines)
            Cell(
              title: l.s('description'),
              subtitle: l.so('status') == null ? null : Fmt.words(l.s('status')),
              trailing: Icon(
                _chosen.contains(l.i('id')) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                color: CupertinoDynamicColor.resolve(_chosen.contains(l.i('id')) ? AppColors.tint : AppColors.tertiary, context),
              ),
              onTap: () => setState(() => _chosen.contains(l.i('id')) ? _chosen.remove(l.i('id')) : _chosen.add(l.i('id'))),
            ),
        ]),
        if (_materials.isNotEmpty)
          Section(
            header: 'Give back with this',
            footer: '${widget.order.m('customer').s('name').split(' ').first}’s items still with you. Untick anything staying here.',
            children: [
              for (final m in _materials)
                Cell(
                  leading: m.so('photo') != null ? Picture(m.s('photo'), width: 40, height: 40, radius: 8) : null,
                  title: m.s('summary'),
                  subtitle: [m.s('number'), if (m.so('location') != null) m.s('location')].join(' · '),
                  trailing: Icon(
                    _giveBack.contains(m.s('id')) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                    color: CupertinoDynamicColor.resolve(_giveBack.contains(m.s('id')) ? AppColors.tint : AppColors.tertiary, context),
                  ),
                  onTap: () => setState(() => _giveBack.contains(m.s('id')) ? _giveBack.remove(m.s('id')) : _giveBack.add(m.s('id'))),
                ),
            ],
          ),
        Section(header: 'Received by', children: [
          FieldRow(label: 'Name', controller: _recipient, capitalization: TextCapitalization.words),
          FieldRow(label: 'Phone', controller: _phone, keyboard: TextInputType.phone, placeholder: 'Optional'),
          FieldRow(label: 'Relationship', controller: _relationship, placeholder: 'e.g. Sister, courier'),
          if (_method == 'delivery') FieldRow(label: 'Address', controller: _address),
        ]),
        Section(header: 'Confirmed by', children: [
          for (final e in Lookups.handoverConfirmations.entries)
            Cell(
              title: e.value,
              trailing: _confirmation == e.key ? Icon(CupertinoIcons.check_mark, color: AppColors.tint, size: 20) : null,
              onTap: () => setState(() => _confirmation = e.key),
            ),
          FieldRow(label: 'Reference', controller: _ref, placeholder: 'Code, ID number…'),
          Cell(
            leading: _photo == null ? null : ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.file(File(_photo!), width: 40, height: 40, fit: BoxFit.cover)),
            icon: _photo == null ? CupertinoIcons.camera : null,
            iconColor: AppColors.blue,
            title: _photo == null ? 'Add a photo' : 'Photo added',
            titleColor: AppColors.tint,
            onTap: () async {
              final p = await Photos.pick(context);
              if (p != null) setState(() => _photo = p);
            },
          ),
        ]),
        if (_balance > 0)
          Section(header: '${Fmt.money(_balance)} still owed', footer: 'Only if the house allows release with a balance.', children: [
            FieldRow(label: 'Terms agreed', controller: _conditions, maxLines: 3, placeholder: 'e.g. Pays the rest by Friday'),
          ]),
        const SizedBox(height: 40),
      ]),
    );
  }
}
