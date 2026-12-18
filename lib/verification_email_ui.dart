import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'inline_loading.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';

String deliveryStatusLabel(AppLocalizations l, String? status) =>
    switch (status) {
      'queued' => l.emailStatusQueued,
      'blocked' => l.emailStatusBlocked,
      'sending' => l.emailStatusSending,
      'retry' => l.emailStatusRetry,
      'accepted' => l.emailStatusAccepted,
      'sent' => l.emailStatusSent,
      'delivered' => l.emailStatusDelivered,
      'opened' => l.emailStatusOpened,
      'clicked' => l.emailStatusClicked,
      'manual_review' => l.emailStatusReview,
      'superseded' => l.emailStatusSuperseded,
      'bounced' => l.emailStatusBounced,
      'complained' => l.emailStatusComplained,
      _ => l.emailStatusFailed,
    };

String verificationActivityLabel(AppLocalizations l, String? status) =>
    switch (status) {
      'approved' => l.emailActivityApproved,
      'rejected' => l.emailActivityRejected,
      'changes_requested' => l.emailActivityChanges,
      _ => l.emailActivityPending,
    };

/// This checks the identity provider, never the business contact form. The
/// application remains persisted while the owner verifies their address.
class VerificationEmailNotice extends StatefulWidget {
  const VerificationEmailNotice({super.key});
  @override
  State<VerificationEmailNotice> createState() =>
      _VerificationEmailNoticeState();
}

class _VerificationEmailNoticeState extends State<VerificationEmailNotice> {
  final email = TextEditingController();
  bool busy = false;
  String? message;
  DateTime? lastSent;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> act(bool check) async {
    if (busy) return;
    final l = AppLocalizations.of(context);
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (check) {
        await auth.currentUser?.reload();
        if (auth.currentUser?.emailVerified != true) {
          if (mounted) setState(() => message = l.emailVerifyStill);
          return;
        }
        await auth.currentUser?.getIdToken(true);
        await LocalMediaClient.shared.socialRequest(
          '/v1/business/email/resolve',
          {},
        );
      } else {
        if (lastSent != null &&
            DateTime.now().difference(lastSent!) < const Duration(minutes: 1)) {
          setState(() => message = l.emailVerifySent);
          return;
        }
        await auth.setLanguageCode(
          Localizations.localeOf(context).languageCode,
        );
        final user = auth.currentUser;
        if (user == null) throw StateError('Signed out');
        if (user.email == null) {
          final address = email.text.trim();
          if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
            setState(() => message = l.emailVerifyError);
            return;
          }
          await user.verifyBeforeUpdateEmail(address);
        } else {
          await user.sendEmailVerification();
        }
        lastSent = DateTime.now();
        if (mounted) setState(() => message = l.emailVerifySent);
      }
    } catch (_) {
      if (mounted) setState(() => message = l.emailVerifyError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.userChanges(),
    initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      final user = snapshot.data;
      if (user == null || user.emailVerified) return const SizedBox.shrink();
      final l = AppLocalizations.of(context);
      return Card(
        margin: const EdgeInsets.only(bottom: 18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandIcon(Icons.mark_email_unread_outlined),
              const SizedBox(height: 10),
              Text(
                l.emailVerifyTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(l.emailVerifyBody),
              if (user.email == null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(labelText: l.emailVerifyNew),
                    onSubmitted: (_) => act(false),
                  ),
                )
              else
                Text(user.email!, textDirection: TextDirection.ltr),
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(message!),
                ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => act(false),
                    child: Text(l.emailVerifySend),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => act(true),
                    child: Text(l.emailVerifyCheck),
                  ),
                ],
              ),
              if (busy) const InlineLoading(),
            ],
          ),
        ),
      );
    },
  );
}

class EmailDeliveryScreen extends StatefulWidget {
  const EmailDeliveryScreen({super.key});
  @override
  State<EmailDeliveryScreen> createState() => _EmailDeliveryScreenState();
}

class _EmailDeliveryScreenState extends State<EmailDeliveryScreen> {
  int limit = 50;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.emailDelivery)),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        // Firestore rules independently require the administrator custom claim.
        stream: FirebaseFirestore.instance
            .collection('businessEmailOutbox')
            .orderBy('createdAt', descending: true)
            .limit(limit)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final records = snapshot.data!.docs;
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(l.emailDeliveryInfo),
              const SizedBox(height: 18),
              if (records.isEmpty) Text(l.emailNoRecords),
              for (final record in records)
                Card(
                  child: ExpansionTile(
                    title: Text(
                      record.data()['snapshot']?['restaurantName'] ??
                          record.data()['applicationId'] ??
                          '',
                    ),
                    subtitle: Text(
                      deliveryStatusLabel(l, record.data()['status']),
                    ),
                    childrenPadding: const EdgeInsets.all(16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(switch (record.data()['type']) {
                        'business_verification_admin_pending' =>
                          l.emailTypeAdmin,
                        'business_verification_owner_pending' =>
                          l.emailTypePending,
                        'business_verification_approved' => l.emailTypeApproved,
                        'business_verification_rejected' => l.emailTypeRejected,
                        'business_verification_changes_requested' =>
                          l.emailTypeChanges,
                        _ => l.emailStatusSuperseded,
                      }),
                      SelectableText(
                        record.id,
                        textDirection: TextDirection.ltr,
                      ),
                      if (record.data()['recipient'] != null)
                        SelectableText(
                          record.data()['recipient'],
                          textDirection: TextDirection.ltr,
                        ),
                      Text(
                        '${l.emailAttempts}: ${record.data()['attempts'] ?? 0}',
                      ),
                      if (record.data()['providerMessageId'] != null)
                        SelectableText(
                          '${l.emailProviderId}: ${record.data()['providerMessageId']}',
                        ),
                      if (record.data()['lastErrorCategory'] != null)
                        SelectableText(record.data()['lastErrorCategory']),
                    ],
                  ),
                ),
              if (records.length == limit && limit < 200)
                TextButton(
                  onPressed: () => setState(() => limit += 50),
                  child: Text(l.bizLoadMore),
                ),
            ],
          );
        },
      ),
    );
  }
}
