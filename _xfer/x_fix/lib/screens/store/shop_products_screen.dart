import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../services/photos.dart';
import '../../widgets/async.dart';
import '../../widgets/ui.dart';
import 'online_order_screen.dart' show ImageViewer;

/// What the online shop shows: take product photos on the phone, set prices and sale prices,
/// show or hide items. Sizes and colours themselves are added on the web.
class ShopProductsScreen extends StatefulWidget {
  const ShopProductsScreen({super.key});

  @override
  State<ShopProductsScreen> createState() => _ShopProductsScreenState();
}

class _ShopProductsScreenState extends State<ShopProductsScreen> {
  String _show = 'all';

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      title: 'Shop Products',
      previousPageTitle: 'Back',
      filterKey: _show,
      searchPlaceholder: 'Name, code or SKU',
      fetch: (page, q) => Repo.shopProducts(q: q, show: _show, page: page),
      header: Segments<String>(
        value: _show,
        items: const {'all': 'All', 'shop': 'In shop', 'hidden': 'Hidden', 'no_pictures': 'No photo'},
        onChanged: (v) => setState(() => _show = v),
      ),
      empty: EmptyState(
        icon: CupertinoIcons.photo_on_rectangle,
        title: _show == 'no_pictures' ? 'Every product has a photo' : 'No products',
        message: _show == 'all' ? 'Ready-made products are added on the web, in Catalogue.' : null,
      ),
      itemBuilder: (context, p, refresh) {
        final min = p.dn('price_min');
        final max = p.dn('price_max');
        final stock = p.has('stock_total') ? p.i('stock_total') : null;
        return Cell(
          leading: Picture(p.so('image_url'), width: 40, height: 40, radius: 8, icon: CupertinoIcons.camera),
          title: p.s('name'),
          subtitle: [
            if (min != null) (min == max ? Fmt.money(min) : '${Fmt.money(min)} – ${Fmt.money(max)}'),
            if (stock != null) '$stock in stock',
            if (p.i('images_count') == 0 && p.so('image_url') == null) 'no photo',
          ].join(' · '),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (p.b('on_sale')) ...[const Pill('Sale', color: AppColors.red), const SizedBox(width: 4)],
            if (!p.b('show_in_catalogue')) ...[const Pill('Hidden'), const SizedBox(width: 4)],
            const CupertinoListTileChevron(),
          ]),
          onTap: () async {
            await push(context, ShopProductScreen(id: p.s('id'), name: p.s('name')));
            refresh();
          },
        );
      },
    );
  }
}

class ShopProductScreen extends StatefulWidget {
  const ShopProductScreen({super.key, required this.id, this.name});
  final String id;
  final String? name;

  @override
  State<ShopProductScreen> createState() => _ShopProductScreenState();
}

class _ShopProductScreenState extends State<ShopProductScreen> {
  Json? _p;
  Object? _error;
  bool _uploading = false;
  bool _saving = false;
  final _price = <int, TextEditingController>{};
  final _was = <int, TextEditingController>{};
  final _cost = <int, TextEditingController>{};
  final _active = <int, bool>{};
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._price.values, ..._was.values, ..._cost.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _set(await Repo.shopProduct(widget.id));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _set(Json p) {
    if (!mounted) return;
    String n(dynamic v) => v == null ? '' : Fmt.qty(v, max: 2);
    for (final v in p.l('variants')) {
      final id = v.i('id');
      (_price[id] ??= TextEditingController()).text = n(v['price']);
      (_was[id] ??= TextEditingController()).text = n(v['compare_at_price']);
      (_cost[id] ??= TextEditingController()).text = n(v['cost_price']);
      _active[id] = v.b('is_active', true);
    }
    setState(() {
      _p = p;
      _error = null;
      _dirty = false;
    });
  }

  /// Small changes (switches, badge, pictures) save at once.
  Future<void> _quick(Future<Json> Function() call, [String? done]) async {
    final r = await guard(context, call);
    if (r != null) {
      _set(r);
      if (done != null && mounted) Toast.show(context, done);
    }
  }

  Future<void> _addPhotos() async {
    final p = _p!;
    final room = p.i('max_images', 12) - p.l('images').length;
    if (room <= 0) {
      Toast.error(context, 'Up to ${p.i('max_images', 12)} photos. Remove one first.');
      return;
    }
    final paths = await Photos.several(context, max: room);
    if (paths.isEmpty || !mounted) return;
    setState(() => _uploading = true);
    try {
      _set(await Repo.addShopImages(widget.id, paths));
      if (mounted) Toast.show(context, paths.length == 1 ? 'Photo added' : '${paths.length} photos added');
    } on ApiException catch (e) {
      if (mounted) Toast.error(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _photoActions(Json img) async {
    final choice = await Dialogs.actions<String>(context, actions: [
      const SheetAction('view', 'View'),
      if (!img.b('is_cover')) const SheetAction('cover', 'Make Main Photo'),
      const SheetAction('delete', 'Remove Photo', destructive: true),
    ]);
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'view':
        present(context, ImageViewer(url: img.s('url'), title: _p!.s('name')));
      case 'cover':
        _quick(() => Repo.coverShopImage(widget.id, img.i('id')), 'Main photo changed');
      case 'delete': {
        final ok = await Dialogs.confirm(context, title: 'Remove this photo?', message: 'It disappears from the shop.', confirm: 'Remove', destructive: true);
        if (ok && mounted) _quick(() => Repo.deleteShopImage(widget.id, img.i('id')), 'Photo removed');
      }
    }
  }

  Future<void> _savePrices() async {
    final p = _p!;
    final canCost = p.b('can_see_cost');
    final rows = <Json>[];
    for (final v in p.l('variants')) {
      final id = v.i('id');
      final price = Fmt.numOrNull(_price[id]!.text);
      if (price == null) {
        Toast.error(context, 'Every size needs a price.');
        return;
      }
      final was = Fmt.numOrNull(_was[id]!.text);
      if (was != null && was > 0 && was <= price) {
        Toast.error(context, '${v.s('label')}: the “was” price must be higher than the price.');
        return;
      }
      rows.add({
        'id': id,
        'price': price,
        'compare_at_price': was == null || was <= 0 ? null : was,
        if (canCost) 'cost_price': Fmt.numOrNull(_cost[id]!.text),
        'is_active': _active[id] ?? true,
      });
    }
    setState(() => _saving = true);
    final r = await guard(context, () => Repo.updateShopProduct(widget.id, {'variants': rows}));
    if (!mounted) return;
    setState(() => _saving = false);
    if (r != null) {
      HapticFeedback.mediumImpact();
      _set(r);
      Toast.show(context, 'Prices saved — the shop shows them now');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return DetailPage(
        title: widget.name ?? 'Product',
        previousPageTitle: 'Back',
        child: _error != null ? ErrorView(error: _error!, onRetry: _load) : const Loading(),
      );
    }
    final manage = p.b('can_manage');
    final canCost = p.b('can_see_cost');
    final images = p.l('images');
    final money = const TextInputType.numberWithOptions(decimal: true);
    return DetailPage(
      title: p.s('name'),
      previousPageTitle: 'Back',
      trailing: p.so('shop_url') == null
          ? null
          : CupertinoButton(
              padding: EdgeInsets.zero,
              child: const Icon(CupertinoIcons.share),
              onPressed: () => SharePlus.instance.share(ShareParams(text: '${p.s('name')} — ${p.s('shop_url')}')),
            ),
      bottom: manage && _dirty ? PrimaryButton('Save Prices', busy: _saving, onPressed: _savePrices) : null,
      child: CustomScrollView(slivers: [
        CupertinoSliverRefreshControl(onRefresh: _load),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
            child: SizedBox(
              height: 170,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final img in images)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Pressable(
                        onTap: () => manage ? _photoActions(img) : present(context, ImageViewer(url: img.s('url'), title: p.s('name'))),
                        child: Stack(children: [
                          Picture(img.s('url'), width: 128, height: 170, radius: 12),
                          if (img.b('is_cover'))
                            Positioned(left: 6, top: 6, child: Pill('Main', color: AppColors.tint, filled: true)),
                        ]),
                      ),
                    ),
                  if (manage)
                    Pressable(
                      onTap: _uploading ? () {} : _addPhotos,
                      child: Container(
                        width: 128,
                        height: 170,
                        decoration: BoxDecoration(
                          color: CupertinoDynamicColor.resolve(AppColors.card, context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: CupertinoDynamicColor.resolve(AppColors.separator, context)),
                        ),
                        child: _uploading
                            ? const Loading(label: 'Uploading…')
                            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(CupertinoIcons.camera_fill, size: 30, color: CupertinoDynamicColor.resolve(AppColors.tint, context)),
                                const SizedBox(height: 6),
                                Text(images.isEmpty ? 'Add photos' : 'Add more', style: T.footnote(context, color: AppColors.tint, w: FontWeight.w600)),
                              ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (manage)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('Tap a photo to make it the main one or remove it. ${images.length}/${p.i('max_images', 12)} photos.', style: T.footnote(context)),
            ),
          ),
        SliverToBoxAdapter(
          child: Section(header: 'In the shop', children: [
            SwitchRow(
              title: 'Show in the shop',
              value: p.b('show_in_catalogue'),
              onChanged: manage ? (v) => _quick(() => Repo.updateShopProduct(widget.id, {'show_in_catalogue': v}), v ? 'Now in the shop' : 'Hidden from the shop') : null,
            ),
            SwitchRow(
              title: 'Featured on the home page',
              value: p.b('is_featured'),
              onChanged: manage ? (v) => _quick(() => Repo.updateShopProduct(widget.id, {'is_featured': v})) : null,
            ),
            PickerRow(
              label: 'Badge',
              value: p.so('badge') ?? 'None',
              onTap: () async {
                if (!manage) return;
                final b = await Dialogs.actions<String>(context, title: 'Badge on the picture', actions: const [
                  SheetAction('', 'None'),
                  SheetAction('New', 'New'),
                  SheetAction('Hot', 'Hot'),
                  SheetAction('Limited', 'Limited'),
                  SheetAction('Bestseller', 'Bestseller'),
                ]);
                if (b != null) _quick(() => Repo.updateShopProduct(widget.id, {'badge': b.isEmpty ? null : b}));
              },
            ),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(
            header: 'Prices',
            footer: '“Was” shows the price crossed out (on sale). Leave it empty for no sale.${canCost ? ' Cost is only visible to people who can see costing.' : ''}',
            children: [
              for (final v in p.l('variants'))
                _VariantPrices(
                  v: v,
                  price: _price[v.i('id')]!,
                  was: _was[v.i('id')]!,
                  cost: canCost ? _cost[v.i('id')] : null,
                  active: _active[v.i('id')] ?? true,
                  enabled: manage,
                  keyboard: money,
                  onChanged: () => setState(() => _dirty = true),
                  onActive: (b) => setState(() {
                    _active[v.i('id')] = b;
                    _dirty = true;
                  }),
                ),
            ],
          ),
        ),
        if (p.so('description') != null)
          SliverToBoxAdapter(child: Section(header: 'Description', children: [Cell(title: p.s('description'), maxLines: 8)])),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
      ]),
    );
  }
}

class _VariantPrices extends StatelessWidget {
  const _VariantPrices({
    required this.v,
    required this.price,
    required this.was,
    required this.cost,
    required this.active,
    required this.enabled,
    required this.keyboard,
    required this.onChanged,
    required this.onActive,
  });
  final Json v;
  final TextEditingController price;
  final TextEditingController was;
  final TextEditingController? cost;
  final bool active;
  final bool enabled;
  final TextInputType keyboard;
  final VoidCallback onChanged;
  final ValueChanged<bool> onActive;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, TextEditingController c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: T.caption(context)),
            const SizedBox(height: 4),
            CupertinoTextField(
              controller: c,
              enabled: enabled,
              keyboardType: keyboard,
              inputFormatters: decimalInput,
              placeholder: label == 'Was' ? 'No sale' : null,
              prefix: Padding(padding: const EdgeInsets.only(left: 8), child: Text(Fmt.symbol, style: T.subhead(context))),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              style: T.callout(context),
              onChanged: (_) => onChanged(),
            ),
          ]),
        );
    final stock = v.has('stock') ? v.i('stock') : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(v.s('label'), style: T.headline(context, color: active ? AppColors.label : AppColors.tertiary))),
          if (stock != null) Text(stock <= 0 ? 'Sold out' : '$stock in stock', style: T.caption(context, color: stock <= 0 ? AppColors.red : AppColors.secondary)),
          const SizedBox(width: 8),
          CupertinoSwitch(value: active, activeTrackColor: CupertinoColors.systemGreen, onChanged: enabled ? onActive : null),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          box('Price', price),
          const SizedBox(width: 8),
          box('Was', was),
          if (cost != null) ...[const SizedBox(width: 8), box('Cost', cost!)],
        ]),
      ]),
    );
  }
}
