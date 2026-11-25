import 'package:flutter/material.dart';

import 'cloud_social.dart';
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'social_store.dart';

String _accountLabel(AppLocalizations l, BlockedAccount account) =>
    account.name.isNotEmpty
    ? account.name
    : account.handle.isNotEmpty
    ? '@${account.handle}'
    : l.safetyUnavailableAccount;

Future<void> showBlockConfirmation(
  BuildContext context,
  BlockedAccount account, {
  required String viewerUid,
  bool blocked = true,
}) async {
  final store = SocialScope.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l = AppLocalizations.of(context);
  final changed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BlockConfirmation(
      account: account,
      blocked: blocked,
      apply: () => store.setBlock(
        viewerUid: viewerUid,
        target: account,
        blocked: blocked,
      ),
    ),
  );
  if (changed == true &&
      store.profileUserId == viewerUid &&
      messenger?.mounted == true) {
    messenger!.showSnackBar(
      SnackBar(content: Text(blocked ? l.safetyBlocked : l.safetyUnblocked)),
    );
  }
}

class _BlockConfirmation extends StatefulWidget {
  const _BlockConfirmation({
    required this.account,
    required this.blocked,
    required this.apply,
  });
  final BlockedAccount account;
  final bool blocked;
  final Future<void> Function() apply;

  @override
  State<_BlockConfirmation> createState() => _BlockConfirmationState();
}

class _BlockConfirmationState extends State<_BlockConfirmation> {
  bool busy = false;
  String? issue;

  Future<void> confirm() async {
    if (busy) return;
    setState(() {
      busy = true;
      issue = null;
    });
    try {
      await widget.apply();
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        busy = false;
        issue = error is MediaFailure ? error.code ?? '' : '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final label = _accountLabel(l, widget.account);
    final error = switch (issue) {
      null => null,
      'block_limit' => l.safetyBlockLimit,
      'block_target_unavailable' => l.safetyUnavailableAccount,
      'block_account_changed' => l.safetyBlockAccountChanged,
      _ => l.safetyBlockFailure,
    };
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          widget.blocked
              ? l.safetyBlockTitle(label)
              : l.safetyUnblockTitle(label),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.blocked ? l.safetyBlockPolicy : l.safetyUnblockPolicy),
            if (error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: busy ? null : confirm,
            child: Text(
              busy
                  ? l.safetySavingBlock
                  : widget.blocked
                  ? l.safetyBlock
                  : l.safetyUnblock,
            ),
          ),
        ],
      ),
    );
  }
}

class BlockedAccountsScreen extends StatelessWidget {
  const BlockedAccountsScreen({super.key, required this.viewerUid});
  final String viewerUid;

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final l = AppLocalizations.of(context);
    final accounts = store.blockedAccounts;
    final active = store.profileUserId == viewerUid;
    return Scaffold(
      appBar: AppBar(title: Text(l.safetyBlockedAccounts)),
      body: !active
          ? Center(child: Text(l.safetyBlockAccountChanged))
          : Column(
              children: [
                if (store.blockListError != null)
                  ListTile(
                    title: Text(l.safetyBlockLoadFailed),
                    trailing: TextButton(
                      onPressed: store.connectSocial,
                      child: Text(l.retry),
                    ),
                  ),
                if (accounts.isEmpty)
                  Expanded(
                    child: Center(
                      child: store.blockListError != null
                          ? null
                          : store.blockListReady
                          ? Text(l.safetyBlockedEmpty)
                          : const CircularProgressIndicator(),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: accounts.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final account = accounts[index];
                        return ListTile(
                          title: Text(_accountLabel(l, account)),
                          subtitle:
                              account.name.isNotEmpty &&
                                  account.handle.isNotEmpty
                              ? Text(
                                  '@${account.handle}',
                                  textDirection: TextDirection.ltr,
                                )
                              : null,
                          trailing: TextButton(
                            onPressed: () => showBlockConfirmation(
                              context,
                              account,
                              viewerUid: viewerUid,
                              blocked: false,
                            ),
                            child: Text(l.safetyUnblock),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}
