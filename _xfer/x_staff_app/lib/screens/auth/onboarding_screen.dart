import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/ui.dart';

/// "Set up your fashion house" — shown once to someone who signed up with Google and
/// doesn't belong to a house yet. Creating it starts the free trial, as on the website.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final Json _o = Session.to.onboardingOptions.value;
  late final _name = TextEditingController(text: _o.s('name', Session.to.userName));
  final _house = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _house, _phone, _city]) {
      c.dispose();
    }
    super.dispose();
  }

  late String _currency = _o.s('default_currency', 'NGN');
  late String _timezone = _o.s('default_timezone', 'Africa/Lagos');
  bool _busy = false;
  Map<String, List<String>> _errors = {};

  static const _timezones = {
    'Africa/Lagos': 'West Africa (Lagos)',
    'Africa/Accra': 'Ghana (Accra)',
    'Africa/Nairobi': 'East Africa (Nairobi)',
    'Africa/Johannesburg': 'South Africa',
    'Europe/London': 'United Kingdom',
    'America/New_York': 'US Eastern',
  };

  Map<String, String> get _currencies {
    final raw = _o['currencies'];
    if (raw is Map && raw.isNotEmpty) return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    return const {'NGN': 'Nigerian Naira (₦)'};
  }

  Future<void> _create() async {
    if (_house.text.trim().isEmpty || _phone.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _errors = {
            if (_name.text.trim().isEmpty) 'name': ['Enter your name.'],
            if (_house.text.trim().isEmpty) 'business_name': ['Name your fashion house.'],
            if (_phone.text.trim().isEmpty) 'phone_number': ['Enter a phone number.'],
          });
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      await Session.to.createHouse({
        'name': _name.text.trim(),
        'business_name': _house.text.trim(),
        'phone_number': _phone.text.trim(),
        if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
        'currency_code': _currency,
        'timezone': _timezone,
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _errors = e.fields;
      });
      if (e.fields.isEmpty) Toast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.bg,
      navigationBar: CupertinoNavigationBar(
        border: null,
        automaticallyImplyLeading: false,
        leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: _busy ? null : Session.to.signOut, child: const Text('Sign Out')),
      ),
      child: SafeArea(
        child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
          const SizedBox(height: 8),
          const Center(child: BrandMark(size: 64)),
          const SizedBox(height: 16),
          Text('Set up your fashion house', style: T.title1(context), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text('One last step. Your free trial starts as soon as you create it.', style: T.subhead(context), textAlign: TextAlign.center),
          ),
          const SizedBox(height: 24),
          Section(children: [
            FieldRow(label: 'Your name', controller: _name, capitalization: TextCapitalization.words, error: _errors['name']?.first),
            FieldRow(label: 'House name', controller: _house, placeholder: 'e.g. Adunni Couture', autofocus: true, capitalization: TextCapitalization.words, error: _errors['business_name']?.first),
            FieldRow(label: 'Phone', controller: _phone, keyboard: TextInputType.phone, placeholder: '0803 000 0000', error: _errors['phone_number']?.first),
            FieldRow(label: 'City', controller: _city, placeholder: 'Optional', capitalization: TextCapitalization.words),
          ]),
          Section(children: [
            PickerRow(
              label: 'Currency',
              value: _currencies[_currency] ?? _currency,
              onTap: () async {
                final c = await Dialogs.actions<String>(context, actions: [for (final e in _currencies.entries) SheetAction(e.key, e.value)]);
                if (c != null) setState(() => _currency = c);
              },
            ),
            PickerRow(
              label: 'Time zone',
              value: _timezones[_timezone] ?? _timezone,
              onTap: () async {
                final t = await Dialogs.actions<String>(context, actions: [for (final e in _timezones.entries) SheetAction(e.key, e.value)]);
                if (t != null) setState(() => _timezone = t);
              },
            ),
          ]),
          if (_errors.isNotEmpty && _errors.keys.any((k) => !['name', 'business_name', 'phone_number'].contains(k)))
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
              child: Text(_errors.values.expand((e) => e).join('\n'), style: T.footnote(context, color: AppColors.red)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: PrimaryButton('Create My Fashion House', busy: _busy, onPressed: _create),
          ),
        ]),
      ),
    );
  }
}
