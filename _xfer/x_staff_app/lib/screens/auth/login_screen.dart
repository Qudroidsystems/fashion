import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../controllers/session.dart';
import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/storage.dart';
import '../../core/theme.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _login = TextEditingController(text: Store.lastLogin ?? '');
  final _password = TextEditingController();

  @override
  void dispose() {
    for (final c in [_login, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  final _passwordFocus = FocusNode();
  bool _busy = false;
  bool _show = false;
  String? _error;

  bool get _needsServer => AppConfig.apiUrl.isEmpty && (Store.serverUrl ?? '').isEmpty;

  @override
  void initState() {
    super.initState();
    if (_needsServer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _setServer(first: true));
    }
  }

  Future<void> _submit() async {
    if (_login.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your e-mail, username or phone, and your password.');
      return;
    }
    if (!Api.hasServer) {
      await _setServer();
      if (!Api.hasServer) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Session.to.signIn(_login.text.trim(), _password.text);
      HapticFeedback.mediumImpact();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.field('login') ?? e.message);
      HapticFeedback.heavyImpact();
      if (e.code == 'certificate' && kDebugMode && AppConfig.checkCertsInDebug && mounted) {
        setState(() => _busy = false);
        if (await _offerTrust()) {
          await _submit();
          return;
        }
      }
    } catch (e) {
      // Anything unexpected (secure storage, a malformed answer): say so instead of a spinner that stops.
      if (mounted) setState(() => _error = 'Couldn’t sign in: ${e.toString().split('\n').first}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Debug builds: let the tester trust this one server's certificate (remembered on this phone).
  Future<bool> _offerTrust() async {
    final host = Uri.tryParse(Api.baseUrl)?.host ?? '';
    if (host.isEmpty || Store.trustedCertHost == host.toLowerCase()) return false;
    final ok = await Dialogs.confirm(context,
        title: 'Trust $host for testing?',
        message: 'Its certificate can\'t be verified. In this test build you can trust it anyway; only $host is affected, '
            'and release builds always check certificates. You can switch this off in More › About.',
        confirm: 'Trust');
    if (!ok) return false;
    Store.trustedCertHost = host;
    if (mounted) setState(() => _error = null);
    return true;
  }

  bool _googleBusy = false;

  Future<void> _google() async {
    if (!Api.hasServer) {
      await _setServer();
      if (!Api.hasServer) return;
    }
    setState(() {
      _busy = true;
      _googleBusy = true;
      _error = null;
    });
    try {
      await Session.to.signInWithGoogle();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.field('id_token') ?? e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Google sign-in didn’t work on this phone. ${e.toString().split('\n').first}');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _googleBusy = false;
        });
      }
    }
  }

  Future<void> _setServer({bool first = false}) async {
    final v = await Dialogs.prompt(
      context,
      title: 'Server address',
      message: first ? 'Enter your fashion house platform\'s address to get started.' : 'The address of your fashion house platform.',
      placeholder: 'https://app.example.ng',
      initial: Store.serverUrl ?? '',
      keyboard: TextInputType.url,
      confirm: 'Save',
    );
    if (v == null || v.isEmpty) return;
    var url = v.trim();
    if (!url.startsWith('http')) url = 'https://$url';
    url = url.replaceAll(RegExp(r'/+$'), '').replaceAll(RegExp(r'/api/v1$'), '');
    Store.serverUrl = url;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppColors.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Center(child: BrandMark(size: 84)),
                const SizedBox(height: 22),
                Text('Welcome back', style: T.largeTitle(context), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text('Sign in to run your fashion house\nfrom your phone.', style: T.subhead(context), textAlign: TextAlign.center),
                const SizedBox(height: 28),
                CupertinoListSection.insetGrouped(
                  backgroundColor: AppColors.bg,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: CupertinoTextField.borderless(
                        controller: _login,
                        placeholder: 'E-mail, username or phone',
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username, AutofillHints.email],
                        onSubmitted: (_) => _passwordFocus.requestFocus(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        style: T.body(context),
                        prefix: Icon(CupertinoIcons.person, color: CupertinoDynamicColor.resolve(AppColors.tertiary, context), size: 20),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: CupertinoTextField.borderless(
                        controller: _password,
                        focusNode: _passwordFocus,
                        placeholder: 'Password',
                        obscureText: !_show,
                        textInputAction: TextInputAction.go,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        style: T.body(context),
                        prefix: Icon(CupertinoIcons.lock, color: CupertinoDynamicColor.resolve(AppColors.tertiary, context), size: 20),
                        suffix: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => setState(() => _show = !_show),
                          child: Icon(_show ? CupertinoIcons.eye_slash : CupertinoIcons.eye, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: _error == null
                      ? const SizedBox(height: 16)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(32, 10, 32, 6),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(CupertinoIcons.exclamationmark_circle_fill, color: CupertinoDynamicColor.resolve(AppColors.red, context), size: 16),
                            const SizedBox(width: 6),
                            Expanded(child: Text(_error!, style: T.footnote(context, color: AppColors.red))),
                          ]),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: PrimaryButton('Sign In', busy: _busy && !_googleBusy, onPressed: _googleBusy ? null : _submit),
                ),
                if (AppConfig.googleEnabled) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 18, 32, 18),
                    child: Row(children: [
                      Expanded(child: Container(height: 0.5, color: CupertinoDynamicColor.resolve(AppColors.separator, context))),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('or', style: T.footnote(context))),
                      Expanded(child: Container(height: 0.5, color: CupertinoDynamicColor.resolve(AppColors.separator, context))),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        color: CupertinoDynamicColor.resolve(AppColors.card, context),
                        borderRadius: BorderRadius.circular(Gap.radius),
                        onPressed: _busy ? null : _google,
                        child: _googleBusy
                            ? const CupertinoActivityIndicator()
                            : Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(CupertinoIcons.person_crop_circle, size: 20, color: CupertinoDynamicColor.resolve(AppColors.label, context)),
                                const SizedBox(width: 8),
                                Text('Continue with Google', style: T.headline(context)),
                              ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('New here? Continue with Google to set up your fashion house.', style: T.footnote(context), textAlign: TextAlign.center),
                ],
                const SizedBox(height: 18),
                Text('Forgot your password? Reset it from the website\'s sign-in page.',
                    style: T.footnote(context), textAlign: TextAlign.center),
                if (AppConfig.allowAddressChange) ...[
                  const SizedBox(height: 28),
                  Center(
                    child: CupertinoButton(
                      onPressed: _busy ? null : _setServer,
                      child: Column(children: [
                        Text('Server address', style: T.footnote(context, color: AppColors.tint, w: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text(Api.hasServer ? Api.baseUrl.replaceFirst(RegExp(r'^https?://'), '') : 'Not set',
                            style: T.caption(context, color: AppColors.tertiary)),
                        if (kDebugMode && !AppConfig.checkCertsInDebug)
                          Text('Testing build: certificates not checked', style: T.caption2(context, color: AppColors.orange))
                        else if (kDebugMode && Store.trustedCertHost != null)
                          Text('Testing: trusting ${Store.trustedCertHost}\'s certificate', style: T.caption2(context, color: AppColors.orange)),
                      ]),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
