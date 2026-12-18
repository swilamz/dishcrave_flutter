import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'widgets.dart';
import 'phone_number_input.dart';

class AuthSession {
  const AuthSession(
    this.userId,
    this.name, {
    this.email,
    this.provider = 'email',
    this.fresh = false,
  });
  final String userId, name;
  final String? email;
  final String provider;
  final bool fresh;
}

class AuthCanceled implements Exception {
  const AuthCanceled();
}

abstract class AuthRepository {
  Future<AuthSession?> restore();
  Future<AuthSession> login(String email, String password);
  Future<AuthSession> register(String name, String email, String password);
  Future<AuthSession> signInWithGoogle();
  Future<AuthSession> signInWithApple();
  Future<void> resetPassword(String email);

  /// Returns a session when the phone was verified automatically.
  /// Returns null when an SMS code was sent and still needs to be entered.
  Future<AuthSession?> sendPhoneCode(String phone);
  Future<AuthSession> verifyPhoneCode(String phone, String code);
  Future<void> signOut();
}

class UnconfiguredAuthRepository implements AuthRepository {
  static const message =
      'Online accounts are not connected yet. You can explore using the local preview below.';
  @override
  Future<AuthSession?> restore() async => null;
  @override
  Future<AuthSession> login(String email, String password) async =>
      throw StateError(message);
  @override
  Future<AuthSession> register(
    String name,
    String email,
    String password,
  ) async => throw StateError(message);
  @override
  Future<AuthSession> signInWithGoogle() async => throw StateError(message);
  @override
  Future<AuthSession> signInWithApple() async => throw StateError(message);
  @override
  Future<void> resetPassword(String email) async => throw StateError(
    'Password recovery needs the account service. No reset email has been sent.',
  );
  @override
  Future<AuthSession?> sendPhoneCode(String phone) async => throw StateError(
    'Phone verification needs an SMS service. Not connected yet.',
  );
  @override
  Future<AuthSession> verifyPhoneCode(String phone, String code) async =>
      throw StateError(message);
  @override
  Future<void> signOut() async {}
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.repository,
    required this.onAuthenticated,
    this.closureStatus,
    this.onBrowse,
  }) : _draft = null,
       _initialMode = 'welcome';
  const AuthScreen._page({
    required this.repository,
    required this.onAuthenticated,
    required this._draft,
    required this._initialMode,
  }) : closureStatus = null,
       onBrowse = null;
  final _AuthDraft? _draft;
  final String _initialMode;
  final AuthRepository repository;
  final FutureOr<void> Function(AuthSession session) onAuthenticated;
  final Widget? closureStatus;
  final VoidCallback? onBrowse;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthDraft {
  String code = '+20', number = '', name = '', email = '', password = '';
}

class _AuthScreenState extends State<AuthScreen> {
  String mode = 'welcome';
  bool busy = false, obscured = true;
  String? error;
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      phone = TextEditingController(),
      otp = TextEditingController();
  final nameFocus = FocusNode(),
      emailFocus = FocusNode(),
      passwordFocus = FocusNode(),
      phoneFocus = FocusNode(),
      otpFocus = FocusNode();
  String countryCode = '+20';
  final _authDraft = _AuthDraft();
  bool openingAuth = false;

  @override
  void initState() {
    super.initState();
    if (widget._draft case final draft?) {
      mode = widget._initialMode;
      countryCode = draft.code;
      phone.text = draft.number;
      name.text = draft.name;
      email.text = draft.email;
      password.text = draft.password;
    }
  }

  @override
  void dispose() {
    if (widget._draft case final draft?) {
      draft.code = countryCode;
      draft.number = phone.text;
      draft.name = name.text;
      draft.email = email.text;
      draft.password = password.text;
    }
    name.dispose();
    email.dispose();
    password.dispose();
    phone.dispose();
    otp.dispose();
    nameFocus.dispose();
    emailFocus.dispose();
    passwordFocus.dispose();
    phoneFocus.dispose();
    otpFocus.dispose();
    super.dispose();
  }

  void change(String value) {
    setState(() {
      mode = value;
      error = null;
      if (value != 'otp') otp.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showKeyboard(value));
  }

  Future<void> openAuth(String initialMode) async {
    if (openingAuth || busy) return;
    openingAuth = true;
    FocusScope.of(context).unfocus();
    Widget page(BuildContext routeContext) => AuthScreen._page(
      repository: widget.repository,
      draft: _authDraft,
      initialMode: initialMode,
      onAuthenticated: (session) => Navigator.of(routeContext).pop(session),
    );
    final route = Theme.of(context).platform == TargetPlatform.iOS
        ? CupertinoPageRoute<AuthSession>(builder: page)
        : MaterialPageRoute<AuthSession>(builder: page);
    try {
      final session = await Navigator.of(context).push(route);
      if (mounted && session != null) await widget.onAuthenticated(session);
    } finally {
      openingAuth = false;
    }
  }

  void _showKeyboard(String value) {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        value != mode) {
      return;
    }
    final node = switch (value) {
      'phone' => phoneFocus,
      'otp' => otpFocus,
      'register' => nameFocus,
      'login' || 'reset' => emailFocus,
      _ => null,
    };
    if (node == null) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    FocusScope.of(context).requestFocus(node);
  }

  Future<void> submit() async {
    if (busy) return;
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (mode == 'reset') {
        await widget.repository.resetPassword(email.text.trim());
        if (mounted) {
          notice(context, AppLocalizations.of(context).completion10);
          change('login');
        }
      } else {
        final session = mode == 'register'
            ? await widget.repository.register(
                name.text.trim(),
                email.text.trim(),
                password.text,
              )
            : await widget.repository.login(email.text.trim(), password.text);
        if (mounted) {
          await widget.onAuthenticated(
            AuthSession(
              session.userId,
              session.name,
              email: email.text.trim(),
              provider: 'email',
              fresh: mode == 'register',
            ),
          );
        }
      }
    } on AuthCanceled {
      return;
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not connect. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> continueWith(String provider) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final session = provider == 'Apple'
          ? await widget.repository.signInWithApple()
          : await widget.repository.signInWithGoogle();
      if (!mounted) return;
      await widget.onAuthenticated(
        AuthSession(
          session.userId,
          session.name,
          email: session.email,
          provider: session.provider,
          fresh: session.fresh,
        ),
      );
    } on AuthCanceled {
      return;
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not connect. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendCode() async {
    if (busy) return;
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final session = await widget.repository.sendPhoneCode(
        internationalPhoneNumber(countryCode, phone.text),
      );
      if (!mounted) return;
      if (session != null) {
        await widget.onAuthenticated(session);
        return;
      }
      if (mode == 'otp') {
        otp.clear();
        otpFocus.requestFocus();
      } else {
        final draft = _AuthDraft()
          ..code = countryCode
          ..number = phone.text;
        Widget page(BuildContext routeContext) => AuthScreen._page(
          repository: widget.repository,
          draft: draft,
          initialMode: 'otp',
          onAuthenticated: (session) => Navigator.of(routeContext).pop(session),
        );
        final route = Theme.of(context).platform == TargetPlatform.iOS
            ? CupertinoPageRoute<AuthSession>(builder: page)
            : MaterialPageRoute<AuthSession>(builder: page);
        final verified = await Navigator.of(context).push(route);
        if (mounted && verified != null) await widget.onAuthenticated(verified);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not send the verification code.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verifyCode() async {
    if (busy) return;
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final session = await widget.repository.verifyPhoneCode(
        internationalPhoneNumber(countryCode, phone.text),
        otp.text.trim(),
      );
      if (mounted) await widget.onAuthenticated(session);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'That code could not be verified.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: true,
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (mode != 'welcome')
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: busy
                            ? null
                            : () {
                                if (widget._draft != null) {
                                  Navigator.of(context).maybePop();
                                } else {
                                  change('welcome');
                                }
                              },
                        icon: BrandIcon(
                          Icons.arrow_back,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    const BrandLogo(width: 145),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Welcome ──────────────────────────────────────
                if (mode == 'welcome') ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: SizedBox(
                      height: (MediaQuery.sizeOf(context).height * .28).clamp(
                        144.0,
                        260.0,
                      ),
                      child: const FoodImage('assets/food/coffee.jpg'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppLocalizations.of(context).ui34,
                    style: TextStyle(
                      fontSize: 40,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    AppLocalizations.of(context).completion24,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : () => openAuth('register'),
                    child: Text(AppLocalizations.of(context).ui23),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: busy ? null : () => openAuth('login'),
                    child: Text(AppLocalizations.of(context).login),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const BrandIcon(Icons.phone_outlined),
                    label: Text(AppLocalizations.of(context).ui20),
                    onPressed: busy ? null : () => openAuth('phone'),
                  ),
                  if (widget.onBrowse != null)
                    TextButton(
                      onPressed: busy ? null : widget.onBrowse,
                      child: Text(AppLocalizations.of(context).guestBrowse),
                    ),
                  ?widget.closureStatus,

                  // ── Phone ────────────────────────────────────────
                ] else if (mode == 'phone') ...[
                  Text(
                    AppLocalizations.of(context).completion39,
                    style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppLocalizations.of(context).static6,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  AutofillGroup(
                    child: _AuthForm(
                      formKey: form,
                      child: Column(
                        children: [
                          PhoneNumberInput(
                            controller: phone,
                            focusNode: phoneFocus,
                            countryCode: countryCode,
                            enabled: !busy,
                            onCountryChanged: (value) =>
                                setState(() => countryCode = value),
                            onSubmitted: sendCode,
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: busy ? null : sendCode,
                              child: busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(AppLocalizations.of(context).ui69),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── OTP ──────────────────────────────────────────
                ] else if (mode == 'otp') ...[
                  Text(
                    AppLocalizations.of(context).completion44,
                    style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppLocalizations.of(context).authCodeSent(
                      internationalPhoneNumber(countryCode, phone.text),
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  AutofillGroup(
                    child: _AuthForm(
                      formKey: form,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: otp,
                            focusNode: otpFocus,
                            onTapOutside: (_) => otpFocus.unfocus(),
                            autofocus: true,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 28,
                              letterSpacing: 8,
                              fontWeight: FontWeight.w600,
                            ),
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            inputFormatters: [
                              TextInputFormatter.withFunction(
                                (oldValue, newValue) => newValue.copyWith(
                                  text: asciiPhoneDigits(newValue.text),
                                ),
                              ),
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            autofillHints: const [AutofillHints.oneTimeCode],
                            decoration: const InputDecoration(
                              errorMaxLines: 3,
                              counterText: '',
                              hintText: '\u2022\u2022\u2022\u2022\u2022\u2022',
                              hintStyle: TextStyle(
                                letterSpacing: 8,
                                fontSize: 28,
                              ),
                            ),
                            validator: (v) =>
                                (v?.replaceAll(RegExp(r'\D'), '').length ??
                                        0) !=
                                    6
                                ? AppLocalizations.of(context).authSixDigitCode
                                : null,
                            textDirection: TextDirection.ltr,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => verifyCode(),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: busy ? null : sendCode,
                            child: Text(AppLocalizations.of(context).ui61),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: busy ? null : verifyCode,
                              child: busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(AppLocalizations.of(context).ui89),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── Email forms (login / register / reset) ──────
                ] else ...[
                  Text(
                    mode == 'register'
                        ? AppLocalizations.of(context).last1
                        : mode == 'reset'
                        ? AppLocalizations.of(context).last2
                        : AppLocalizations.of(context).last3,
                    style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    mode == 'register'
                        ? AppLocalizations.of(context).last4
                        : mode == 'reset'
                        ? AppLocalizations.of(context).last5
                        : AppLocalizations.of(context).last6,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  AutofillGroup(
                    child: _AuthForm(
                      formKey: form,
                      child: Column(
                        children: [
                          if (mode == 'register') ...[
                            TextFormField(
                              controller: name,
                              focusNode: nameFocus,
                              onTapOutside: (_) => nameFocus.unfocus(),
                              autofocus: true,
                              textCapitalization: TextCapitalization.words,
                              keyboardType: TextInputType.name,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                errorMaxLines: 3,
                                labelText: AppLocalizations.of(context).name,
                              ),
                              autofillHints: const [AutofillHints.name],
                              onFieldSubmitted: (_) =>
                                  emailFocus.requestFocus(),
                              validator: (v) => v == null || v.trim().length < 2
                                  ? AppLocalizations.of(context).option63
                                  : null,
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            controller: email,
                            focusNode: emailFocus,
                            onTapOutside: (_) => emailFocus.unfocus(),
                            keyboardType: TextInputType.emailAddress,
                            textDirection: TextDirection.ltr,
                            textInputAction: mode == 'reset'
                                ? TextInputAction.done
                                : TextInputAction.next,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.email],
                            decoration: InputDecoration(
                              errorMaxLines: 3,
                              labelText: AppLocalizations.of(context).email,
                            ),
                            onFieldSubmitted: (_) => mode == 'reset'
                                ? submit()
                                : passwordFocus.requestFocus(),
                            validator: (v) =>
                                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(v?.trim() ?? '')
                                ? null
                                : AppLocalizations.of(context).option64,
                          ),
                          if (mode != 'reset') ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: password,
                              focusNode: passwordFocus,
                              onTapOutside: (_) => passwordFocus.unfocus(),
                              obscureText: obscured,
                              textInputAction: TextInputAction.done,
                              autofillHints: [
                                mode == 'register'
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              enableSuggestions: false,
                              autocorrect: false,
                              decoration: InputDecoration(
                                errorMaxLines: 3,
                                labelText: AppLocalizations.of(context)
                                    .password,
                                suffixIcon: IconButton(
                                  tooltip: obscured
                                      ? AppLocalizations.of(context).option66
                                      : AppLocalizations.of(context).option67,
                                  onPressed: () =>
                                      setState(() => obscured = !obscured),
                                  icon: BrandIcon(
                                    obscured
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              onFieldSubmitted: (_) => submit(),
                              validator: (v) => (v?.length ?? 0) < 8
                                  ? AppLocalizations.of(context).option65
                                  : null,
                            ),
                          ],
                          if (mode == 'login')
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: busy ? null : () => change('reset'),
                                child: Text(
                                  AppLocalizations.of(context).forgot,
                                ),
                              ),
                            ),
                          SizedBox(height: mode == 'login' ? 8 : 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: busy ? null : submit,
                              child: busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      mode == 'register'
                                          ? AppLocalizations.of(context)
                                                .createAccount
                                          : mode == 'reset'
                                          ? AppLocalizations.of(context).last7
                                          : AppLocalizations.of(context).login,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                if (mode != 'reset' && mode != 'phone' && mode != 'otp') ...[
                  const SizedBox(height: 12),
                  Text(
                    AppLocalizations.of(context).completion33,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final provider in ['Google', 'Apple'])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton.icon(
                        icon: BrandIcon(
                          provider == 'Apple'
                              ? Icons.apple
                              : Icons.account_circle_outlined,
                        ),
                        label: Text(
                          provider == 'Apple'
                              ? AppLocalizations.of(context).apple
                              : AppLocalizations.of(context).google,
                        ),
                        onPressed: busy ? null : () => continueWith(provider),
                      ),
                    ),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _authError(context, error!),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                  ),
                if (widget.repository is UnconfiguredAuthRepository) ...[
                  const SizedBox(height: 10),
                  Text(
                    AppLocalizations.of(context).static4,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Keep primary actions inside the fields' tap region, so an outside-tap
/// dismissal cannot move the button between pointer down and pointer up.
class _AuthForm extends StatelessWidget {
  const _AuthForm({required this.formKey, required this.child});
  final GlobalKey<FormState> formKey;
  final Widget child;
  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: Form(key: formKey, child: child),
  );
}

String _authError(BuildContext context, String message) {
  final l = AppLocalizations.of(context);
  if (message.startsWith('Google sign-in')) return l.googleSignInFailed;
  return switch (message) {
    'Enter a valid phone number, including the country code.' => l.option62,
    'Enter a valid email address.' => l.option64,
    'That code does not match. Check the text and try again.' ||
    'That code could not be verified.' => l.authInvalidCode,
    'That code expired. Send a new one.' => l.authExpiredCode,
    'Real SMS needs a paid Firebase plan. Use test number 1000000000 and code 123456.' ||
    'Firebase blocked this sign-in method. Phone is on, but real SMS needs billing. Use 1000000000 / 123456.' =>
      l.static6,
    'This iPhone build is not authorized for text-message sign-in yet.' =>
      l.authPhoneUnavailable,
    'That email or password does not match an account.' => l.authCredentials,
    'An account with this email already exists. Log in instead.' =>
      l.authEmailInUse,
    'This account has been disabled.' => l.authDisabled,
    'Too many attempts. Wait a moment and try again.' => l.authTooManyAttempts,
    'Could not reach Firebase. Check your connection and try again.' ||
    'Could not connect. Please try again.' => l.authConnection,
    'Could not send the verification code.' => l.authCodeFailure,
    'Firebase did not send a code in time. Try the test number 1000000000.' =>
      l.authCodeFailure,
    'Send a verification code before entering it.' => l.authExpiredCode,
    'Phone sign-in did not return an account.' => l.authConnection,
    'Use a password with at least 6 characters.' => l.option65,
    _ => message,
  };
}
