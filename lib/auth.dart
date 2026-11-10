import 'dart:async';

import 'package:flutter/material.dart';

import 'data.dart';
import 'widgets.dart';
import 'social_store.dart';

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

abstract class AuthRepository {
  Future<AuthSession?> restore();
  Future<AuthSession> login(String email, String password);
  Future<AuthSession> register(String name, String email, String password);
  Future<void> resetPassword(String email);
  Future<void> sendPhoneCode(String phone);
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
  Future<void> resetPassword(String email) async => throw StateError(
    'Password recovery needs the account service. No reset email has been sent.',
  );
  @override
  Future<void> sendPhoneCode(String phone) async => throw StateError(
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
  String countryCode = '+20';

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    phone.dispose();
    otp.dispose();
    super.dispose();
  }

  void change(String value) {
    setState(() {
      mode = value;
      error = null;
      password.clear();
      if (value != 'otp') otp.clear();
    });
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
          notice(context, 'Check your email for password reset instructions.');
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
      await widget.repository
          .sendPhoneCode('$countryCode${phone.text.trim()}');
      if (mounted) change('otp');
    } catch (e) {
      if (mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Demo verification'),
            content: const Text(
              'Phone verification needs an SMS service. In this demo, enter any 6 digits to continue.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Continue demo'),
              ),
            ],
          ),
        );
        if (proceed == true && mounted) change('otp');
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
        '$countryCode${phone.text.trim()}',
        otp.text.trim(),
      );
      if (mounted) {
        await widget.onAuthenticated(
          AuthSession(
            session.userId,
            session.name,
            provider: 'phone',
            fresh: true,
          ),
        );
      }
    } catch (_) {
      if (mounted) await SocialScope.of(context).startPreview();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(26),
            children: [
              Row(
                children: [
                  if (mode != 'welcome')
                    IconButton(
                      onPressed: busy
                          ? null
                          : () =>
                              change(mode == 'otp' ? 'phone' : 'welcome'),
                      icon: const Icon(Icons.arrow_back),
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
                const Text(
                  'Good food.\nBetter together.',
                  style: TextStyle(
                    fontSize: 40,
                    height: 1.05,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Find your people. Share your table.\nThere\u2019s a whole world to taste.',
                  style: TextStyle(color: muted, fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () => change('register'),
                  child: const Text('Create an account'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => change('login'),
                  child: const Text('Log in'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.phone_outlined),
                  label: const Text('Continue with phone'),
                  onPressed: () => change('phone'),
                ),

              // ── Phone ────────────────────────────────────────
              ] else if (mode == 'phone') ...[
                Text('Sign in with\nyour number.', style: heading),
                const SizedBox(height: 10),
                const Text(
                  'We\u2019ll send you a verification code.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 26),
                Form(
                  key: form,
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 120,
                            child: DropdownButtonFormField<String>(
                              initialValue: countryCode,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 18,
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: '+20',
                                  child: Text('\u{1F1EA}\u{1F1EC} +20'),
                                ),
                                DropdownMenuItem(
                                  value: '+966',
                                  child: Text('\u{1F1F8}\u{1F1E6} +966'),
                                ),
                                DropdownMenuItem(
                                  value: '+971',
                                  child: Text('\u{1F1E6}\u{1F1EA} +971'),
                                ),
                                DropdownMenuItem(
                                  value: '+1',
                                  child: Text('\u{1F1FA}\u{1F1F8} +1'),
                                ),
                                DropdownMenuItem(
                                  value: '+44',
                                  child: Text('\u{1F1EC}\u{1F1E7} +44'),
                                ),
                                DropdownMenuItem(
                                  value: '+91',
                                  child: Text('\u{1F1EE}\u{1F1F3} +91'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => countryCode = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: phone,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [
                                AutofillHints.telephoneNumber,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Phone number',
                              ),
                              validator: (v) {
                                final digits =
                                    v?.replaceAll(RegExp(r'\D'), '') ?? '';
                                return digits.length < 8
                                    ? 'Enter a valid phone number.'
                                    : null;
                              },
                            ),
                          ),
                        ],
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
                              : const Text('Send verification code'),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── OTP ──────────────────────────────────────────
              ] else if (mode == 'otp') ...[
                Text('Verify your\nnumber.', style: heading),
                const SizedBox(height: 10),
                Text(
                  'Enter the 6-digit code sent to\n$countryCode ${phone.text}',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 26),
                Form(
                  key: form,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: otp,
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
                          hintStyle: TextStyle(letterSpacing: 16, fontSize: 28),
                        ),
                        validator: (v) =>
                            (v?.replaceAll(RegExp(r'\D'), '').length ?? 0) != 6
                                ? 'Enter the 6-digit code.'
                                : null,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : sendCode,
                        child: const Text('Resend code'),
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
                              : const Text('Verify'),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Email forms (login / register / reset) ──────
              ] else ...[
                Text(
                  mode == 'register'
                      ? 'A seat at the table.'
                      : mode == 'reset'
                      ? 'Find your way back.'
                      : 'Welcome back.',
                  style: heading,
                ),
                const SizedBox(height: 10),
                Text(
                  mode == 'register'
                      ? 'Start your food story.'
                      : mode == 'reset'
                      ? 'Enter your account email to request a reset link.'
                      : 'Your next discovery is waiting.',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 26),
                Form(
                  key: form,
                  child: Column(
                    children: [
                      if (mode == 'register') ...[
                        TextFormField(
                          controller: name,
                          textCapitalization: TextCapitalization.words,
                          decoration:
                              const InputDecoration(labelText: 'Name'),
                          validator: (v) =>
                              v == null || v.trim().length < 2
                                  ? 'Enter your name.'
                                  : null,
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        decoration:
                            const InputDecoration(labelText: 'Email'),
                        validator: (v) =>
                            RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(v?.trim() ?? '')
                                ? null
                                : 'Enter a valid email address.',
                      ),
                      if (mode != 'reset') ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: password,
                          obscureText: obscured,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            suffixIcon: IconButton(
                              tooltip: obscured
                                  ? 'Show password'
                                  : 'Hide password',
                              onPressed: () =>
                                  setState(() => obscured = !obscured),
                              icon: Icon(
                                obscured
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (v) => (v?.length ?? 0) < 8
                              ? 'Use at least 8 characters.'
                              : null,
                        ),
                      ],
                      if (mode == 'login')
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed:
                                busy ? null : () => change('reset'),
                            child: const Text('Forgot password?'),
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
                                      ? 'Create account'
                                      : mode == 'reset'
                                      ? 'Send reset link'
                                      : 'Log in',
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // ── Demo sign-in buttons ─────────────────────────
              if (mode != 'reset' &&
                  mode != 'phone' &&
                  mode != 'otp') ...[
                const SizedBox(height: 12),
                const Text(
                  'Or try a demo sign-in',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                for (final provider in ['Google', 'Apple'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      icon: Icon(
                        provider == 'Apple'
                            ? Icons.apple
                            : Icons.account_circle_outlined,
                      ),
                      label: Text('Continue with $provider \u00b7 Demo'),
                      onPressed: busy
                          ? null
                          : () async {
                              final accepted =
                                  await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title:
                                      Text('$provider demo sign-in'),
                                  content: const Text(
                                    'This opens a local demo session. No Google or Apple account is connected.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(c, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(c, true),
                                      child:
                                          const Text('Continue demo'),
                                    ),
                                  ],
                                ),
                              );
                              if (accepted == true &&
                                  context.mounted) {
                                await SocialScope.of(context)
                                    .enterProviderDemo(provider);
                              }
                            },
                    ),
                  ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child:
                      Text(error!, style: const TextStyle(color: rust)),
                ),
              const SizedBox(height: 18),
              const Text(
                'This build is a local preview. Accounts and online sharing will be available when the service is connected.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: muted, fontSize: 12, height: 1.5),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => SocialScope.of(context).startPreview(),
                child: const Text('Continue as guest'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
