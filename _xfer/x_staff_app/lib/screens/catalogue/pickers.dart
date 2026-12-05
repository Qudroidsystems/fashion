import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/ui.dart';
import '../store/shop_products_screen.dart';

/// Choose a published style (for an order line or a project garment).
class StylePicker extends StatelessWidget {
  const StylePicker({super.key});

  static Future<Json?> pick(BuildContext context) => present<Json>(context, const StylePicker());

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      title: 'Styles',
      searchPlaceholder: 'Name or code',
      fetch: (page, q) async {
        final p = await Repo.styles(q: q, page: page);
        return PageOf(p.items.where((s) => s.b('published')).toList(), page: p.page, lastPage: p.lastPage, total: p.total);
      },
      trailing: CupertinoButton(padding: EdgeInsets.zero, child: const Text('Cancel'), onPressed: () => Navigator.pop(context)),
      empty: const EmptyState(icon: CupertinoIcons.scissors, title: 'No published styles', message: 'Publish a style on the website to order it.'),
      itemBuilder: (context, s, _) => StyleRow(s: s, onTap: () => Navigator.pop(context, s)),
    );
  }
}

class StyleRow extends StatelessWidget {
  const StyleRow({super.key, required this.s, this.onTap});
  final Json s;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Cell(
      leading: Picture(s.so('cover'), width: 48, height: 48, radius: 8, icon: CupertinoIcons.scissors),
      title: s.s('name'),
      subtitle: [
        s.s('code'),
        if (s.so('category') != null) s.s('category'),
        if (s.so('lead_time_days') != null) '${s.s('lead_time_days')} days',
        if (!s.b('published')) 'Draft',
      ].join(' · '),
      value: s.has('base_price') ? 'from ${Fmt.money(s['base_price'])}' : null,
      onTap: onTap,
    );
  }
}

/// Choose a ready-made product and then its size / colour. Returns (product, variant).
class ProductPicker extends StatelessWidget {
  const ProductPicker({super.key});

  static Future<(Json, Json)?> pick(BuildContext context) => present<(Json, Json)>(context, const ProductPicker());

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      title: 'Ready-made',
      searchPlaceholder: 'Name, SKU or barcode',
      fetch: (page, q) => Repo.products(q: q, page: page),
      trailing: CupertinoButton(padding: EdgeInsets.zero, child: const Text('Cancel'), onPressed: () => Navigator.pop(context)),
      itemBuilder: (context, p, _) => ProductRow(
        p: p,
        onTap: () async {
          final variants = p.l('variants').where((v) => v.b('is_active', true)).toList();
          if (variants.isEmpty) return;
          final v = variants.length == 1
              ? variants.first
              : await Dialogs.choose<Json>(context,
                  title: p.s('name'),
                  items: variants,
                  label: (v) => v.s('label', [v.so('size'), v.so('colour')].whereType<String>().join(' · ')),
                  subtitle: (v) => '${v.s('sku')} · ${Fmt.money(v['price'])}');
          if (v != null && context.mounted) Navigator.pop(context, (p, v));
        },
      ),
    );
  }
}

class ProductRow extends StatelessWidget {
  const ProductRow({super.key, required this.p, this.onTap});
  final Json p;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final variants = p.l('variants');
    final prices = variants.map((v) => v.d('price')).toList()..sort();
    return Cell(
      leading: Picture(p.so('image'), width: 48, height: 48, radius: 8, icon: CupertinoIcons.tag),
      title: p.s('name'),
      subtitle: [p.s('code'), if (p.so('category') != null) p.s('category'), Fmt.plural(variants.length, 'option')].join(' · '),
      value: prices.isEmpty ? null : (prices.first == prices.last ? Fmt.money(prices.first) : 'from ${Fmt.money(prices.first)}'),
      onTap: onTap,
    );
  }
}

/// Style detail (read-only in the app except pictures and publishing).
class StyleScreen extends StatelessWidget {
  const StyleScreen({super.key, required this.id, this.name});
  final String id;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      load: () => Repo.style(id),
      shell: (b) => DetailPage(title: name ?? 'Style', child: b),
      builder: (context, s, reload) {
        final v = s.m('version');
        final images = v.l('images');
        return DetailPage(
          title: s.s('name'),
          child: CustomScrollView(slivers: [
            CupertinoSliverRefreshControl(onRefresh: reload),
            if (images.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 320,
                  child: PageView(children: [
                    for (final i in images) Padding(padding: const EdgeInsets.all(16), child: Picture(i.s('url'), radius: 16)),
                  ]),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.s('name'), style: T.title1(context)),
                  const SizedBox(height: 4),
                  Text([s.s('code'), if (s.so('category') != null) s.s('category'), 'version ${v.s('version_no')}'].join(' · '), style: T.subhead(context)),
                  if (v.so('description') != null) ...[const SizedBox(height: 12), Text(v.s('description'), style: T.body(context))],
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Section(children: [
                if (v.has('base_price')) Cell(title: 'Starting price', value: Fmt.money(v['base_price'])),
                if (v.has('estimated_cost')) Cell(title: 'Estimated cost', value: Fmt.money(v['estimated_cost'])),
                if (v.so('lead_time_days') != null) Cell(title: 'Lead time', value: Fmt.plural(v.i('lead_time_days'), 'day')),
                if (v.m('fabric').has('quantity'))
                  Cell(title: 'Fabric', value: '${Fmt.qty(v.m('fabric')['quantity'])} ${v.m('fabric').s('unit')}', subtitle: v.m('fabric').so('notes')),
                Cell(title: 'Status', trailing: Pill(Fmt.words(v.s('status')), color: v.s('status') == 'published' ? AppColors.green : AppColors.grey)),
              ]),
            ),
            if (v.l('price_options').isNotEmpty)
              SliverToBoxAdapter(
                child: Section(header: 'Add-ons', children: [
                  for (final o in v.l('price_options')) Cell(title: o.s('label'), value: o.d('amount') > 0 ? '+${Fmt.money(o['amount'])}' : 'Included'),
                ]),
              ),
            if (v.l('templates').isNotEmpty)
              SliverToBoxAdapter(
                child: Section(header: 'Measurements needed', children: [
                  for (final t in v.l('templates')) Cell(title: t.s('name'), value: 'v${t.s('template_version_no')}'),
                ]),
              ),
            if (v.so('technical_notes') != null)
              SliverToBoxAdapter(child: Section(header: 'Workroom notes', children: [Cell(title: v.s('technical_notes'), maxLines: 20)])),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
          ]),
        );
      },
    );
  }
}

class ProductScreen extends StatelessWidget {
  const ProductScreen({super.key, required this.id, this.name});
  final String id;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return Async<Json>(
      load: () => Repo.product(id),
      shell: (b) => DetailPage(title: name ?? 'Product', child: b),
      builder: (context, p, reload) => DetailPage(
        title: p.s('name'),
        trailing: Session.to.can('Manage store products')
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                child: const Text('Shop'),
                onPressed: () async {
                  await push(context, ShopProductScreen(id: id, name: p.s('name')));
                  reload();
                },
              )
            : null,
        child: ListView(children: [
          if (p.so('image') != null) Padding(padding: const EdgeInsets.all(16), child: Picture(p.s('image'), height: 260, radius: 16)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.s('name'), style: T.title1(context)),
              Text([p.s('code'), if (p.so('category') != null) p.s('category')].join(' · '), style: T.subhead(context)),
              if (p.so('description') != null) ...[const SizedBox(height: 10), Text(p.s('description'), style: T.body(context))],
            ]),
          ),
          Section(header: 'Sizes & colours', children: [
            for (final v in p.l('variants'))
              Cell(
                title: v.s('label', [v.so('size'), v.so('colour')].whereType<String>().join(' · ')),
                subtitle: [v.s('sku'), if (v.so('barcode') != null) v.s('barcode'), if (v.has('cost_price')) 'cost ${Fmt.money(v['cost_price'])}'].join(' · '),
                value: Fmt.money(v['price']),
              ),
          ]),
        ]),
      ),
    );
  }
}
