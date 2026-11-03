import 'dart:io' show Platform;

import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/storage.dart';
import '../core/theme.dart';
import '../data/json.dart';
import '../data/repository.dart';

enum SessionState { loading, signedOut, onboarding, chooseHouse, ready }

/// Who is signed in, which house they're working in, and what they may do there.
class Session extends GetxController {
  static Session get to => Get.find<Session>();

  final state = SessionState.loading.obs;
  final user = Rx<Json>({});
  final houses = <Json>[].obs;
  final house = Rx<Json>({});
  final roles = <String>[].obs;
  final permissions = <String>{}.obs;
  final mustChangePassword = false.obs;
  final unread = 0.obs;

  /// Online orders waiting for someone: to confirm + transfer receipts to check.
  final onlineAlerts = 0.obs;
  final onboardingOptions = Rx<Json>({});

  String get userName => user.value.s('name');
  String get houseName => house.value.s('name');
  String get houseId => house.value.s('public_id');
  bool get isOwner => house.value.m('membership').b('is_owner');
  List<Json> get branches => house.value.l('branches');
  String get measureUnit => Store.measureUnit ?? house.value.s('measurement_display_unit', 'in');

  bool can(String permission) => isOwner || permissions.contains(permission);
  bool canAny(Iterable<String> list) => list.any(can);

  @override
  void onInit() {
    super.onInit();
    Api.I.onUnauthorised = () {
      if (state.value != SessionState.signedOut) _signedOut();
    };
  }

  Future<void> boot() async {
    if (Store.token == null || !Api.hasServer) {
      state.value = SessionState.signedOut;
      return;
    }
    try {
      await _loadAccount();
    } on ApiException catch (e) {
      if (e.isUnauthorised) {
        _signedOut();
      } else if (house.value.isEmpty) {
        // Offline at launch: keep the token and let the person retry from sign-in.
        state.value = SessionState.signedOut;
      }
    }
  }

  Future<void> signIn(String login, String password) async {
    final device = '${AppConfig.appName} app · ${Platform.operatingSystem}';
    final data = await Repo.login(login, password, device);
    await Store.saveToken(data.s('token'));
    Store.lastLogin = login;
    mustChangePassword.value = data.b('must_change_password');
    final list = data.l('tenants').where((t) => t.b('usable', true)).toList();
    if (list.length == 1) Store.tenant = list.first.s('slug');
    await _loadAccount();
  }

  /// Sign in (or sign up) with Google. Returns false if the person closed Google's sheet.
  Future<bool> signInWithGoogle() async {
    final google = GoogleSignIn(
      scopes: const ['email', 'profile'],
      serverClientId: AppConfig.googleWebClientId,
      clientId: Platform.isIOS && AppConfig.googleIosClientId.isNotEmpty ? AppConfig.googleIosClientId : null,
    );
    try {
      await google.signOut(); // always show the account chooser
    } catch (_) {}
    final account = await google.signIn();
    if (account == null) return false;
    final idToken = (await account.authentication).idToken;
    if (idToken == null) {
      throw ApiException('Google didn’t return a sign-in token. Check the app’s Google set-up (Web client id).');
    }
    final data = await Repo.googleLogin(idToken, '${AppConfig.appName} app · ${Platform.operatingSystem}');
    await Store.saveToken(data.s('token'));
    Store.lastLogin = account.email;
    mustChangePassword.value = false;
    final list = data.l('tenants').where((t) => t.b('usable', true)).toList();
    if (list.length == 1) Store.tenant = list.first.s('slug');
    await _loadAccount();
    return true;
  }

  /// A new Google sign-up names their fashion house; it starts on the free trial.
  Future<void> createHouse(Json body) async {
    final r = await Repo.onboarding(body);
    Store.tenant = r.m('tenant').s('slug');
    await _loadAccount();
  }

  Future<void> _loadAccount() async {
    final me = await Repo.me();
    user.value = me.m('user');
    houses.assignAll(me.l('tenants'));
    final usable = houses.where((h) => h.b('usable', true)).toList();
    if (houses.isEmpty) {
      // Signed up but no fashion house yet: finish setting up (like the website's /welcome).
      try {
        final o = await Repo.onboardingOptions();
        if (o.b('needs_house') && o.b('can_create')) {
          onboardingOptions.value = o;
          state.value = SessionState.onboarding;
          return;
        }
      } catch (_) {}
      state.value = SessionState.chooseHouse;
      return;
    }

    final remembered = Store.tenant;
    final match = usable.firstWhereOrNull((h) => h.s('slug') == remembered || h.s('public_id') == remembered);
    if (match == null) {
      if (usable.length == 1) {
        Store.tenant = usable.first.s('slug');
      } else {
        Store.tenant = null;
        state.value = SessionState.chooseHouse;
        return;
      }
    }
    await _loadHouse();
  }

  Future<void> chooseHouse(Json h) async {
    Store.tenant = h.s('slug');
    state.value = SessionState.loading;
    try {
      await _loadHouse();
    } catch (_) {
      state.value = SessionState.chooseHouse;
      rethrow;
    }
  }

  Future<void> _loadHouse() async {
    final results = await Future.wait([Repo.me(), Repo.currentTenant()]);
    final me = results[0];
    house.value = results[1];
    roles.assignAll(me.strings('roles'));
    permissions
      ..clear()
      ..addAll(me.strings('permissions'));
    Fmt.currency = house.value.s('currency_code', 'NGN');
    AppColors.applyBrand(house.value.so('brand_color'));
    state.value = SessionState.ready;
    refreshUnread();
  }

  Future<void> refreshHouse() async {
    try {
      await _loadHouse();
    } catch (_) {}
  }

  Future<void> refreshUnread() async {
    refreshOnline();
    try {
      final body = await Api.I.get('/notifications', query: {'per_page': 1});
      unread.value = body.m('meta').i('unread');
    } catch (_) {
      unread.value = 0;
    }
  }

  /// Badge for Online orders (quietly 0 without the permission, the plan or an older server).
  Future<void> refreshOnline() async {
    if (!can('View online orders')) {
      onlineAlerts.value = 0;
      return;
    }
    try {
      final tabs = (await Repo.storeSummary()).l('tabs');
      int count(String k) => tabs.firstWhereOrNull((t) => t.s('value') == k)?.i('count') ?? 0;
      onlineAlerts.value = count('confirm') + count('payments');
    } catch (_) {
      onlineAlerts.value = 0;
    }
  }

  Future<void> signOut() async {
    try {
      await Repo.logout();
    } catch (_) {}
    _signedOut();
  }

  void _signedOut() {
    Store.clearSession();
    if (AppConfig.googleEnabled) {
      GoogleSignIn().signOut().catchError((_) => null);
    }
    user.value = {};
    house.value = {};
    houses.clear();
    permissions.clear();
    onlineAlerts.value = 0;
    roles.clear();
    state.value = SessionState.signedOut;
  }
}
