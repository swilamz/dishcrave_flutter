import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'post_widgets.dart';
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
  _ => l.modRequestFailed,
};

String _date(AppLocalizations l, Object? value) => value is num
    ? DateFormat.yMMMd(l.localeName)
          .add_jm()
          .format(DateTime.fromMillisecondsSinceEpoch(value.toInt()))
    : '';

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
          if (busy) const LinearProgressIndicator(),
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

  Future<void> choose(String action, Map<String, dynamic> report) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _DecisionReason(action: action),
    );
    if (!mounted || reason == null) return;
    final random = Random.secure();
    pending = {
      'action': action,
      'reason': reason,
      'revision': report['revision'],
      if (action == 'hide' || action == 'approve_correction')
        'subjectVersion': report['subjectVersion'],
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
                  const LinearProgressIndicator(),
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
                  FilledButton(onPressed: decide, child: Text(l.retry))
                else if (snapshot.connectionState == ConnectionState.done)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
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
                    title: Text(_action(l, decision['action'] as String)),
                    subtitle: Text(
                      '${decision['reason']}\n${_date(l, decision['createdAt'])} · ${decision['actorUid']}',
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
    final values = data.entries
        .where(
          (entry) => [
            'name',
            'handle',
            'address',
            'text',
            'rating',
          ].contains(entry.key),
        )
        .map((entry) => entry.value.toString())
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
