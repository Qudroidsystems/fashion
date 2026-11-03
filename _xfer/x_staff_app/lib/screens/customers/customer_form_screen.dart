import 'package:flutter/cupertino.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

/// Add or edit a customer. A possible duplicate (same phone, e-mail or name) is
/// shown before anything is saved, as on the website.
class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.customer});
  final Json? customer;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  late final Json c = widget.customer ?? {};
  late final _first = TextEditingController(text: c.s('first_name'));
  late final _last = TextEditingController(text: c.s('last_name'));
  late final _phone = TextEditingController(text: c.s('phone'));
  late final _whatsapp = TextEditingController(text: c.s('whatsapp'));
  late final _email = TextEditingController(text: c.s('email'));
  late final _address = TextEditingController(text: c.s('address'));
  late final _city = TextEditingController(text: c.s('city'));
  late final _state = TextEditingController(text: c.s('state'));
  late final _occupation = TextEditingController(text: c.s('occupation'));
  late String? _gender = c.so('gender');
  late DateTime? _birthday = Fmt.date(c.so('birthday'));
  late bool _vip = c.b('is_vip');
  late final _tags = TextEditingController(text: c.strings('tags').join(', '));

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _whatsapp, _email, _address, _city, _state, _occupation, _tags]) {
      c.dispose();
    }
    super.dispose();
  }

  final _key = Api.newKey();

  bool _busy = false;
  Map<String, List<String>> _errors = {};

  bool get _editing => widget.customer != null;

  Json _body() => {
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'phone': _phone.text.trim(),
        'whatsapp': _whatsapp.text.trim(),
        'email': _email.text.trim(),
        'gender': _gender,
        'birthday': _birthday == null ? null : Fmt.apiDate(_birthday!),
        'address': _address.text.trim(),
        'city': _city.text.trim(),
        'state': _state.text.trim(),
        'occupation': _occupation.text.trim(),
        'is_vip': _vip,
        'tags': _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
      }..removeWhere((k, v) => v is String && v.isEmpty && !_editing);

  Future<void> _save({bool confirmDuplicate = false}) async {
    if (_first.text.trim().isEmpty) {
      setState(() => _errors = {'first_name': ['Enter a first name.']});
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final r = _editing
          ? await Repo.updateCustomer(c.s('id'), _body())
          : await Repo.createCustomer(_body(), confirmDuplicate: confirmDuplicate, key: confirmDuplicate ? Api.newKey() : _key);
      if (!mounted) return;
      Toast.show(context, _editing ? 'Saved' : 'Customer added');
      Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.code == 'possible_duplicate') {
        await _duplicate(e.body.l('duplicates'));
      } else if (e.fields.isNotEmpty) {
        setState(() => _errors = e.fields);
        Toast.error(context, e);
      } else {
        Toast.error(context, e);
      }
    }
  }

  Future<void> _duplicate(List<Json> dupes) async {
    final first = dupes.isEmpty ? null : dupes.first;
    final r = await Dialogs.actions<String>(
      context,
      title: 'This may be an existing customer',
      message: dupes
          .take(3)
          .map((d) => '${d.s('name')} · ${d.s('customer_number')}${d.so('phone') != null ? ' · ${d.s('phone')}' : ''}')
          .join('\n'),
      actions: [
        if (first != null) SheetAction('open', 'Use ${first.s('name')}', isDefault: true),
        const SheetAction('create', 'Add as a New Customer'),
      ],
    );
    if (!mounted) return;
    if (r == 'open' && first != null) Navigator.pop(context, first);
    if (r == 'create') _save(confirmDuplicate: true);
  }

  String? _err(String k) => _errors[k]?.first;

  @override
  Widget build(BuildContext context) {
    return SheetPage(
      title: _editing ? 'Edit Customer' : 'New Customer',
      actionLabel: _editing ? 'Save' : 'Add',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 16),
        Section(children: [
          FieldRow(label: 'First name', controller: _first, placeholder: 'Required', autofocus: !_editing, error: _err('first_name'), capitalization: TextCapitalization.words),
          FieldRow(label: 'Last name', controller: _last, placeholder: 'Optional', error: _err('last_name'), capitalization: TextCapitalization.words),
        ]),
        Section(header: 'Contact', children: [
          FieldRow(label: 'Phone', controller: _phone, keyboard: TextInputType.phone, placeholder: '0803 000 0000', error: _err('phone')),
          FieldRow(label: 'WhatsApp', controller: _whatsapp, keyboard: TextInputType.phone, placeholder: 'If different', error: _err('whatsapp')),
          FieldRow(label: 'E-mail', controller: _email, keyboard: TextInputType.emailAddress, capitalization: TextCapitalization.none, error: _err('email')),
        ]),
        Section(header: 'About', children: [
          PickerRow(
            label: 'Gender',
            value: _gender == null ? null : Fmt.words(_gender),
            placeholder: 'Not set',
            onTap: () async {
              final g = await Dialogs.actions<String>(context, actions: const [
                SheetAction('female', 'Female'),
                SheetAction('male', 'Male'),
                SheetAction('', 'Not set'),
              ]);
              if (g != null) setState(() => _gender = g.isEmpty ? null : g);
            },
          ),
          PickerRow(
            label: 'Birthday',
            value: _birthday == null ? null : Fmt.day(_birthday),
            placeholder: 'Not set',
            onTap: () async {
              final d = await Dialogs.pickDate(context, initial: _birthday ?? DateTime(1995, 1, 1), max: DateTime.now());
              if (d != null) setState(() => _birthday = d);
            },
          ),
          FieldRow(label: 'Occupation', controller: _occupation, error: _err('occupation')),
          SwitchRow(title: 'VIP', value: _vip, onChanged: (v) => setState(() => _vip = v)),
          FieldRow(label: 'Tags', controller: _tags, placeholder: 'Bride, Corporate', capitalization: TextCapitalization.words),
        ]),
        Section(header: 'Address', children: [
          FieldRow(label: 'Street', controller: _address, error: _err('address')),
          FieldRow(label: 'City', controller: _city, capitalization: TextCapitalization.words),
          FieldRow(label: 'State', controller: _state, capitalization: TextCapitalization.words),
        ]),
        if (_errors.isNotEmpty && _errors.keys.any((k) => !['first_name', 'last_name', 'phone', 'whatsapp', 'email', 'occupation', 'address'].contains(k)))
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 4, 32, 16),
            child: Text(_errors.values.expand((e) => e).join('\n'), style: T.footnote(context, color: AppColors.red)),
          ),
        const SizedBox(height: 40),
      ]),
    );
  }
}
