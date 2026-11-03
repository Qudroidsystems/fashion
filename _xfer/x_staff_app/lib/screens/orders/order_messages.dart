import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

/// "Messages to Ngozi" on an order: what went out automatically (confirmed, paid, ready…) and
/// what staff sent, with a Message button that starts from the house's own wording.
class OrderMessagesSection extends StatelessWidget {
  const OrderMessagesSection({super.key, required this.order, required this.onSent});
  final Json order;
  final VoidCallback onSent;

  @override
  Widget build(BuildContext context) {
    final msgs = order.l('messages');
    final canSend = order.has('message_drafts');
    final first = order.m('customer').s('name').split(' ').first;
    return Section(
      header: 'Messages to $first',
      footer: msgs.isEmpty ? '$first hears automatically when the order is confirmed, paid for and ready.' : null,
      children: [
        for (final m in msgs.take(6))
          Cell(
            title: m.s('label'),
            subtitle: '${m.s('body').replaceAll(RegExp(r'\s+'), ' ')}\n${Fmt.dayTime(m.s('at'))} · ${m.so('by') ?? 'Automatic'}',
            maxLines: 1,
            trailing: Pill(
              switch (m.s('status')) { 'sent' => m.s('result', 'Sent'), 'failed' => 'Not sent', 'cancelled' => 'Stopped', _ => 'Sending' },
              color: switch (m.s('status')) { 'sent' => AppColors.green, 'failed' => AppColors.red, _ => AppColors.grey },
            ),
            onTap: () => Dialogs.alert(context, m.s('label'), [m.s('body'), if (m.so('result') != null && m.s('status') != 'sent') '\n${m.s('result')}'].join()),
          ),
        if (canSend)
          Cell(
            icon: CupertinoIcons.chat_bubble_text_fill,
            iconColor: AppColors.green,
            title: 'Message $first',
            titleColor: AppColors.tint,
            onTap: () async {
              final sent = await present<bool>(context, ComposeMessageScreen(order: order));
              if (sent == true) onSent();
            },
          ),
      ],
    );
  }
}

class ComposeMessageScreen extends StatefulWidget {
  const ComposeMessageScreen({super.key, required this.order});
  final Json order;

  @override
  State<ComposeMessageScreen> createState() => _ComposeMessageScreenState();
}

class _ComposeMessageScreenState extends State<ComposeMessageScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool _busy = false;

  Future<void> _send() async {
    if (_text.text.trim().isEmpty) return Toast.error(context, 'Write the message first.');
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.messageOrderCustomer(widget.order.s('id'), _text.text.trim()));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      HapticFeedback.mediumImpact();
      Toast.show(context, r.s('status') == 'failed' ? 'Couldn’t send: ${r.s('result')}' : 'Message on its way');
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.order.m('customer').s('name').split(' ').first;
    final drafts = widget.order.l('message_drafts');
    return SheetPage(
      title: 'Message $first',
      actionLabel: 'Send',
      busy: _busy,
      onAction: _send,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 12),
        if (drafts.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
              for (final d in drafts)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TintedButton(d.s('label'), onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _text.text = d.s('text'));
                  }),
                ),
            ]),
          ),
        const SizedBox(height: 8),
        Section(
          footer: 'Goes by WhatsApp, SMS or e-mail — the first that works for $first, as set in Customer messages on the website.',
          children: [FieldRow(label: 'Message', controller: _text, maxLines: 8, placeholder: 'Write to $first, or start from one above', autofocus: drafts.isEmpty)],
        ),
      ]),
    );
  }
}
