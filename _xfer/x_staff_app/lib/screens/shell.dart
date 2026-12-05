import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/session.dart';
import '../core/theme.dart';
import '../data/json.dart';
import '../data/repository.dart';
import '../widgets/drawer.dart';
import '../widgets/motion.dart';
import '../widgets/ui.dart';
import 'appointments/appointments_screens.dart';
import 'attendance/attendance_screens.dart';
import 'auth/house_picker_screen.dart';
import 'catalogue/catalogue_screen.dart';
import 'customers/customers_screen.dart';
import 'home/today_screen.dart';
import 'inventory/stock_screen.dart';
import 'materials/materials_screens.dart';
import 'more/more_screen.dart';
import 'more/notifications_screen.dart';
import 'orders/orders_screen.dart';
import 'orders/quotations_screen.dart';
import 'pos/till_screen.dart';
import 'production/fittings_screen.dart';
import 'production/workroom_screen.dart';
import 'projects/projects_screen.dart';
import 'reports/reports_screen.dart';
import 'store/online_orders_screen.dart';
import 'store/shop_products_screen.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.activeIcon, this.builder);
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final WidgetBuilder builder;
}

/// Four tabs for daily work; everything else lives in the side menu (avatar, top-left, or
/// swipe in from the left edge). The app slides and shrinks aside to reveal it, as in iOS apps.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _controller = CupertinoTabController();
  final _navKeys = <int, GlobalKey<NavigatorState>>{};
  final _observers = <int, _DepthObserver>{};
  late final _menu = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// Keeps the notification and online-order badges fresh while the app is open, so a new
  /// WhatsApp or shop order shows without pulling to refresh.
  Timer? _poll;
  static const _pollEvery = Duration(minutes: 2);
  late final _curve = CurvedAnimation(parent: _menu, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
  Json? _today;
  int _opens = 0;

  List<_Tab> _tabs(Session s) {
    final t = [
      _Tab('Today', CupertinoIcons.square_grid_2x2, CupertinoIcons.square_grid_2x2_fill, (_) => const TodayScreen()),
      if (s.can('View customer')) _Tab('Customers', CupertinoIcons.person_2, CupertinoIcons.person_2_fill, (_) => const CustomersScreen()),
      if (s.can('View order')) _Tab('Orders', CupertinoIcons.bag, CupertinoIcons.bag_fill, (_) => const OrdersScreen()),
      if (s.can('View production')) _Tab('Workroom', CupertinoIcons.scissors, CupertinoIcons.scissors_alt, (_) => const WorkroomScreen()),
    ];
    // The tab bar needs two tabs; people with few permissions get their attendance as the second.
    if (t.length < 2) t.add(_Tab('Attendance', CupertinoIcons.qrcode, CupertinoIcons.qrcode_viewfinder, (_) => const MyAttendanceScreen()));
    return t;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(_pollEvery, (_) => Session.to.refreshUnread());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Session.to.refreshUnread();
      _poll?.cancel();
      _poll = Timer.periodic(_pollEvery, (_) => Session.to.refreshUnread());
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel();   // no polling in the background
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _menu.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool get _open => _menu.value > 0.01;

  void _openMenu() {
    HapticFeedback.lightImpact();
    setState(() => _opens++);
    _menu.forward();
    _loadToday();
    Session.to.refreshUnread();
  }

  /// The person's attendance today, shown at the top of the menu (quietly skipped if unavailable).
  void _loadToday() => Repo.myAttendance(days: 1).then((d) {
        if (mounted) setState(() => _today = d.m('today'));
      }, onError: (_) {});

  void _closeMenu() => _menu.reverse();

  NavigatorState? get _tabNav => _navKeys[_controller.index]?.currentState;

  /// Close the menu, then open [page] in the current tab (or over everything when [modal]).
  void _go(Widget page, {bool modal = false}) {
    _closeMenu();
    Future.delayed(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      if (modal) {
        Navigator.of(context, rootNavigator: true).push(CupertinoPageRoute(fullscreenDialog: true, builder: (_) => page));
      } else {
        _tabNav?.push(CupertinoPageRoute(builder: (_) => page));
      }
    });
  }

  double _width(BuildContext context) => math.min(MediaQuery.sizeOf(context).width * 0.8, 320);

  void _drag(DragUpdateDetails d, double w, bool rtl) => _menu.value += (rtl ? -1 : 1) * d.primaryDelta! / w;

  /// Settles the menu open or closed after a drag; returns true when it opens.
  bool _release(DragEndDetails d, bool rtl) {
    final v = (rtl ? -1 : 1) * (d.primaryVelocity ?? 0);
    final open = v > 400 || (v > -400 && _menu.value > 0.5);
    if (open) {
      if (_menu.value < 1) HapticFeedback.lightImpact();
      _menu.fling(velocity: math.max(1, v / 1000));
    } else {
      _menu.fling(velocity: math.min(-1, v / 1000));
    }
    return open;
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    final tabs = _tabs(s);
    final w = _width(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final atRoot = !(_tabNav?.canPop() ?? false);

    final app = CupertinoTabScaffold(
      controller: _controller,
      tabBar: CupertinoTabBar(
        activeColor: AppColors.tint,
        onTap: (i) {
          HapticFeedback.selectionClick();
          // Tapping the current tab again returns to its first screen, as on iOS.
          if (i == _controller.index) _navKeys[i]?.currentState?.popUntil((r) => r.isFirst);
          setState(() {});
        },
        items: [for (final t in tabs) BottomNavigationBarItem(icon: Icon(t.icon), activeIcon: Icon(t.activeIcon), label: t.label)],
      ),
      tabBuilder: (context, i) {
        final key = _navKeys.putIfAbsent(i, () => GlobalKey<NavigatorState>());
        final obs = _observers.putIfAbsent(i, () => _DepthObserver(() {
              if (mounted) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);
            }));
        return CupertinoTabView(navigatorKey: key, navigatorObservers: [obs], builder: tabs[i].builder);
      },
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_open) {
          _closeMenu();
        } else if (_tabNav?.canPop() ?? false) {
          _tabNav!.pop();
        } else {
          SystemNavigator.pop();
        }
      },
      child: AppDrawerScope(
        open: _openMenu,
        child: ColoredBox(
          color: CupertinoDynamicColor.resolve(AppColors.bg, context),
          child: Stack(children: [
            // The menu, revealed underneath with a gentle parallax.
            AnimatedBuilder(
              animation: _curve,
              builder: (context, child) => Offstage(
                offstage: _curve.value == 0,
                child: Opacity(
                  opacity: (_curve.value * 1.4).clamp(0.0, 1.0),
                  child: Transform.translate(offset: Offset((rtl ? 1 : -1) * 48 * (1 - _curve.value), 0), child: child),
                ),
              ),
              child: Align(
                alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
                child: SizedBox(
                  width: w,
                  child: _MenuPanel(key: ValueKey(_opens), today: _today, onScanned: _loadToday, go: _go, close: _closeMenu),
                ),
              ),
            ),
            // The app, which slides and shrinks to the side. The tree stays the same shape while it
            // moves, so the tabs keep their screens and scroll positions.
            AnimatedBuilder(
              animation: _curve,
              child: app,
              builder: (context, child) {
                final t = _curve.value;
                final dx = (rtl ? -1 : 1) * w * t;
                return Transform(
                  alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
                  transform: Matrix4.translationValues(dx, 0, 0)..multiply(Matrix4.diagonal3Values(1 - 0.1 * t, 1 - 0.1 * t, 1)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(32 * t),
                      boxShadow: t == 0 ? null : [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.18 * t), blurRadius: 40, offset: const Offset(-6, 0))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(32 * t),
                      clipBehavior: t == 0 ? Clip.none : Clip.antiAlias,
                      child: Stack(children: [
                        IgnorePointer(ignoring: t > 0, child: child),
                        // Tap or drag the app back to close.
                        Positioned.fill(
                          child: IgnorePointer(
                            ignoring: t == 0,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _closeMenu,
                              onHorizontalDragUpdate: (d) => _drag(d, w, rtl),
                              onHorizontalDragEnd: (d) => _release(d, rtl),
                              child: ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.06 * t)),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
            // Swipe in from the edge on a tab's first screen (inside a stack, the edge swipe goes back).
            if (atRoot)
              Positioned(
                left: rtl ? null : 0,
                right: rtl ? 0 : null,
                top: 0,
                bottom: 0,
                width: 16,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: (_) => setState(() => _opens++),
                  onHorizontalDragUpdate: (d) => _drag(d, w, rtl),
                  onHorizontalDragEnd: (d) {
                    if (_release(d, rtl)) {
                      _loadToday();
                      Session.to.refreshUnread();
                    }
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.changed);
  final VoidCallback changed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => changed();
}

/* ================================ the menu ================================ */

class _MenuPanel extends StatelessWidget {
  const _MenuPanel({super.key, required this.today, required this.onScanned, required this.go, required this.close});
  final Json? today;
  final VoidCallback onScanned;
  final void Function(Widget page, {bool modal}) go;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    final s = Session.to;
    var i = 0;
    Widget a(Widget w) => Appear(delay: Motion.stagger(i++, stepMs: 22), offset: 8, child: w);

    final sell = <Widget>[
      if (s.can('View online orders'))
        Obx(() => DrawerItem(
              icon: CupertinoIcons.globe,
              color: AppColors.pink,
              label: 'Online orders',
              badge: s.onlineAlerts.value,
              onTap: () => go(const OnlineOrdersScreen()),
            )),
      if (s.can('Manage store products')) DrawerItem(icon: CupertinoIcons.photo_on_rectangle, color: AppColors.orange, label: 'Shop products', onTap: () => go(const ShopProductsScreen())),
      if (s.can('Use POS')) DrawerItem(icon: CupertinoIcons.cart_fill, color: AppColors.green, label: 'Till', onTap: () => go(const TillScreen(), modal: true)),
      if (s.can('Manage quotation')) DrawerItem(icon: CupertinoIcons.doc_plaintext, color: AppColors.blue, label: 'Quotations', onTap: () => go(const QuotationsScreen())),
      if (s.canAny(['View style', 'View product'])) DrawerItem(icon: CupertinoIcons.book_fill, color: AppColors.indigoSys, label: 'Catalogue', onTap: () => go(const CatalogueScreen())),
    ];
    final house = <Widget>[
      if (s.can('Manage appointment')) DrawerItem(icon: CupertinoIcons.calendar_today, color: AppColors.red, label: 'Appointments', onTap: () => go(const AppointmentsScreen())),
      if (s.can('Manage fitting')) DrawerItem(icon: CupertinoIcons.calendar, color: AppColors.orange, label: 'Fittings', onTap: () => go(const FittingsScreen())),
      if (s.can('View project')) DrawerItem(icon: CupertinoIcons.sparkles, color: AppColors.pink, label: 'Weddings & projects', onTap: () => go(const ProjectsScreen())),
      if (s.can('View customer materials')) DrawerItem(icon: CupertinoIcons.archivebox_fill, color: AppColors.marigold, label: 'Customer materials', onTap: () => go(const MaterialsScreen())),
      if (s.can('View inventory')) DrawerItem(icon: CupertinoIcons.cube_box_fill, color: AppColors.teal, label: 'Stock', onTap: () => go(const StockScreen())),
      if (s.can('View reports')) DrawerItem(icon: CupertinoIcons.chart_bar_square_fill, color: AppColors.purple, label: 'Reports', onTap: () => go(const ReportsScreen())),
      if (s.can('View attendance')) DrawerItem(icon: CupertinoIcons.person_3_fill, color: AppColors.green, label: 'Who’s in', onTap: () => go(const WhosInScreen())),
    ];

    return CupertinoPageScaffold(
      backgroundColor: AppColors.bg,
      child: SafeArea(
        right: false,
        child: ListView(padding: const EdgeInsets.only(top: 8, bottom: 24), physics: const BouncingScrollPhysics(), children: [
          a(GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => go(const AccountScreen()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 14),
              child: Row(children: [
                Avatar(s.userName, size: 52, imageUrl: s.user.value.so('avatar_url')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.userName, style: T.headline(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text([s.houseName, if (s.roles.isNotEmpty) s.roles.first].join(' · '), style: T.footnote(context), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                Icon(CupertinoIcons.chevron_right, size: 16, color: CupertinoDynamicColor.resolve(AppColors.tertiary, context)),
              ]),
            ),
          )),
          a(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: AnimatedSize(
              duration: Motion.normal,
              curve: Motion.curve,
              child: today == null
                  ? Panel(
                      padding: const EdgeInsets.all(12),
                      onTap: () async {
                        if (await scanAttendance(context) != null) onScanned();
                      },
                      child: Row(children: [
                        IconTile(CupertinoIcons.qrcode_viewfinder, color: AppColors.tint, size: 38),
                        const SizedBox(width: 12),
                        Expanded(child: Text('Scan attendance', style: T.headline(context))),
                      ]),
                    )
                  : AttendanceTodayCard(today: today!, compact: true, onScanned: onScanned),
            ),
          )),
          const SizedBox(height: 6),
          a(Obx(() => DrawerItem(
                icon: CupertinoIcons.bell_fill,
                color: AppColors.red,
                label: 'Notifications',
                badge: s.unread.value,
                onTap: () => go(const NotificationsScreen()),
              ))),
          a(DrawerItem(icon: CupertinoIcons.clock_fill, color: AppColors.blue, label: 'My attendance', onTap: () => go(const MyAttendanceScreen()))),
          if (sell.isNotEmpty) ...[a(const DrawerHeading('Sell')), for (final x in sell) a(x)],
          if (house.isNotEmpty) ...[a(const DrawerHeading('Run the house')), for (final x in house) a(x)],
          a(const DrawerHeading('You')),
          a(DrawerItem(icon: CupertinoIcons.person_crop_circle_fill, color: AppColors.grey, label: 'Account', onTap: () => go(const AccountScreen()))),
          if (s.houses.length > 1)
            a(DrawerItem(icon: CupertinoIcons.arrow_2_squarepath, color: AppColors.grey, label: 'Switch house', onTap: () => go(const HousePickerScreen(modal: true), modal: true))),
          a(DrawerItem(icon: CupertinoIcons.info_circle_fill, color: AppColors.grey, label: 'About', onTap: () => go(const AboutScreen()))),
          a(DrawerItem(
            icon: CupertinoIcons.square_arrow_left,
            color: AppColors.red,
            label: 'Sign out',
            onTap: () async {
              final ok = await Dialogs.confirm(context, title: 'Sign out?', message: 'You can sign in again any time.', confirm: 'Sign Out', destructive: true);
              if (ok) {
                close();
                s.signOut();
              }
            },
          )),
        ]),
      ),
    );
  }
}
