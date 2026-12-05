import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/ui.dart';

/// Create a secure link the customer opens to type their own measurements.
/// The link is shown once (only its hash is kept); share it straight away.
class SendLinkScreen extends StatefulWidget {
  const SendLinkScreen({super.key, required this.customer});
  final Json customer;

  @override
  State<SendLinkScreen> createState() => _SendLinkScreenState();
}

class _SendLinkScreenState extends State<SendLinkScreen> {
  Json? _template;
  int _days = 7;
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  bool _busy = false;
  Json? _result;

  Future<void> _create() async {
    if (_template == null) return;
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.sendMeasurementLink(widget.customer.s('id'), _template!.i('version_id'), days: _days, message: _message.text.trim()));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = r;
    });
  }

  String get _text =>
      'Hello ${widget.customer.s('name').split(' ').first}, please enter your measurements here: ${_result?.s('url')}\n'
      'The link works until ${Fmt.day(_result?.s('expires_at'))}.';

  @override
  Widget build(BuildContext context) {
    if (_result != null) return _done();
    return Async<List<Json>>(
      load: Repo.templates,
      shell: (b) => SheetPage(title: 'Measurement Link', child: b),
      builder: (context, templates, _) => SheetPage(
        title: 'Measurement Link',
        actionLabel: 'Create',
        busy: _busy,
        onAction: _template == null ? null : _create,
        child: ListView(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              '${widget.customer.s('name')} gets a private page to type their own measurements. '
              'Nothing they send is used until someone approves it.',
              style: T.subhead(context),
            ),
          ),
          Section(header: 'Template', children: [
            for (final t in templates)
              Cell(
                title: t.s('name'),
                subtitle: '${t.l('parameters').length} measurements',
                trailing: _template?.i('version_id') == t.i('version_id') ? Icon(CupertinoIcons.check_mark, color: AppColors.tint, size: 20) : null,
                onTap: () => setState(() => _template = t),
              ),
          ]),
          Section(header: 'Link', children: [
            Cell(
              title: 'Works for',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(Fmt.plural(_days, 'day'), style: T.body(context, color: AppColors.secondary)),
                const SizedBox(width: 10),
                _Stepper(value: _days, min: 1, max: 60, onChanged: (v) => setState(() => _days = v)),
              ]),
            ),
            FieldRow(label: 'Message', controller: _message, maxLines: 3, placeholder: 'Optional note shown on the page'),
          ]),
        ]),
      ),
    );
  }

  Widget _done() {
    final url = _result!.s('url');
    return SheetPage(
      title: 'Link Ready',
      cancelLabel: 'Done',
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const SizedBox(height: 12),
        Icon(CupertinoIcons.checkmark_seal_fill, size: 56, color: CupertinoDynamicColor.resolve(AppColors.green, context)),
        const SizedBox(height: 12),
        Text('Send it now', style: T.title2(context), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text('For security the link is shown only once.', style: T.subhead(context), textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Panel(child: Text(url, style: T.callout(context, color: AppColors.tint))),
        const SizedBox(height: 16),
        PrimaryButton('Share…', icon: CupertinoIcons.share, onPressed: () => SharePlus.instance.share(ShareParams(text: _text))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TintedButton('WhatsApp', icon: CupertinoIcons.chat_bubble, expand: true, onPressed: () {
              final phone = (widget.customer.so('whatsapp') ?? widget.customer.s('phone')).replaceAll(RegExp(r'[^0-9]'), '');
              final intl = phone.startsWith('0') ? '234${phone.substring(1)}' : phone;
              launchUrl(Uri.parse('https://wa.me/$intl?text=${Uri.encodeComponent(_text)}'), mode: LaunchMode.externalApplication);
            }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TintedButton('Copy', icon: CupertinoIcons.doc_on_doc, expand: true, onPressed: () {
              Clipboard.setData(ClipboardData(text: url));
              Toast.show(context, 'Link copied');
            }),
          ),
        ]),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, bool enabled, int v) => CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          onPressed: enabled ? () => onChanged(v) : null,
          child: Icon(i, size: 18),
        );
    return Container(
      decoration: BoxDecoration(color: CupertinoDynamicColor.resolve(AppColors.fill, context), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(CupertinoIcons.minus, value > min, value - 1),
        Container(width: 0.5, height: 18, color: CupertinoDynamicColor.resolve(AppColors.separator, context)),
        btn(CupertinoIcons.plus, value < max, value + 1),
      ]),
    );
  }
}
