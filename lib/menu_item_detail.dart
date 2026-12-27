import 'community_reads.dart';
import 'review_stars.dart';

import 'dart:math' show Random;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'inline_loading.dart';

import 'package:intl/intl.dart';

import 'business_menu_widgets.dart';
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'relative_time.dart';
import 'restaurant_picker.dart';
import 'restaurant_menu_provenance.dart';
import 'restaurant_profile_repository.dart';
import 'safety_report.dart';
import 'widgets.dart';

class MenuItemDetail extends StatefulWidget {
  const MenuItemDetail({
    super.key,
    required this.restaurantId,
    required this.itemId,
  });
  final String restaurantId, itemId;
  @override
  State<MenuItemDetail> createState() => _MenuItemDetailState();
}

class _MenuItemDetailState extends State<MenuItemDetail> {
  late final db =
      (SocialScope.maybeOf(context)?.remotePosts?.db ??
      FirebaseFirestore.instance);
  late final root = db.doc('restaurants/${widget.restaurantId}');
  late final restaurant = db
      .doc('publicRestaurants/${widget.restaurantId}')
      .snapshots();
  late final stats = root
      .collection('menuItemStats')
      .doc(widget.itemId)
      .snapshots();
  late final repository = FirestoreRestaurantProfileRepository(db: db);
  Future<RestaurantReviewSummary?>? customerSummary;
  (Object?, Object?, String?, int?)? summaryVersion;
  int limit = 10;
  late var reviews = queryReviews();
  Stream<CommunityPage> queryReviews() =>
      (SocialScope.maybeOf(context)?.remotePosts?.media ??
              LocalMediaClient.shared)
          .watchCommunity({
            'kind': 'menuItemReviews',
            'parent': widget.restaurantId,
            'item': widget.itemId,
            'limit': limit,
          });
  bool opening = false;

  String? reviewer(RestaurantProfileData restaurant) {
    final store = SocialScope.maybeOf(context);
    final uid = store == null
        ? LocalMediaClient.shared.userId
        : store.profileUserId;
    return uid != null &&
            store?.isBusinessContext != true &&
            store?.managedBusiness(restaurant.id) == null
        ? uid
        : null;
  }

  Future<void> write(RestaurantProfileData r) async {
    final uid = reviewer(r), l = AppLocalizations.of(context);
    if (uid == null || opening) return;
    setState(() => opening = true);
    try {
      final mine = await root
          .collection('menuItemReviews')
          .where('itemId', isEqualTo: widget.itemId)
          .where('uid', isEqualTo: uid)
          .limit(1)
          .get();
      if (!mounted || uid != reviewer(r)) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ItemReviewEditor(
          restaurantId: r.id,
          itemId: widget.itemId,
          initial: mine.docs.firstOrNull?.data(),
        ),
      );
    } catch (_) {
      if (mounted) notice(context, l.itemReviewError);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Widget _ratingSummary(AppLocalizations l, ColorScheme scheme) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: stats,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const InlineLoading();
          }
          final statsData = snapshot.data?.data();
          final store = SocialScope.maybeOf(context);
          final version = (
            statsData?['updatedAt'],
            statsData?['count'],
            store?.profileUserId,
            store?.accountSessionVersion,
          );
          if (customerSummary == null || summaryVersion != version) {
            summaryVersion = version;
            customerSummary = repository.reviewSummary(
              widget.restaurantId,
              itemId: widget.itemId,
            );
          }
          return FutureBuilder<RestaurantReviewSummary?>(
            key: ValueKey((version.$3, version.$4)),
            future: customerSummary,
            builder: (context, summary) {
              if (summary.connectionState == ConnectionState.waiting) {
                return const InlineLoading();
              }
              if (summary.hasError) {
                return TextButton(
                  onPressed: () => setState(() => customerSummary = null),
                  child: Text(l.reviewSummaryRetry),
                );
              }
              final result = summary.data;
              if (result == null) return Text(l.reviewSummaryUnavailable);
              final average = result.average;
              if (average == null) return Text(l.itemNoCustomerReviews);
              final score = NumberFormat('0.0', l.localeName).format(average);
              return Row(
                children: [
                  Icon(Icons.star, color: scheme.tertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.restaurantReviewAverage(score, result.count),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.itemReviews)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: restaurant,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text(l.bizLoadError));
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final r = RestaurantProfileData.public(
            widget.restaurantId,
            s.data!.data() ?? {},
          );
          final item = restaurantItems(r)
              .where((m) => m.id == widget.itemId)
              .firstOrNull;
          if (item == null) return Center(child: Text(l.itemUnavailable));
          final provenance = r.menuProvenanceFor(widget.itemId);
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              MediaQuery.paddingOf(context).bottom.clamp(16.0, double.infinity),
            ),
            children: [
              Text(
                l.localeName.startsWith('ar') && r.arabicName.isNotEmpty
                    ? r.arabicName
                    : r.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              BusinessMenuRow(item),
              RestaurantMenuProvenance(provenance),
              if (r.menuCoverage == 'partial')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l.dirPartialMenu,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              if (r.menuCoverage == 'partial' &&
                  provenance.menuScope != 'branch')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.dirBrandMenuHint,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              const SizedBox(height: 12),
              _ratingSummary(l, scheme),
              if (reviewer(r) != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: FilledButton.icon(
                    onPressed: opening ? null : () => write(r),
                    icon: const Icon(Icons.rate_review_outlined),
                    label: Text(l.itemWriteReview),
                  ),
                )
              else
                const SizedBox.shrink(),
              const SizedBox(height: 12),
              StreamBuilder<CommunityPage>(
                stream: reviews,
                builder: (context, s) {
                  if (s.hasError) return Text(l.bizLoadError);
                  if (!s.hasData) return const InlineLoading();
                  return Column(
                    children: [
                      for (final d in s.data!.docs)
                        if (SocialScope.maybeOf(context)?.showsActor(
                              d.data()['uid'] as String?,
                              d.data()['authorRestaurantId'] as String?,
                            ) ??
                            true)
                          _review(d.id, d.data()),
                      if (s.data!.docs.length >= limit && limit < 100)
                        TextButton(
                          onPressed: () => setState(() {
                            limit += 10;
                            reviews = queryReviews();
                          }),
                          child: Text(l.bizLoadMore),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _review(String id, Map<String, dynamic> d) {
    final name = d['name'] as String? ?? '';
    final uid = d['uid'] as String? ?? '';
    final authorRestaurantId = d['authorRestaurantId'] as String?;
    final rating = (d['rating'] as num?)?.toInt() ?? 0;
    final comment = d['text'] as String? ?? '';
    final timestamp = d['createdAt'];
    final theme = Theme.of(context);
    final store = SocialScope.maybeOf(context);
    final l = AppLocalizations.of(context);
    final numberFormat = NumberFormat.decimalPattern(l.localeName);
    return SocialActor(
      uid: uid,
      name: name,
      restaurantId: authorRestaurantId,
      builder: (context, actor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            actor.avatar(context, size: 40),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton(
                    onPressed: () => actor.open(context),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 44),
                      alignment: AlignmentDirectional.centerStart,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          actor.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Semantics(
                              label:
                                  '${numberFormat.format(rating)}/${numberFormat.format(5)}',
                              excludeSemantics: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < 5; i++)
                                    Icon(
                                      i < rating
                                          ? Icons.star
                                          : Icons.star_border,
                                      size: 15,
                                      color: theme.colorScheme.tertiary,
                                    ),
                                ],
                              ),
                            ),
                            if (timestamp is Timestamp)
                              RelativeTime(timestamp.toDate()),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (authorRestaurantId != null)
                    Text(
                      l.reviewFromBusiness,
                      style: theme.textTheme.bodySmall,
                    ),
                  if (comment.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(comment, style: theme.textTheme.bodyMedium),
                    ),
                ],
              ),
            ),
            if ((store?.remotePosts, store?.profileUserId) case (
              final remote?,
              final viewer?,
            ))
              SafetyReportMenu(
                target: ReportTarget.itemReview(
                  id,
                  widget.restaurantId,
                  widget.itemId,
                ),
                media: remote.media,
                viewerUid: viewer,
                authorUid: uid,
                authorRestaurantId: authorRestaurantId,
              ),
          ],
        ),
      ),
    );
  }
}

class ItemReviewEditor extends StatefulWidget {
  const ItemReviewEditor({
    super.key,
    required this.restaurantId,
    required this.itemId,
    this.initial,
    this.send,
  });
  final String restaurantId, itemId;
  final Map<String, dynamic>? initial;
  final Future<void> Function(Map<String, dynamic> body, bool remove)? send;
  @override
  State<ItemReviewEditor> createState() => _ItemReviewEditorState();
}

class _ItemReviewEditorState extends State<ItemReviewEditor> {
  late final principal = SocialScope.maybeOf(context)?.authorContext;
  late final text = TextEditingController(
    text: widget.initial?['text'] as String? ?? '',
  );
  late int rating = (widget.initial?['rating'] as num?)?.toInt() ?? 0;
  bool busy = false;
  String? error;
  String? requestId;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> submit({bool remove = false}) async {
    final l = AppLocalizations.of(context);
    if (busy) return;
    if (!remove && rating == 0) {
      setState(() => error = l.itemRatingRequired);
      return;
    }
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.itemDeleteReview),
          content: Text(l.itemDeleteBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.deleteItemReview),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final identity = principal;
    if (SocialScope.maybeOf(context)?.authorContext != identity ||
        identity?.business == true) {
      setState(() => error = l.storyReviewPersonalOnly);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    requestId ??=
        'review-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
    final body = <String, dynamic>{
      'expectedRevision': widget.initial?['revision'] ?? 0,
      if (!remove) ...{
        'rating': rating,
        'text': text.text.trim(),
        'requestId': requestId,
      },
    };
    try {
      if (widget.send != null) {
        await widget.send!(body, remove);
      } else {
        final media = LocalMediaClient.shared;
        await media.socialRequest(
          '/v1/business/restaurants/${widget.restaurantId}/items/${widget.itemId}/review',
          body,
          method: remove ? 'DELETE' : 'PUT',
          expectedUid: identity?.uid,
        );
      }
      if (mounted) {
        Navigator.pop(context);
        notice(context, remove ? l.itemReviewDeleted : l.itemReviewSaved);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = remove ? l.itemDeleteError : l.itemReviewError);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    final principalChanged =
        SocialScope.maybeOf(context)?.authorContext != principal;
    if (principalChanged || principal?.business == true) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(l.storyReviewPersonalOnly),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom.clamp(12.0, double.infinity),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.initial == null ? l.itemWriteReview : l.itemEditReview,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ReviewStars(
              value: rating,
              onChanged: busy
                  ? null
                  : (n) => setState(() {
                      rating = n;
                      error = null;
                      requestId = null;
                    }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: text,
              enabled: !busy,
              maxLength: 2000,
              minLines: 2,
              maxLines: 5,
              onChanged: (_) {
                requestId = null;
                if (error != null && rating > 0) setState(() => error = null);
              },
              decoration: InputDecoration(hintText: l.itemReviewHint),
            ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(error!, style: TextStyle(color: scheme.error)),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: busy || principalChanged ? null : submit,
                child: busy
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(l.saveChanges),
              ),
            ),
            if (widget.initial != null)
              TextButton(
                onPressed: busy || principalChanged
                    ? null
                    : () => submit(remove: true),
                child: Text(
                  l.deleteItemReview,
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
