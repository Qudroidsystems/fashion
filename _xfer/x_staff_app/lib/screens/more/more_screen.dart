import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/storage.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/ui.dart';
import '../auth/house_picker_screen.dart';
import '../catalogue/catalogue_screen.dart';
import '../inventory/stock_screen.dart';
import '../orders/quotations_screen.dart';
import '../pos/till_screen.dart';
import '../production/fittings_screen.dart';
import '../projects/projects_screen.dart';
import '../reports/reports_screen.dart';
import '../store/online_orders_screen.dart';
import '../store/shop_products_screen.dart';
import 'notifications_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    return LargeTitlePage(
      title: 'More',
      slivers: [
        SliverToBoxAdapter(
          child: Section(children: [
            Cell(
              leading: Avatar(s.userName, size: 52, imageUrl: s.user.value.so('avatar_url')),
              title: s.userName,
              subtitle: [s.houseName, if (s.roles.isNotEmpty) s.roles.join(', ')].join(' · '),
              onTap: () => push(context, const AccountScreen()),
            ),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(children: [
            Obx(() => Cell(
                  icon: CupertinoIcons.bell_fill,
                  iconColor: AppColors.red,
                  title: 'Notifications',
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (s.unread.value > 0) Pill('${s.unread.value}', color: AppColors.red, filled: true),
                    const CupertinoListTileChevron(),
                  ]),
                  onTap: () => push(context, const NotificationsScreen()),
                )),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(header: 'Sell', children: [
            if (s.can('View online orders'))
              Obx(() => Cell(
                    icon: CupertinoIcons.globe,
                    iconColor: AppColors.pink,
                    title: 'Online orders',
                    subtitle: 'Shop website and WhatsApp orders',
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (s.onlineAlerts.value > 0) Pill('${s.onlineAlerts.value}', color: AppColors.red, filled: true),
                      const CupertinoListTileChevron(),
                    ]),
                    onTap: () => push(context, const OnlineOrdersScreen()),
                  )),
            if (s.can('Manage store products'))
              Cell(icon: CupertinoIcons.photo_on_rectangle, iconColor: AppColors.orange, title: 'Shop products', subtitle: 'Photos and prices on the shop', onTap: () => push(context, const ShopProductsScreen())),
            if (s.can('Use POS')) Cell(icon: CupertinoIcons.cart_fill, iconColor: AppColors.green, title: 'Till', subtitle: 'Sell ready-made items, take deposits', onTap: () => present(context, const TillScreen())),
            if (s.can('Manage quotation')) Cell(icon: CupertinoIcons.doc_plaintext, iconColor: AppColors.blue, title: 'Quotations', onTap: () => push(context, const QuotationsScreen())),
            if (s.canAny(['View style', 'View product'])) Cell(icon: CupertinoIcons.book_fill, iconColor: AppColors.indigoSys, title: 'Catalogue', onTap: () => push(context, const CatalogueScreen())),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(header: 'Run the house', children: [
            if (s.can('Manage fitting')) Cell(icon: CupertinoIcons.calendar, iconColor: AppColors.orange, title: 'Fittings', onTap: () => push(context, const FittingsScreen())),
            if (s.can('View project')) Cell(icon: CupertinoIcons.sparkles, iconColor: AppColors.pink, title: 'Weddings & projects', onTap: () => push(context, const ProjectsScreen())),
            if (s.can('View inventory')) Cell(icon: CupertinoIcons.cube_box_fill, iconColor: AppColors.teal, title: 'Stock', onTap: () => push(context, const StockScreen())),
            if (s.can('View reports')) Cell(icon: CupertinoIcons.chart_bar_square_fill, iconColor: AppColors.purple, title: 'Reports', onTap: () => push(context, const ReportsScreen())),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(children: [
            if (s.houses.length > 1)
              Cell(icon: CupertinoIcons.arrow_2_squarepath, iconColor: AppColors.grey, title: 'Switch house', value: s.houseName, onTap: () => present(context, const HousePickerScreen(modal: true))),
            Cell(icon: CupertinoIcons.info_circle_fill, iconColor: AppColors.grey, title: 'About', onTap: () => push(context, const AboutScreen())),
          ]),
        ),
        SliverToBoxAdapter(
          child: Section(children: [
            Cell(
              title: 'Sign Out',
              destructive: true,
              onTap: () async {
                final ok = await Dialogs.confirm(context, title: 'Sign out?', message: 'You can sign in again any time.', confirm: 'Sign Out', destructive: true);
                if (ok) s.signOut();
              },
            ),
          ]),
        ),
      ],
    );
  }
}

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    final u = s.user.value;
    return DetailPage(
      title: 'Account',
      child: ListView(children: [
        const SizedBox(height: 20),
        Center(child: Avatar(s.userName, size: 84, imageUrl: u.so('avatar_url'))),
        const SizedBox(height: 10),
        Text(s.userName, style: T.title2(context), textAlign: TextAlign.center),
        Text(u.s('email'), style: T.subhead(context), textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Section(children: [
          if (u.so('phone_number') != null) Cell(title: 'Phone', value: u.s('phone_number')),
          Cell(title: 'House', value: s.houseName),
          if (s.roles.isNotEmpty) Cell(title: 'Role', value: s.roles.join(', ')),
          if (s.house.value.m('membership').so('job_title') != null) Cell(title: 'Job title', value: s.house.value.m('membership').s('job_title')),
        ]),
        Section(header: 'Preferences', children: [
          PickerRow(
            label: 'Measure in',
            value: s.measureUnit == 'cm' ? 'Centimetres' : 'Inches',
            onTap: () async {
              final u = await Dialogs.actions<String>(context, actions: const [SheetAction('in', 'Inches'), SheetAction('cm', 'Centimetres')]);
              if (u != null) {
                Store.measureUnit = u;
                s.house.refresh();
              }
            },
          ),
        ]),
        Section(children: [
          Cell(icon: CupertinoIcons.lock_fill, iconColor: AppColors.grey, title: 'Change password', onTap: () => present(context, const ChangePasswordScreen())),
        ]),
      ]),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();

  @override
  void dispose() {
    for (final c in [_current, _next, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _busy = false;
  Map<String, List<String>> _errors = {};

  Future<void> _save() async {
    if (_next.text.length < 8) {
      setState(() => _errors = {'password': ['Use at least 8 characters.']});
      return;
    }
    if (_next.text != _again.text) {
      setState(() => _errors = {'password_confirmation': ['The two new passwords don’t match.']});
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      await Api.I.post('/auth/password', body: {'current_password': _current.text, 'password': _next.text, 'password_confirmation': _again.text});
      if (!mounted) return;
      Toast.show(context, 'Password changed. Other devices were signed out.');
      Navigator.pop(context);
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
    return SheetPage(
      title: 'Change Password',
      actionLabel: 'Save',
      busy: _busy,
      onAction: _save,
      child: ListView(children: [
        const SizedBox(height: 16),
        Section(children: [
          FieldRow(label: 'Current', controller: _current, obscure: true, autofocus: true, error: _errors['current_password']?.first, capitalization: TextCapitalization.none),
        ]),
        Section(footer: 'At least 8 characters. Signing in elsewhere will need the new password.', children: [
          FieldRow(label: 'New', controller: _next, obscure: true, error: _errors['password']?.first, capitalization: TextCapitalization.none),
          FieldRow(label: 'Again', controller: _again, obscure: true, error: _errors['password_confirmation']?.first, capitalization: TextCapitalization.none),
        ]),
      ]),
    );
  }
}

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  @override
  Widget build(BuildContext context) {
    final host = (Uri.tryParse(Api.baseUrl)?.host ?? '').toLowerCase();
    return DetailPage(
      title: 'About',
      child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snap) => ListView(children: [
          const SizedBox(height: 32),
          const Center(child: BrandMark(size: 72)),
          const SizedBox(height: 12),
          Text(AppConfig.appName, style: T.title2(context), textAlign: TextAlign.center),
          Text(snap.hasData ? 'Version ${snap.data!.version} (${snap.data!.buildNumber})' : '', style: T.subhead(context), textAlign: TextAlign.center),
          const SizedBox(height: 24),
          Section(children: [
            Cell(title: 'Server', value: Api.baseUrl.replaceFirst(RegExp(r'^https?://'), '')),
            Cell(title: 'House', value: Session.to.houseName),
          ]),
          if (kDebugMode && AppConfig.checkCertsInDebug && host.isNotEmpty)
            Section(
              header: 'Testing (debug build only)',
              footer: 'Accept $host\'s certificate even if it can\'t be verified, e.g. XAMPP with a self-signed certificate. '
                  'Release builds always check certificates and ignore this.',
              children: [
                SwitchRow(
                  title: 'Trust this server\'s certificate',
                  value: Store.trustedCertHost == host,
                  onChanged: (v) => setState(() => Store.trustedCertHost = v ? host : null),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
            child: Text('Interface font on Android: Inter, by Rasmus Andersson, under the SIL Open Font Licence.', style: T.footnote(context), textAlign: TextAlign.center),
          ),
        ]),
      ),
    );
  }
}
