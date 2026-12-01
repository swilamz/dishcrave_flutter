import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'product_telemetry.dart';
import 'social_store.dart';
import 'widgets.dart';

enum ReportType {
  post('post'),
  comment('comment'),
  profile('profile'),
  restaurant('restaurant'),
  restaurantReview('restaurant_review'),
  itemReview('item_review');

  const ReportType(this.key);
  final String key;
}

class ReportTarget {
  const ReportTarget._(
    this.type,
    this.id, {
    this.postId,
    this.restaurantId,
    this.itemId,
  });
  const ReportTarget.post(String id) : this._(ReportType.post, id);
  const ReportTarget.comment(String id, String postId)
    : this._(ReportType.comment, id, postId: postId);
  const ReportTarget.profile(String id) : this._(ReportType.profile, id);
  const ReportTarget.restaurant(String id) : this._(ReportType.restaurant, id);
  const ReportTarget.restaurantReview(String id, String restaurantId)
    : this._(ReportType.restaurantReview, id, restaurantId: restaurantId);
  const ReportTarget.itemReview(String id, String restaurantId, String itemId)
    : this._(
        ReportType.itemReview,
        id,
        restaurantId: restaurantId,
        itemId: itemId,
      );

  final ReportType type;
  final String id;
  final String? postId, restaurantId, itemId;

  Map<String, String> toJson() => {
    'type': type.key,
    'id': id,
    if (postId case final String id) 'postId': id,
    if (restaurantId case final String id) 'restaurantId': id,
    if (itemId case final String id) 'itemId': id,
  };
}

enum _SafetyAction { report, block }

const _selfReportNotAllowed = 'self_report_not_allowed';
const _reportAccountChanged = 'report_account_changed';
const _reportIdentityUnavailable = 'report_identity_unavailable';

Map<String, String> restaurantCorrectionReasons(AppLocalizations l) => {
  'correction_address': l.correctionAddress,
  'correction_pin': l.correctionPin,
  'correction_closed': l.correctionClosed,
  'correction_hours': l.correctionHours,
  'correction_menu': l.correctionMenu,
  'correction_price': l.correctionPrice,
  'correction_duplicate': l.correctionDuplicate,
  'correction_branch': l.correctionBranch,
  'correction_contact': l.correctionContact,
};

Future<void> suggestRestaurantCorrection(
  BuildContext context,
  String restaurantId, {
  LocalMediaClient? media,
}) async {
  final store = SocialScope.of(context);
  final uid = store.profileUserId;
  final client = media ?? LocalMediaClient.shared;
  if (uid == null || store.profileResolving || client.userId != uid) {
    notice(context, AppLocalizations.of(context).correctionSignIn);
    return;
  }
  final session = store.accountSessionVersion;
  final eligibility = ValueNotifier<String?>(null);
  void refresh() {
    if (store.accountSessionVersion != session ||
        store.profileUserId != uid ||
        client.userId != uid) {
      eligibility.value = _reportAccountChanged;
    }
  }

  void check() {
    refresh();
    if (eligibility.value case final code?) {
      throw MediaFailure('Account changed.', code: code);
    }
  }

  store.addListener(refresh);
  try {
    await showSafetyReport(
      context,
      ReportType.restaurant,
      (reason, explanation) async {
        check();
        final result = await client.socialRequest(
          '/v1/safety/reports',
          {
            'target': ReportTarget.restaurant(restaurantId).toJson(),
            'reason': reason,
            'explanation': explanation,
          },
          expectedUid: uid,
          checkSession: check,
        );
        check();
        if (result['received'] != true) {
          throw const MediaFailure('Invalid report acknowledgement.');
        }
        ProductTelemetry.instance.log(ProductEvent.correctionSubmitted);
      },
      eligibility: eligibility,
      correction: true,
    );
  } finally {
    store.removeListener(refresh);
    eligibility.dispose();
  }
}

class SafetyReportMenu extends StatelessWidget {
  const SafetyReportMenu({
    super.key,
    required this.target,
    required this.media,
    required this.viewerUid,
    this.authorUid,
    this.authorRestaurantId,
    this.onBlock,
  });

  final ReportTarget target;
  final LocalMediaClient media;
  final String viewerUid;
  final String? authorUid, authorRestaurantId;
  final Future<void> Function()? onBlock;

  // Reviews and comments belong to their own authors. Neither a parent nor a
  // restaurant tag establishes business authorship for a report target.
  String? get _subjectUid =>
      target.type == ReportType.profile ? target.id : authorUid;
  String? get _businessId =>
      target.type == ReportType.restaurant ? target.id : authorRestaurantId;

  String? _restriction(SocialStore store) {
    if (_subjectUid == viewerUid) return _selfReportNotAllowed;
    final businessId = _businessId;
    final businessAuthored = businessId?.isNotEmpty == true;
    if (target.id.isEmpty ||
        (!businessAuthored && _subjectUid?.isNotEmpty != true)) {
      return 'report_target_unavailable';
    }
    if (businessAuthored) {
      if (!store.hasCurrentBusinessMemberships(viewerUid)) {
        return _reportIdentityUnavailable;
      }
      if (store.managedBusiness(businessId) != null) {
        return _selfReportNotAllowed;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.maybeOf(context);
    if (store == null ||
        store.profileUserId != viewerUid ||
        store.profileResolving) {
      return const SizedBox.shrink();
    }
    final canReport = _restriction(store) == null;
    final canBlock =
        onBlock != null &&
        _subjectUid?.isNotEmpty == true &&
        _subjectUid != viewerUid &&
        _businessId?.isNotEmpty != true;
    if (!canReport && !canBlock) return const SizedBox.shrink();

    final session = store.accountSessionVersion;
    return PopupMenuButton<_SafetyAction>(
      key: ValueKey((
        viewerUid,
        session,
        target.type,
        target.id,
        target.postId,
        target.restaurantId,
        target.itemId,
      )),
      tooltip: AppLocalizations.of(context).safetyMoreActions,
      icon: const Icon(Icons.more_horiz, size: 20),
      itemBuilder: (context) => [
        if (canReport)
          PopupMenuItem(
            value: _SafetyAction.report,
            child: Text(AppLocalizations.of(context).safetyReport),
          ),
        if (canBlock)
          PopupMenuItem(
            value: _SafetyAction.block,
            child: Text(AppLocalizations.of(context).safetyBlock),
          ),
      ],
      onSelected: (action) => switch (action) {
        _SafetyAction.report => _showContentReport(context, store, session),
        _SafetyAction.block => onBlock?.call(),
      },
    );
  }

  Future<void> _showContentReport(
    BuildContext context,
    SocialStore store,
    int session,
  ) async {
    String? restriction() {
      if (store.accountSessionVersion != session ||
          store.profileUserId != viewerUid ||
          media.userId != viewerUid) {
        return _reportAccountChanged;
      }
      return _restriction(store);
    }

    final initial = restriction();
    if (initial != null) {
      notice(context, _reportError(AppLocalizations.of(context), initial));
      return;
    }
    final eligibility = ValueNotifier<String?>(null);
    void refreshEligibility() {
      if (eligibility.value != _reportAccountChanged) {
        eligibility.value = restriction();
      }
    }

    void checkEligibility() {
      refreshEligibility();
      if (eligibility.value case final code?) {
        throw MediaFailure('Report is unavailable.', code: code);
      }
    }

    store.addListener(refreshEligibility);
    try {
      await showSafetyReport(context, target.type, (reason, explanation) async {
        checkEligibility();
        final Map<String, dynamic> result;
        try {
          result = await media.socialRequest(
            '/v1/safety/reports',
            {
              'target': target.toJson(),
              'reason': reason,
              if (explanation.isNotEmpty) 'explanation': explanation,
            },
            expectedUid: viewerUid,
            checkSession: checkEligibility,
          );
        } finally {
          refreshEligibility();
        }
        if (result['received'] != true) {
          throw const MediaFailure('Invalid report acknowledgement.');
        }
        if (eligibility.value == _reportAccountChanged) {
          throw const MediaFailure(
            'Account changed.',
            code: _reportAccountChanged,
          );
        }
      }, eligibility: eligibility);
    } finally {
      store.removeListener(refreshEligibility);
      eligibility.dispose();
    }
  }
}

String _reportError(AppLocalizations l, String code) => switch (code) {
  _selfReportNotAllowed => l.safetyReportOwnContent,
  _reportAccountChanged => l.safetyBlockAccountChanged,
  _reportIdentityUnavailable => l.safetyReportIdentityUnavailable,
  'report_limit' => l.safetyReportLimit,
  'report_throttled' => l.safetyReportThrottled,
  'report_target_unavailable' => l.safetyReportUnavailable,
  _ => l.safetyReportFailure,
};

Future<void> showSafetyReport(
  BuildContext context,
  ReportType type,
  Future<void> Function(String reason, String explanation) submit, {
  ValueListenable<String?>? eligibility,
  bool correction = false,
}) async {
  final received = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => eligibility == null
        ? _ReportSheet(type: type, submit: submit, correction: correction)
        : ValueListenableBuilder<String?>(
            valueListenable: eligibility,
            builder: (_, restriction, _) => _ReportSheet(
              type: type,
              submit: submit,
              restriction: restriction,
              correction: correction,
            ),
          ),
  );
  if (context.mounted && received == true) {
    final l = AppLocalizations.of(context);
    notice(context, correction ? l.correctionReceived : l.safetyReportReceived);
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.type,
    required this.submit,
    this.restriction,
    required this.correction,
  });
  final ReportType type;
  final Future<void> Function(String, String) submit;
  final String? restriction;
  final bool correction;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final explanation = TextEditingController();
  String? reason, errorCode;
  bool busy = false;
  bool get canSend =>
      !busy &&
      reason != null &&
      (!widget.correction || explanation.text.trim().length >= 3) &&
      widget.restriction == null &&
      errorCode != _selfReportNotAllowed;

  @override
  void dispose() {
    explanation.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final selected = reason;
    if (!canSend || selected == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      errorCode = null;
    });
    try {
      await widget.submit(selected, explanation.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        busy = false;
        errorCode = error is MediaFailure ? error.code ?? '' : '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final options = widget.correction
        ? restaurantCorrectionReasons(l)
        : {
            'spam': l.safetyReasonSpam,
            if (widget.type != ReportType.restaurant) ...{
              'harassment': l.safetyReasonHarassment,
              'hate': l.safetyReasonHate,
              'sexual': l.safetyReasonSexual,
              'violence': l.safetyReasonViolence,
            },
            if (widget.type == ReportType.profile ||
                widget.type == ReportType.restaurant)
              'impersonation': l.safetyReasonImpersonation,
            if (widget.type == ReportType.restaurant)
              'misleading_business': l.safetyReasonBusiness,
            if (widget.type == ReportType.restaurantReview ||
                widget.type == ReportType.itemReview)
              'fake_review': l.safetyReasonReview,
            'privacy': l.safetyReasonPrivacy,
            'other': l.safetyReasonOther,
          };
    final title = widget.correction
        ? l.correctionTitle
        : switch (widget.type) {
            ReportType.post => l.safetyReportPost,
            ReportType.comment => l.safetyReportComment,
            ReportType.profile => l.safetyReportProfile,
            ReportType.restaurant => l.safetyReportRestaurant,
            ReportType.restaurantReview ||
            ReportType.itemReview => l.safetyReportReview,
          };
    final error = switch (widget.restriction ?? errorCode) {
      final code? => _reportError(l, code),
      null => null,
    };
    return PopScope(
      canPop: !busy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleLarge),
                    ),
                    IconButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  widget.correction
                      ? l.correctionPrivacy
                      : l.safetyReportPrivacy,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                if (widget.correction)
                  DropdownButtonFormField<String>(
                    initialValue: reason,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.correctionSelect),
                    items: [
                      for (final option in options.entries)
                        DropdownMenuItem(
                          value: option.key,
                          child: Text(option.value),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => reason = value),
                  )
                else
                  RadioGroup<String>(
                    groupValue: reason,
                    onChanged: (value) => setState(() => reason = value),
                    child: Column(
                      children: [
                        for (final option in options.entries)
                          RadioListTile<String>(
                            value: option.key,
                            enabled: !busy,
                            contentPadding: EdgeInsets.zero,
                            title: Text(option.value),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: explanation,
                  enabled: !busy,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: widget.correction ? (_) => setState(() {}) : null,
                  decoration: InputDecoration(
                    labelText: widget.correction
                        ? l.correctionExplanation
                        : l.safetyReportExplanation,
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: canSend ? send : null,
                  child: busy
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Flexible(child: Text(l.safetyReportSending)),
                          ],
                        )
                      : Text(
                          widget.correction
                              ? l.correctionSend
                              : l.safetySendReport,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
