import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'widgets.dart';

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
  });
  final AuthRepository repository;
  final FutureOr<void> Function(AuthSession session) onAuthenticated;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with WidgetsBindingObserver {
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      password.clear();
      if (value != 'otp') otp.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showKeyboard(value));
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
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final session = await widget.repository.sendPhoneCode(
        _phoneNumber(countryCode, phone.text),
      );
      if (!mounted) return;
      if (session != null) {
        await widget.onAuthenticated(session);
        return;
      }
      change('otp');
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
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final session = await widget.repository.verifyPhoneCode(
        _phoneNumber(countryCode, phone.text),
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
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (mode != 'welcome')
                      IconButton(
                        onPressed: busy
                            ? null
                            : () => change(mode == 'otp' ? 'phone' : 'welcome'),
                        icon: const BrandIcon(Icons.arrow_back),
                      ),
                    const BrandLogo(width: 145),
                  ],
                ),
                const SizedBox(height: 26),

                // ── Welcome ──────────────────────────────────────
                if (mode == 'welcome') ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: const SizedBox(
                      height: 260,
                      child: FoodImage('assets/food/coffee.jpg'),
                    ),
                  ),
                  const SizedBox(height: 30),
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
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: () => change('register'),
                    child: Text(AppLocalizations.of(context).ui23),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => change('login'),
                    child: Text(AppLocalizations.of(context).login),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    icon: const BrandIcon(Icons.phone_outlined),
                    label: Text(AppLocalizations.of(context).ui20),
                    onPressed: () => change('phone'),
                  ),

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
                  const SizedBox(height: 26),
                  Form(
                    key: form,
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: countryCode,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).ui22,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: '+20',
                              child: Text('\u{1F1EA}\u{1F1EC} Egypt +20'),
                            ),
                            DropdownMenuItem(
                              value: '+966',
                              child: Text(
                                '\u{1F1F8}\u{1F1E6} Saudi Arabia +966',
                              ),
                            ),
                            DropdownMenuItem(
                              value: '+971',
                              child: Text('\u{1F1E6}\u{1F1EA} UAE +971'),
                            ),
                            DropdownMenuItem(
                              value: '+1',
                              child: Text(
                                '\u{1F1FA}\u{1F1F8} United States +1',
                              ),
                            ),
                            DropdownMenuItem(
                              value: '+44',
                              child: Text(
                                '\u{1F1EC}\u{1F1E7} United Kingdom +44',
                              ),
                            ),
                            DropdownMenuItem(
                              value: '+91',
                              child: Text('\u{1F1EE}\u{1F1F3} India +91'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => countryCode = v);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: phone,
                          focusNode: phoneFocus,
                          autofocus: true,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          enableSuggestions: false,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).ui56,
                            hintText: '1000000000',
                          ),
                          validator: (v) {
                            final digits =
                                v?.replaceAll(RegExp(r'\D'), '') ?? '';
                            return digits.length < 8
                                ? AppLocalizations.of(context).option62
                                : null;
                          },
                          onTap: () => _showKeyboard('phone'),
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
                    'Enter the 6-digit code sent to\n$countryCode ${phone.text}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 26),
                  Form(
                    key: form,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: otp,
                          focusNode: otpFocus,
                          autofocus: true,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            letterSpacing: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            counterText: '',
                            hintText: '\u2022\u2022\u2022\u2022\u2022\u2022',
                            hintStyle: TextStyle(
                              letterSpacing: 16,
                              fontSize: 28,
                            ),
                          ),
                          validator: (v) =>
                              (v?.replaceAll(RegExp(r'\D'), '').length ?? 0) !=
                                  6
                              ? 'Enter the 6-digit code.'
                              : null,
                          onTap: () => _showKeyboard('otp'),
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
                  const SizedBox(height: 26),
                  Form(
                    key: form,
                    child: Column(
                      children: [
                        if (mode == 'register') ...[
                          TextFormField(
                            controller: name,
                            focusNode: nameFocus,
                            autofocus: true,
                            textCapitalization: TextCapitalization.words,
                            keyboardType: TextInputType.name,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context).name,
                            ),
                            onTap: () => _showKeyboard('register'),
                            validator: (v) => v == null || v.trim().length < 2
                                ? AppLocalizations.of(context).option63
                                : null,
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          controller: email,
                          focusNode: emailFocus,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context).email,
                          ),
                          onTap: () => _showKeyboard(mode),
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
                            obscureText: obscured,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context).password,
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
                            onTap: () {
                              FocusScope.of(context)
                                  .requestFocus(passwordFocus);
                              SystemChannels.textInput.invokeMethod(
                                'TextInput.show',
                              );
                            },
                            validator: (v) => (v?.length ?? 0) < 8
                                ? AppLocalizations.of(context).option65
                                : null,
                          ),
                        ],
                        if (mode == 'login')
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: busy ? null : () => change('reset'),
                              child: Text(AppLocalizations.of(context).forgot),
                            ),
                          ),
                        const SizedBox(height: 24),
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
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      error!.startsWith('Google sign-in')
                          ? AppLocalizations.of(context).googleSignInFailed
                          : error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                if (widget.repository is UnconfiguredAuthRepository)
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
            ),
          ),
        ),
      ),
    ),
  );
}

String _phoneNumber(String countryCode, String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  final codeDigits = countryCode.replaceAll(RegExp(r'\D'), '');
  if (codeDigits.isNotEmpty && digits.startsWith(codeDigits)) {
    digits = digits.substring(codeDigits.length);
  }
  digits = digits.replaceFirst(RegExp(r'^0+'), '');
  return '+$codeDigits$digits';
}
