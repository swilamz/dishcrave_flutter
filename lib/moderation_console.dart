import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'menu_recognition.dart' show menuDigits;
import 'post_widgets.dart';
import 'restaurant_coordinates.dart';
import 'safety_report.dart' show restaurantCorrectionReasons;
import 'social_store.dart';
import 'widgets.dart';

Map<String, String> _types(AppLocalizations l) => {
  'post': l.modPost,
  'comment': l.modComment,
  'profile': l.profile,
  'restaurant': l.bizProfile,
  'restaurant_review': l.modRestaurantReview,
  'item_review': l.modItemReview,
};

Map<String, String> _reasons(AppLocalizations l) => {
  'spam': l.safetyReasonSpam,
  'harassment': l.safetyReasonHarassment,
  'hate': l.safetyReasonHate,
  'sexual': l.safetyReasonSexual,
  'violence': l.safetyReasonViolence,
  'impersonation': l.safetyReasonImpersonation,
  'misleading_business': l.safetyReasonBusiness,
  'fake_review': l.safetyReasonReview,
  'privacy': l.safetyReasonPrivacy,
  'other': l.safetyReasonOther,
  ...restaurantCorrectionReasons(l),
};

Map<String, String> _statuses(AppLocalizations l) => {
  'pending': l.modPending,
  'dismissed': l.modDismissed,
  'resolved': l.modResolved,
};

String _action(AppLocalizations l, String value) => switch (value) {
  'dismiss' => l.modDismiss,
  'resolve' => l.modResolve,
  'hide' => l.modHide,
  'restore' => l.modRestore,
  'approve_correction' => l.correctionApprove,
  'reject_correction' => l.correctionReject,
  _ => value,
};

String _message(AppLocalizations l, Object error) => switch (error) {
  MediaFailure(code: 'moderation_access_denied') => l.modAccessRequired,
  MediaFailure(code: 'moderation_stale') => l.modCaseChanged,
  MediaFailure(code: 'moderation_invalid_correction') =>
    l.correctionEvidenceInvalid,
  _ => l.modRequestFailed,
};

String _date(AppLocalizations l, Object? value) => value is num
    ? DateFormat.yMMMd(l.localeName)
          .add_jm()
          .format(DateTime.fromMillisecondsSinceEpoch(value.toInt()))
    : '';

Map<String, String> _availability(AppLocalizations l) => {
  'operating': l.correctionOperating,
  'temporarily_closed': l.correctionTemporarilyClosed,
  'permanently_closed': l.correctionPermanentlyClosed,
};

class ModerationConsole extends StatefulWidget {
  const ModerationConsole({
    super.key,
    required this.media,
    required this.viewerUid,
  });
  final LocalMediaClient media;
  final String viewerUid;

  @override
  State<ModerationConsole> createState() => _ModerationConsoleState();
}

class _ModerationConsoleState extends State<ModerationConsole> {
  Map<String, String> filters = {'status': 'pending'};
  List<Map<String, dynamic>> rows = [];
  String? next;
  Object? error;
  bool busy = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool append = false}) async {
    final cursor = append ? next : null;
    if (append && (busy || cursor == null)) return;
    final request = ++generation;
    setState(() {
      busy = true;
      error = null;
      if (!append) {
        next = null;
        rows = [];
      }
    });
    try {
      final page = await widget.media.socialRequest(
        '/v1/safety/moderation/query',
        {...filters, 'after': ?cursor},
        expectedUid: widget.viewerUid,
      );
      if (!mounted || request != generation) return;
      setState(() {
        rows = [
          ...rows,
          ...(page['cases'] as List).cast<Map<String, dynamic>>(),
        ];
        next = page['next'] as String?;
      });
    } catch (failure) {
      if (mounted && request == generation) setState(() => error = failure);
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  Future<void> selectFilters() async {
    final selected = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ModerationFilters(initial: filters),
    );
    if (mounted && selected != null) {
      filters = selected;
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.maybeOf(context);
    if (store != null && store.profileUserId != widget.viewerUid) {
      return Scaffold(
        appBar: AppBar(title: Text(l.modQueue)),
        body: Center(child: Text(l.modAccessRequired)),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(l.modQueue),
        actions: [
          IconButton(
            tooltip: l.modFilters,
            onPressed: selectFilters,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (busy) const InlineLoading(),
          if (error case final failure?)
            ListTile(
              title: Text(_message(l, failure)),
              trailing: TextButton(
                onPressed: () => load(append: rows.isNotEmpty),
                child: Text(l.retry),
              ),
            ),
          if (rows.isEmpty && !busy && error == null)
            Padding(padding: const EdgeInsets.all(24), child: Text(l.modEmpty)),
          for (final row in rows)
            ListTile(
              title: Text(_types(l)[row['target']['type']] ?? l.modCase),
              subtitle: Text(
                [
                  _reasons(l)[row['reason']] ?? '',
                  _statuses(l)[row['status']] ?? '',
                  _date(l, row['createdAt']),
                ].where((label) => label.isNotEmpty).join(' · '),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _ModerationCase(
                      id: row['id'] as String,
                      media: widget.media,
                      viewerUid: widget.viewerUid,
                    ),
                  ),
                );
                if (mounted) await load();
              },
            ),
          if (next != null && error == null)
            TextButton(
              onPressed: busy ? null : () => load(append: true),
              child: Text(l.bizLoadMore),
            ),
          if (!busy && error == null)
            TextButton(onPressed: load, child: Text(l.retry)),
        ],
      ),
    );
  }
}

class _ModerationFilters extends StatefulWidget {
  const _ModerationFilters({required this.initial});
  final Map<String, String> initial;
  @override
  State<_ModerationFilters> createState() => _ModerationFiltersState();
}

class _ModerationFiltersState extends State<_ModerationFilters> {
  late final filters = Map.of(widget.initial);

  Widget dropdown(String key, String label, Map<String, String> values) {
    final l = AppLocalizations.of(context);
    return DropdownButtonFormField<String>(
      initialValue: filters[key] ?? '',
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        DropdownMenuItem(value: '', child: Text(l.modAll)),
        for (final entry in values.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (value) => setState(() {
        if (value == null || value.isEmpty) {
          filters.remove(key);
        } else {
          filters[key] = value;
        }
      }),
    );
  }

  Future<void> range() async {
    final current = DateTime.now();
    final start = DateTime.tryParse(filters['from'] ?? '');
    final end = DateTime.tryParse(filters['through'] ?? '');
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: current,
      initialDateRange: start != null && end != null
          ? DateTimeRange(start: start, end: end)
          : null,
    );
    if (mounted && result != null) {
      setState(() {
        filters['from'] = DateFormat('yyyy-MM-dd', 'en').format(result.start);
        filters['through'] = DateFormat('yyyy-MM-dd', 'en').format(result.end);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.modFilters, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            dropdown('status', l.modStatus, _statuses(l)),
            const SizedBox(height: 12),
            dropdown('type', l.modContentType, _types(l)),
            const SizedBox(height: 12),
            dropdown('reason', l.modReason, _reasons(l)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.date_range_outlined),
              title: Text(l.modDates),
              subtitle: filters['from'] == null
                  ? null
                  : Text(
                      '${filters['from']} – ${filters['through']}',
                      textDirection: TextDirection.ltr,
                    ),
              onTap: range,
              trailing: filters['from'] == null
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      onPressed: () => setState(() {
                        filters.remove('from');
                        filters.remove('through');
                      }),
                      icon: const Icon(Icons.clear),
                    ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, filters),
              child: Text(l.modApplyFilters),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModerationCase extends StatefulWidget {
  const _ModerationCase({
    required this.id,
    required this.media,
    required this.viewerUid,
  });
  final String id, viewerUid;
  final LocalMediaClient media;

  @override
  State<_ModerationCase> createState() => _ModerationCaseState();
}

class _ModerationCaseState extends State<_ModerationCase> {
  String get endpoint => '/v1/safety/moderation/cases/${widget.id}';
  late Future<Map<String, dynamic>> details = fetch();
  Map<String, dynamic>? pending;
  Object? error;
  bool busy = false;

  Future<Map<String, dynamic>> fetch() => widget.media.socialRequest(
    endpoint,
    {},
    method: 'GET',
    expectedUid: widget.viewerUid,
  );

  Future<void> choose(
    String action,
    Map<String, dynamic> report, {
    bool applyCorrection = false,
  }) async {
    final Map<String, dynamic>? correction;
    final String? reason;
    if (applyCorrection) {
      final current = report['currentEvidence'] as Map<String, dynamic>;
      final result = await Navigator.push<_ReviewedChange>(
        context,
        MaterialPageRoute(
          builder: (_) => _CorrectionReview(
            restaurantId: report['target']['id'] as String,
            kind: report['applicableCorrectionKind'] as String,
            current: current,
            draft: pending,
          ),
        ),
      );
      reason = result?.reason;
      correction = result?.correction;
    } else {
      reason = await showDialog<String>(
        context: context,
        builder: (_) => _DecisionReason(action: action),
      );
      correction = null;
    }
    if (!mounted || reason == null) return;
    final store = SocialScope.maybeOf(context);
    if (store != null && store.profileUserId != widget.viewerUid) return;
    final random = Random.secure();
    pending = {
      'action': action,
      'reason': reason,
      'revision': report['revision'],
      if (action == 'hide' || action == 'approve_correction')
        'subjectVersion': report['subjectVersion'],
      'correction': ?correction,
      'requestId': List.generate(
        24,
        (_) => random.nextInt(16).toRadixString(16),
      ).join(),
    };
    await decide();
  }

  Future<void> decide() async {
    if (busy || pending == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.media.socialRequest(
        '$endpoint/decision',
        pending!,
        expectedUid: widget.viewerUid,
      );
      if (!mounted) return;
      setState(() {
        pending = null;
        details = fetch();
      });
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        error = failure;
        if (failure is MediaFailure && failure.code == 'moderation_stale') {
          pending = null;
          details = fetch();
        }
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openPublishedPost(String id) async {
    final store = SocialScope.read(context);
    final l = AppLocalizations.of(context);
    try {
      final post = await store.remotePosts?.loadPost(id);
      if (!mounted || store.profileUserId != widget.viewerUid) return;
      if (post == null) {
        notice(context, l.feedPostUnavailable);
      } else {
        openPost(context, post);
      }
    } catch (_) {
      if (mounted) notice(context, l.modRequestFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.maybeOf(context);
    if (store != null && store.profileUserId != widget.viewerUid) {
      return Scaffold(
        appBar: AppBar(title: Text(l.modCase)),
        body: Center(child: Text(l.modAccessRequired)),
      );
    }
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l.modCase)),
        body: FutureBuilder<Map<String, dynamic>>(
          future: details,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  child: Text('${_message(l, snapshot.error!)} ${l.retry}'),
                  onPressed: () => setState(() => details = fetch()),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final report = snapshot.data!;
            final target = report['target'] as Map<String, dynamic>;
            final evidence = report['evidence'] as Map<String, dynamic>;
            final current = report['currentEvidence'] as Map<String, dynamic>?;
            final media =
                (evidence['mediaIds'] as List?)?.whereType<String>() ??
                const <String>[];
            final actions = (report['actions'] as List).whereType<String>();
            final canApply =
                actions.contains('approve_correction') &&
                const {
                  'pin',
                  'availability',
                  'hours',
                }.contains(report['applicableCorrectionKind']) &&
                current?['address'] is String &&
                (current!['address'] as String).isNotEmpty;
            final invalidCorrection =
                error is MediaFailure &&
                (error as MediaFailure).code == 'moderation_invalid_correction';
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  _types(l)[target['type']] ?? l.modCase,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(_reasons(l)[report['reason']] ?? ''),
                Text(_statuses(l)[report['status']] ?? ''),
                Text(switch (report['contentState']) {
                  'active' => l.modPublishedContent,
                  'hidden' => l.modHiddenContent,
                  _ => l.modUnavailableContent,
                }),
                const SizedBox(height: 16),
                if (report['explanation'] case final String description
                    when description.isNotEmpty)
                  _Evidence(
                    label: l.modReporterExplanation,
                    data: {'text': description},
                  ),
                _Evidence(label: l.modOriginalEvidence, data: evidence),
                if (media.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in media)
                        _EvidencePhoto(
                          key: ValueKey(id),
                          media: widget.media,
                          caseId: widget.id,
                          mediaId: id,
                          viewerUid: widget.viewerUid,
                        ),
                    ],
                  ),
                if (current != null)
                  _Evidence(label: l.modCurrentEvidence, data: current),
                if (report['contentState'] == 'active' &&
                    target['type'] == 'post')
                  TextButton(
                    onPressed: () => openPublishedPost(target['id'] as String),
                    child: Text(l.modOpenPost),
                  ),
                const SizedBox(height: 12),
                if (snapshot.connectionState != ConnectionState.done || busy)
                  const InlineLoading(),
                if (error case final failure?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _message(l, failure),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (pending != null && !busy)
                  FilledButton(
                    onPressed: invalidCorrection && canApply
                        ? () => choose(
                            'approve_correction',
                            report,
                            applyCorrection: true,
                          )
                        : decide,
                    child: Text(
                      invalidCorrection && canApply
                          ? l.correctionEditChange
                          : l.retry,
                    ),
                  )
                else if (snapshot.connectionState == ConnectionState.done)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (canApply)
                        FilledButton(
                          onPressed: busy
                              ? null
                              : () => choose(
                                  'approve_correction',
                                  report,
                                  applyCorrection: true,
                                ),
                          child: Text(l.correctionApplyVerified),
                        ),
                      for (final action in actions)
                        OutlinedButton(
                          onPressed: busy ? null : () => choose(action, report),
                          child: Text(_action(l, action)),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                Text(
                  l.modHistory,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if ((report['history'] as List).isEmpty) Text(l.modNoDecisions),
                for (final decision in report['history'] as List)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      decision['correction'] == null
                          ? _action(l, decision['action'] as String)
                          : l.correctionVerifiedApplied,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${decision['reason']}\n${_date(l, decision['createdAt'])} · ${decision['actorUid']}',
                        ),
                        if (decision['correction']
                            case final Map<String, dynamic> audit) ...[
                          _Evidence(
                            label: l.modOriginalEvidence,
                            data: audit['before'] as Map<String, dynamic>,
                          ),
                          _Evidence(
                            label: l.modCurrentEvidence,
                            data: audit['after'] as Map<String, dynamic>,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.label, required this.data});
  final String label;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final values = data.entries
        .where(
          (entry) => [
            'name',
            'handle',
            'address',
            'text',
            'rating',
            'latitude',
            'longitude',
            'hours',
            'restaurantAvailability',
          ].contains(entry.key),
        )
        .where((entry) => entry.value != null)
        .map(
          (entry) => switch (entry.key) {
            'latitude' => '${l.correctionLatitude} ${entry.value}',
            'longitude' => '${l.correctionLongitude} ${entry.value}',
            'restaurantAvailability' => _availability(l)[entry.value] ?? '',
            _ => entry.value.toString(),
          },
        )
        .where((value) => value.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          if (values.isNotEmpty) SelectableText(values.join('\n')),
        ],
      ),
    );
  }
}

class _EvidencePhoto extends StatefulWidget {
  const _EvidencePhoto({
    super.key,
    required this.media,
    required this.caseId,
    required this.mediaId,
    required this.viewerUid,
  });
  final LocalMediaClient media;
  final String caseId, mediaId, viewerUid;
  @override
  State<_EvidencePhoto> createState() => _EvidencePhotoState();
}

class _EvidencePhotoState extends State<_EvidencePhoto> {
  late final request = widget.media.moderationThumbnail(
    widget.caseId,
    widget.mediaId,
    widget.viewerUid,
  );
  @override
  void dispose() {
    request.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: request.bytes,
    builder: (context, snapshot) => SizedBox.square(
      dimension: 96,
      child: snapshot.hasData
          ? Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              semanticLabel: AppLocalizations.of(context).modOriginalEvidence,
            )
          : snapshot.hasError
          ? Tooltip(
              message: AppLocalizations.of(context).modEvidenceUnavailable,
              child: const Icon(Icons.broken_image_outlined),
            )
          : const Center(child: CircularProgressIndicator()),
    ),
  );
}

typedef _ReviewedChange = ({String reason, Map<String, dynamic> correction});

class _CorrectionReview extends StatefulWidget {
  const _CorrectionReview({
    required this.restaurantId,
    required this.kind,
    required this.current,
    this.draft,
  });

  final String restaurantId, kind;
  final Map<String, dynamic> current;
  final Map<String, dynamic>? draft;

  @override
  State<_CorrectionReview> createState() => _CorrectionReviewState();
}

class _CorrectionReviewState extends State<_CorrectionReview> {
  final form = GlobalKey<FormState>();
  late final draft = widget.draft?['correction'] as Map<String, dynamic>?;
  late final latitude = TextEditingController(
    text: draft?['latitude']?.toString(),
  );
  late final longitude = TextEditingController(
    text: draft?['longitude']?.toString(),
  );
  late final hours = TextEditingController(text: draft?['hours'] as String?);
  late final source = TextEditingController(
    text: draft?['sourceUrl'] as String?,
  );
  late final reason = TextEditingController(
    text: widget.draft?['reason'] as String?,
  );
  late String? sourceType = draft?['sourceType'] as String?;
  late String? confidence = draft?['confidence'] as String?;
  late String? availability = draft?['availability'] as String?;
  late DateTime? checked = DateTime.tryParse(
    draft?['checkedAt'] as String? ?? '',
  );
  bool verified = false;

  @override
  void dispose() {
    for (final controller in [latitude, longitude, hours, source, reason]) {
      controller.dispose();
    }
    super.dispose();
  }

  double? coordinate(String text) =>
      text.contains('٬') ? null : double.tryParse(menuDigits(text).trim());

  RestaurantCoordinates? get position => RestaurantCoordinates.parse(
    coordinate(latitude.text),
    coordinate(longitude.text),
  );

  void submit() {
    final errors = form.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      Scrollable.ensureVisible(errors.first.context, alignment: .15);
      return;
    }
    FocusScope.of(context).unfocus();
    final change = (
      reason: reason.text.trim(),
      correction: <String, dynamic>{
        'kind': widget.kind,
        'restaurantId': widget.restaurantId,
        'address': widget.current['address'],
        'verified': true,
        'sourceUrl': source.text.trim(),
        'checkedAt': DateFormat('yyyy-MM-dd', 'en').format(checked!),
        'sourceType': sourceType!,
        'confidence': confidence!,
        if (widget.kind == 'pin') ...{
          'latitude': position!.latitude,
          'longitude': position!.longitude,
        },
        if (widget.kind == 'hours') 'hours': hours.text.trim(),
        if (widget.kind == 'availability') 'availability': availability!,
      },
    );
    Navigator.pop(context, change);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final coordinateKeyboard = const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );

    String? requiredText(String? value) =>
        (value?.trim().isNotEmpty ?? false) ? null : l.correctionRequired;

    Widget select(
      String label,
      String? value,
      Map<String, String> options,
      ValueChanged<String?> changed,
    ) => DropdownButtonFormField<String>(
      decoration: InputDecoration(labelText: label),
      initialValue: value,
      isExpanded: true,
      items: [
        for (final entry in options.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(entry.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: changed,
      validator: requiredText,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.correctionApplyVerified)),
      body: SafeArea(
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: _Evidence(
                      label: l.correctionCurrentListing,
                      data: widget.current,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (widget.kind == 'pin') ...[
                  TextFormField(
                    controller: latitude,
                    textDirection: TextDirection.ltr,
                    keyboardType: coordinateKeyboard,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l.correctionLatitude,
                    ),
                    validator: (_) => position == null
                        ? l.correctionInvalidCoordinates
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: longitude,
                    textDirection: TextDirection.ltr,
                    keyboardType: coordinateKeyboard,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l.correctionLongitude,
                    ),
                    validator: (_) => position == null
                        ? l.correctionInvalidCoordinates
                        : null,
                  ),
                ] else if (widget.kind == 'hours')
                  TextFormField(
                    controller: hours,
                    maxLength: 400,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l.correctionUpdatedHours,
                    ),
                    validator: requiredText,
                  )
                else
                  select(
                    l.correctionOperatingStatus,
                    availability,
                    _availability(l),
                    (value) => availability = value,
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: source,
                  maxLength: 1000,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: l.correctionEvidenceUrl,
                  ),
                  validator: (value) {
                    final url = Uri.tryParse(value?.trim() ?? '');
                    return url != null &&
                            url.scheme == 'https' &&
                            url.host.isNotEmpty &&
                            url.userInfo.isEmpty
                        ? null
                        : l.correctionInvalidUrl;
                  },
                ),
                const SizedBox(height: 12),
                select(l.correctionSourceType, sourceType, {
                  'official_locator': l.correctionSourceOfficial,
                  'owner_details': l.correctionSourceOwner,
                  'licensed_map': l.correctionSourceMap,
                  'field_check': l.correctionSourceField,
                }, (value) => sourceType = value),
                const SizedBox(height: 12),
                select(l.correctionConfidence, confidence, {
                  'high': l.correctionConfidenceHigh,
                  'medium': l.correctionConfidenceMedium,
                }, (value) => confidence = value),
                FormField<DateTime>(
                  initialValue: checked,
                  validator: (value) =>
                      value == null ? l.correctionRequired : null,
                  builder: (field) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(l.correctionDateChecked),
                    subtitle: field.errorText != null
                        ? Text(
                            field.errorText!,
                            style: TextStyle(color: colors.error),
                          )
                        : checked == null
                        ? null
                        : Text(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(checked!),
                          ),
                    onTap: () async {
                      final now = DateTime.now().toUtc();
                      final date = await showDatePicker(
                        context: context,
                        initialDate: checked,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(now.year, now.month, now.day),
                      );
                      if (mounted && date != null) {
                        checked = date;
                        field.didChange(date);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: reason,
                  maxLength: 300,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: l.modDecisionReason),
                  validator: (value) => (value?.trim().length ?? 0) >= 3
                      ? null
                      : l.correctionReasonRequired,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: verified,
                  onChanged: (value) =>
                      setState(() => verified = value ?? false),
                  title: Text(l.correctionAttestation),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: verified ? submit : null,
                  child: Text(l.correctionApplyVerified),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DecisionReason extends StatefulWidget {
  const _DecisionReason({required this.action});
  final String action;
  @override
  State<_DecisionReason> createState() => _DecisionReasonState();
}

class _DecisionReasonState extends State<_DecisionReason> {
  final reason = TextEditingController();
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(_action(l, widget.action)),
      scrollable: true,
      content: TextField(
        controller: reason,
        maxLength: 300,
        maxLines: 3,
        decoration: InputDecoration(labelText: l.modDecisionReason),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: reason.text.trim().length < 3
              ? null
              : () => Navigator.pop(context, reason.text.trim()),
          child: Text(l.modConfirm),
        ),
      ],
    );
  }
}
