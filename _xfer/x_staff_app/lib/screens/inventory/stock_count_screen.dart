import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/ui.dart';

/// Count items at one branch (scan or type each code). Only the differences
/// from what was recorded are posted, after approval if above the house limit.
class StockCountScreen extends StatefulWidget {
  const StockCountScreen({super.key});

  @override
  State<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends State<StockCountScreen> {
  late Json? _branch = Session.to.branches.isEmpty ? null : Session.to.branches.first;
  final _lines = <(Json, TextEditingController)>[];
  final _code = TextEditingController();
  final _reason = TextEditingController(text: 'Stock count');

  @override
  void dispose() {
    for (final c in [_code, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;

  Future<void> _add(String code) async {
    final c = code.trim();
    if (c.isEmpty) return;
    try {
      final item = await Repo.item(c);
      if (_lines.any((l) => l.$1.s('id') == item.s('id'))) {
        if (mounted) Toast.show(context, '${item.s('name')} is already on the list', icon: CupertinoIcons.info_circle_fill, color: AppColors.blue);
        return;
      }
      setState(() => _lines.add((item, TextEditingController())));
      _code.clear();
    } on ApiException catch (e) {
      if (mounted) Toast.error(context, e);
    }
  }

  Future<void> _save() async {
    final rows = _lines.where((l) => l.$2.text.trim().isNotEmpty).toList();
    if (_branch == null || rows.isEmpty) {
      Toast.error(context, 'Add at least one counted item.');
      return;
    }
    setState(() => _busy = true);
    final r = await guard(context, () => Repo.stockCount({
          'branch_id': _branch!.i('id'),
          'reason': _reason.text.trim().isEmpty ? 'Stock count' : _reason.text.trim(),
          'lines': [for (final l in rows) {'item': l.$1.s('id'), 'counted_quantity': Fmt.numOrNull(l.$2.text) ?? 0}],
        }));
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == null) return;
    final changed = r.l('differences').where((d) => Fmt.toNum(d['change']) != 0).length;
    await Dialogs.alert(context, r.s('number'),
        '${changed == 0 ? 'Everything matched.' : '${Fmt.plural(changed, 'difference')} recorded.'}\nStatus: ${Fmt.words(r.s('status'))}.');
    if (mounted) Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) {
    final branches = Session.to.branches;
    return SheetPage(
      title: 'Count Stock',
      actionLabel: 'Post',
      busy: _busy,
      onAction: _save,
      child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        const SizedBox(height: 16),
        Section(children: [
          if (branches.length > 1)
            PickerRow(
              label: 'Branch',
              value: _branch?.s('name'),
              onTap: () async {
                final b = await Dialogs.choose<Json>(context, title: 'Branch', items: branches, label: (b) => b.s('name'));
                if (b != null) setState(() => _branch = b);
              },
            ),
          FieldRow(label: 'Reason', controller: _reason),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: CupertinoSearchTextField(
            controller: _code,
            placeholder: 'Scan or type item code / barcode',
            prefixIcon: const Icon(CupertinoIcons.barcode_viewfinder),
            onSubmitted: _add,
          ),
        ),
        Section(
          header: _lines.isEmpty ? null : 'Counted',
          footer: _lines.isEmpty ? 'Scan each item and type how many you counted.' : null,
          children: [
            for (final l in _lines)
              FieldRow(
                label: l.$1.s('name'),
                controller: l.$2,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: decimalInput,
                placeholder: '${l.$1.s('unit')} (now ${Fmt.qty(l.$1['on_hand'])})',
                autofocus: l == _lines.last,
              ),
          ],
        ),
      ]),
    );
  }
}
