import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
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

class SafetyReportMenu extends StatelessWidget {
  const SafetyReportMenu({
    super.key,
    required this.target,
    required this.media,
    required this.viewerUid,
    this.onBlock,
  });

  final ReportTarget target;
  final LocalMediaClient media;
  final String viewerUid;
  final Future<void> Function()? onBlock;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_SafetyAction>(
    tooltip: AppLocalizations.of(context).safetyMoreActions,
    icon: const Icon(Icons.more_horiz, size: 20),
    itemBuilder: (context) => [
      PopupMenuItem(
        value: _SafetyAction.report,
        child: Text(AppLocalizations.of(context).safetyReport),
      ),
      if (onBlock != null)
        PopupMenuItem(
          value: _SafetyAction.block,
          child: Text(AppLocalizations.of(context).safetyBlock),
        ),
    ],
    onSelected: (action) => switch (action) {
      _SafetyAction.report => showContentReport(
        context,
        target,
        media,
        viewerUid,
      ),
      _SafetyAction.block => onBlock?.call(),
    },
  );
}

Future<void> showContentReport(
  BuildContext context,
  ReportTarget target,
  LocalMediaClient media,
  String viewerUid,
) => showSafetyReport(context, target.type, (reason, explanation) async {
  final result = await media.socialRequest('/v1/safety/reports', {
    'target': target.toJson(),
    'reason': reason,
    if (explanation.isNotEmpty) 'explanation': explanation,
  }, expectedUid: viewerUid);
  if (result['received'] != true) {
    throw const MediaFailure('Invalid report acknowledgement.');
  }
});

Future<void> showSafetyReport(
  BuildContext context,
  ReportType type,
  Future<void> Function(String reason, String explanation) submit,
) async {
  final received = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _ReportSheet(type: type, submit: submit),
  );
  if (context.mounted && received == true) {
    notice(context, AppLocalizations.of(context).safetyReportReceived);
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.type, required this.submit});
  final ReportType type;
  final Future<void> Function(String, String) submit;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final explanation = TextEditingController();
  String? reason, errorCode;
  bool busy = false;

  @override
  void dispose() {
    explanation.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final selected = reason;
    if (busy || selected == null) return;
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
    final options = {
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
    final title = switch (widget.type) {
      ReportType.post => l.safetyReportPost,
      ReportType.comment => l.safetyReportComment,
      ReportType.profile => l.safetyReportProfile,
      ReportType.restaurant => l.safetyReportRestaurant,
      ReportType.restaurantReview ||
      ReportType.itemReview => l.safetyReportReview,
    };
    final error = switch (errorCode) {
      null => null,
      'report_limit' => l.safetyReportLimit,
      'report_throttled' => l.safetyReportThrottled,
      'report_target_unavailable' => l.safetyReportUnavailable,
      _ => l.safetyReportFailure,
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
                Text(l.safetyReportPrivacy, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 12),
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
                  decoration: InputDecoration(
                    labelText: l.safetyReportExplanation,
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
                  onPressed: busy || reason == null ? null : send,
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
                      : Text(l.safetySendReport),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
