import 'form_layout.dart';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:flutter/services.dart';

import 'account_closure_service.dart';
import 'auth.dart' show AuthCanceled;
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'phone_number_input.dart' show asciiPhoneDigits;

class AccountClosureAccess extends InheritedWidget {
  const AccountClosureAccess({
    super.key,
    required this.service,
    required this.authentication,
    required this.onAccepted,
    required super.child,
  });

  final AccountClosureService service;
  final AccountClosureAuthentication authentication;
  final Future<bool> Function(String uid, ClosureReceipt receipt) onAccepted;

  static AccountClosureAccess? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountClosureAccess>();

  Future<void> open(BuildContext context, String uid) async {
    if (authentication.authenticatedClosureUid != uid) return;
    final navigator = Navigator.of(context);
    final receipt = await navigator.push<ClosureReceipt>(
      MaterialPageRoute(
        builder: (_) => AccountClosureScreen(
          uid: uid,
          service: service,
          authentication: authentication,
        ),
      ),
    );
    if (receipt == null || !navigator.mounted) return;
    if (!await onAccepted(uid, receipt) || !navigator.mounted) return;
    navigator.popUntil((route) => route.isFirst);
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => ClosureStatusScreen(service: service, receipt: receipt),
      ),
    );
  }

  @override
  bool updateShouldNotify(AccountClosureAccess oldWidget) =>
      service != oldWidget.service ||
      authentication != oldWidget.authentication;
}

class AccountClosureScreen extends StatefulWidget {
  const AccountClosureScreen({
    super.key,
    required this.uid,
    required this.service,
    required this.authentication,
  });

  final String uid;
  final AccountClosureService service;
  final AccountClosureAuthentication authentication;

  @override
  State<AccountClosureScreen> createState() => _AccountClosureScreenState();
}

class _AccountClosureScreenState extends State<AccountClosureScreen> {
  ClosurePreview? preview;
  Object? error;
  ClosureReceipt? receipt;
  bool busy = true, appleVerified = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<bool> checkReceipt() async {
    final pending = receipt;
    if (pending == null || await widget.service.status(pending) == null) {
      return false;
    }
    if (mounted) Navigator.of(context).pop(pending);
    return true;
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final receipts = await widget.service.receipts();
      for (final pending in receipts) {
        if (pending.pendingUid == widget.uid) {
          receipt = pending;
          break;
        }
      }
      if (await checkReceipt() || !mounted) return;
      final available = await widget.service.preview(widget.uid);
      if (mounted) setState(() => preview = available);
    } catch (failure) {
      if (mounted) setState(() => error = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> verify(Set<ClosureSignInMethod> methods) async {
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ClosureVerification(
          uid: widget.uid,
          authentication: widget.authentication,
          methods: methods,
        ),
      ),
    );
    return verified == true;
  }

  Future<void> confirm() async {
    final l = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l.closureConfirmTitle),
        content: Text(l.closureConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onError,
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.closureDeleteMine),
          ),
        ],
      ),
    );
    if (result == true && mounted) await submit();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (await checkReceipt() || !mounted) return;
      final uid = widget.uid;
      final methods = widget.authentication.closureSignInMethods(uid);
      if (methods.contains(ClosureSignInMethod.apple) && !appleVerified) {
        appleVerified = await verify({ClosureSignInMethod.apple});
        if (!appleVerified || !mounted) return;
      }
      final pending = receipt ??= await widget.service.prepareReceipt(uid);
      if (!mounted) return;
      try {
        await widget.service.submit(uid, pending);
      } on MediaFailure catch (failure) {
        if (failure.code != 'closure_recent_login' || !mounted) rethrow;
        final verified = await verify(methods);
        if (!verified || !mounted) return;
        await widget.service.submit(uid, pending);
      }
      if (mounted) Navigator.of(context).pop(pending);
    } catch (failure) {
      // The original request may have succeeded before the connection dropped.
      // Keep its receipt and look that up before allowing another submission.
      try {
        if (await checkReceipt()) return;
      } catch (_) {
        // The status request can fail independently of the original request.
      }
      if (mounted) setState(() => error = failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final available = preview;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l.closureDeleteAccount)),
        body: FormViewport(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            children: [
              Text(l.closureImpactTitle, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(l.closurePersonalImpact),
              const SizedBox(height: 12),
              Text(l.closureRetention),
              if (available != null &&
                  (available.business || available.restaurants.isNotEmpty)) ...[
                const SizedBox(height: 24),
                Text(l.closureBusinessTitle, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(l.closureBusinessImpact),
                for (final restaurant in available.restaurants)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(restaurant.name),
                    subtitle: Text(
                      restaurant.needsManagementReview
                          ? l.closureNeedsManager
                          : l.closureKeepsManagers,
                    ),
                  ),
              ],
              const SizedBox(height: 24),
              if (busy)
                InlineLoading(semanticsLabel: l.closureChecking),
              if (error case final failure?) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(switch (failure) {
                    MediaFailure(code: 'closure_in_progress') =>
                      l.closureOtherReceipt,
                    MediaFailure(code: 'closure_disabled') =>
                      l.closureUnavailable,
                    _ =>
                      available == null
                          ? l.closureUnavailable
                          : l.closureSubmitError,
                  }, style: TextStyle(color: theme.colorScheme.error)),
                ),
                const SizedBox(height: 12),
              ],
              if (available == null && !busy)
                OutlinedButton(onPressed: load, child: Text(l.retry)),
              if (available != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed: busy ? null : confirm,
                  child: Text(l.closureContinue),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClosureVerification extends StatefulWidget {
  const _ClosureVerification({
    required this.uid,
    required this.authentication,
    required this.methods,
  });

  final String uid;
  final AccountClosureAuthentication authentication;
  final Set<ClosureSignInMethod> methods;

  @override
  State<_ClosureVerification> createState() => _ClosureVerificationState();
}

class _ClosureVerificationState extends State<_ClosureVerification> {
  final value = TextEditingController();
  ClosureSignInMethod? method;
  String? challenge;
  bool busy = false, error = false;

  @override
  void initState() {
    super.initState();
    method = widget.methods.length == 1 ? widget.methods.single : null;
  }

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  Future<void> authenticate() async {
    final selected = method;
    if (busy || selected == null) return;
    final entry = value.text;
    final password = selected == ClosureSignInMethod.password;
    final phone = selected == ClosureSignInMethod.phone;
    if (password && entry.isEmpty ||
        phone && challenge != null && entry.length != 6) {
      setState(() => error = true);
      return;
    }
    value.clear();
    setState(() {
      busy = true;
      error = false;
    });
    try {
      if (phone && challenge == null) {
        final phoneChallenge = await widget.authentication.sendClosurePhoneCode(
          widget.uid,
        );
        if (phoneChallenge != null) {
          if (mounted) setState(() => challenge = phoneChallenge);
          return;
        }
      } else {
        await widget.authentication.reauthenticateForClosure(
          widget.uid,
          selected,
          password: password ? entry : null,
          phoneChallenge: challenge,
          smsCode: phone ? entry : null,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on AuthCanceled {
      // The system sheet can be dismissed before a verification is attempted.
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final password = method == ClosureSignInMethod.password;
    final phone = method == ClosureSignInMethod.phone;
    String label(ClosureSignInMethod method) => switch (method) {
      ClosureSignInMethod.apple => l.apple,
      ClosureSignInMethod.google => l.google,
      ClosureSignInMethod.password => l.password,
      ClosureSignInMethod.phone => l.closureUsePhone,
    };
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l.closureVerifyTitle)),
        body: FormViewport(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            children: [
              Text(l.closureVerifyBody),
              const SizedBox(height: 16),
              if (widget.methods.length > 1)
                RadioGroup<ClosureSignInMethod>(
                  groupValue: method,
                  onChanged: (selected) {
                    if (busy) return;
                    value.clear();
                    setState(() {
                      method = selected;
                      challenge = null;
                      error = false;
                    });
                  },
                  child: Column(
                    children: [
                      for (final option in widget.methods)
                        RadioListTile(
                          value: option,
                          title: Text(label(option)),
                        ),
                    ],
                  ),
                ),
              if (password || phone && challenge != null) ...[
                TextField(
                  key: ValueKey(method),
                  controller: value,
                  obscureText: password,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: [
                    password
                        ? AutofillHints.password
                        : AutofillHints.oneTimeCode,
                  ],
                  keyboardType: phone
                      ? TextInputType.number
                      : TextInputType.visiblePassword,
                  textInputAction: TextInputAction.done,
                  textDirection: phone ? TextDirection.ltr : null,
                  inputFormatters: phone
                      ? [
                          TextInputFormatter.withFunction(
                            (_, next) => next.copyWith(
                              text: asciiPhoneDigits(next.text),
                            ),
                          ),
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ]
                      : null,
                  decoration: InputDecoration(
                    labelText: password ? l.password : l.closureSmsCode,
                  ),
                  onSubmitted: (_) => authenticate(),
                ),
                const SizedBox(height: 12),
              ],
              if (error || widget.methods.isEmpty)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      widget.methods.isEmpty
                          ? l.closureVerifyUnavailable
                          : l.closureVerifyError,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ),
              if (busy)
                InlineLoading(semanticsLabel: l.closureChecking),
              if (widget.methods.isNotEmpty)
                FilledButton(
                  onPressed: busy || method == null ? null : authenticate,
                  child: Text(switch (method) {
                    ClosureSignInMethod.apple ||
                    ClosureSignInMethod.google => label(method!),
                    ClosureSignInMethod.phone when challenge == null => l.ui69,
                    _ => l.closureVerify,
                  }),
                ),
              if (phone && challenge != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          setState(() => challenge = null);
                          authenticate();
                        },
                  child: Text(l.closureResend),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ClosureStatusLink extends StatelessWidget {
  const ClosureStatusLink({super.key, required this.service});
  final AccountClosureService service;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ClosureReceipt>>(
    future: service.receipts(),
    builder: (context, snapshot) {
      if (snapshot.data?.isNotEmpty != true) return const SizedBox.shrink();
      return TextButton(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ClosureStatusScreen(service: service),
          ),
        ),
        child: Text(AppLocalizations.of(context).closureStatusTitle),
      );
    },
  );
}

class ClosureStatusScreen extends StatefulWidget {
  const ClosureStatusScreen({super.key, required this.service, this.receipt});
  final AccountClosureService service;
  final ClosureReceipt? receipt;

  @override
  State<ClosureStatusScreen> createState() => _ClosureStatusScreenState();
}

class _ClosureStatusScreenState extends State<ClosureStatusScreen> {
  late Future<List<ClosureReceipt>> receipts = widget.service.receipts();
  late ClosureReceipt? selected = widget.receipt;
  Future<ClosureStatus?>? status;

  @override
  void initState() {
    super.initState();
    if (selected case final receipt?) status = widget.service.status(receipt);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dates = MaterialLocalizations.of(context);
    String date(ClosureReceipt receipt) =>
        '${dates.formatMediumDate(receipt.created)} · ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(receipt.created))}';
    return Scaffold(
      appBar: AppBar(title: Text(l.closureStatusTitle)),
      body: FormViewport(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          children: [
            Text(l.closureReceiptInfo),
            const SizedBox(height: 16),
            if (selected == null)
              FutureBuilder<List<ClosureReceipt>>(
                future: receipts,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () {
                        final updated = widget.service.receipts();
                        setState(() {
                          receipts = updated;
                        });
                      },
                      child: Text(l.retry),
                    );
                  }
                  if (snapshot.data case final entries?) {
                    if (entries.isEmpty) return Text(l.closureReceiptMissing);
                    return Column(
                      children: [
                        for (final receipt in entries)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(date(receipt)),
                            leading: const Icon(Icons.receipt_long_outlined),
                            onTap: () => setState(() {
                              selected = receipt;
                              status = widget.service.status(receipt);
                            }),
                          ),
                      ],
                    );
                  }
                  return InlineLoading(
                    semanticsLabel: l.closureChecking,
                  );
                },
              )
            else
              FutureBuilder<ClosureStatus?>(
                future: status,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return InlineLoading(
                      semanticsLabel: l.closureChecking,
                    );
                  }
                  final message = snapshot.hasError
                      ? l.closureStatusError
                      : switch (snapshot.data) {
                          ClosureStatus.requested => l.closureRequested,
                          ClosureStatus.processing => l.closureProcessing,
                          ClosureStatus.retrying => l.closureRetrying,
                          ClosureStatus.completed => l.closureCompleted,
                          ClosureStatus.failed => l.closureFailed,
                          null => l.closureReceiptMissing,
                        };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(date(selected!), style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Semantics(liveRegion: true, child: Text(message)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () {
                          final updated = widget.service.status(selected!);
                          setState(() {
                            status = updated;
                          });
                        },
                        child: Text(l.closureCheckStatus),
                      ),
                      if (widget.receipt == null)
                        TextButton(
                          onPressed: () => setState(() => selected = null),
                          child: Text(l.closureAllReceipts),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
