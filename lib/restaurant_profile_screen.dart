import 'menu_item_detail.dart';
import 'business_menu.dart';
import 'business_menu_widgets.dart';
import 'composer.dart' show openBusinessStory;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show SliverGridLayout, SliverConstraints;
import 'package:intl/intl.dart' show NumberFormat;

import 'restaurant_directions.dart';

import 'feed_timeline.dart';
import 'firestore_posts.dart';
import 'l10n/app_localizations.dart';
import 'post_engagement.dart';
import 'post_widgets.dart';
import 'product_telemetry.dart';
import 'public_profile.dart';
import 'relative_time.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_listing_photo.dart';
import 'restaurant_logo.dart';
import 'restaurant_menu_provenance.dart';
import 'restaurant_profile_repository.dart';
import 'restaurant_review_details.dart';
import 'safety_report.dart';
import 'social_models.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'widgets.dart';

typedef RestaurantProfileAction = Future<void> Function(
  RestaurantProfileData restaurant,
);

/// Public profile presentation; authoritative membership, verification and
/// social mutations continue to come from the existing services and rules.
class RestaurantProfileScreen extends StatefulWidget {
  const RestaurantProfileScreen({
    super.key,
    required this.id,
    this.repository,
    required this.onEdit,
    required this.onDashboard,
    required this.onManageMedia,
    required this.onReview,
    required this.onFollowers,
    this.imageBuilder,
    this.avatarBuilder,
    this.engagementBuilder,
    this.openDirections,
    this.onPost,
    this.actions,
    this.initialIntent,
  });
  final String id;
  final RestaurantProfileRepository? repository;
  final RestaurantProfileAction onEdit,
      onDashboard,
      onManageMedia,
      onReview,
      onFollowers;
  final RestaurantImageBuilder? imageBuilder;
  final Widget Function(String postId)? engagementBuilder;
  final Widget Function(String uid, String name)? avatarBuilder;
  final Future<bool> Function(Uri uri)? openDirections;
  final Future<void> Function(FoodPost post)? onPost;
  final List<Widget>? actions;
  final RestaurantProfileIntent? initialIntent;
  @override
  State<RestaurantProfileScreen> createState() =>
      _RestaurantProfileScreenState();
}

class _RestaurantProfileScreenState extends State<RestaurantProfileScreen> {
  late final repo = widget.repository ?? FirestoreRestaurantProfileRepository();
  late Stream<RestaurantProfileData?> profile;
  Stream<bool>? saved;
  late Stream<List<RestaurantFeedback>> reviews;
  Future<RestaurantReviewSummary?>? reviewSummary;
  String? uid;
  final viewed = <String>{};
  final tracked = <String>{};
  int tab = 0, reviewLimit = 5;
  bool saving = false, following = false, navigating = false;
  bool intentHandled = false;
  @override
  void initState() {
    super.initState();
    connect();
  }

  void connect() {
    profile = repo.restaurant(widget.id);
    reviews = repo.feedback(widget.id, reviewLimit);
    reviewSummary = null;
  }

  @override
  void didUpdateWidget(RestaurantProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      reviewLimit = 5;
      tab = 0;
      intentHandled = false;
      viewed.clear();
      tracked.clear();
      connect();
      saved = uid == null ? null : repo.saved(widget.id, uid!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SocialScope.of(context).profileUserId;
    if (next != uid) {
      uid = next;
      saved = next == null ? null : repo.saved(widget.id, next);
      saving = following = false;
    }
  }

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Widget image(String id, BoxFit fit, int? width) =>
      (widget.imageBuilder ??
      (id, fit, width) =>
          restaurantImage(context, id, fit, width))(id, fit, width);
  Widget avatar(String id, String name) =>
      widget.avatarBuilder?.call(id, name) ??
      UserAvatar(id, name, onTap: () => openUserProfile(context, id));
  Future<void> follow() async {
    if (following || uid == null) return;
    final store = SocialScope.of(context), originalUid = uid;
    final desired = !store.followedRestaurants.contains(widget.id);
    setState(() => following = true);
    try {
      await store.followCloud(widget.id, restaurant: true);
      if (mounted &&
          uid == originalUid &&
          store.followedRestaurants.contains(widget.id) != desired) {
        message(AppLocalizations.of(context).rpFollowError);
      }
    } catch (_) {
      if (mounted && uid == originalUid) {
        message(AppLocalizations.of(context).rpFollowError);
      }
    } finally {
      if (mounted && uid == originalUid) setState(() => following = false);
    }
  }

  Future<void> save(bool selected) async {
    if (saving || uid == null) return;
    final originalUid = uid!;
    setState(() => saving = true);
    try {
      await repo.save(widget.id, originalUid, selected);
    } catch (_) {
      if (mounted && uid == originalUid) {
        message(AppLocalizations.of(context).bizSaveError);
      }
    } finally {
      if (mounted && uid == originalUid) setState(() => saving = false);
    }
  }

  bool canReview(RestaurantProfileData r) =>
      uid != null &&
      SocialScope.read(context).managedBusiness(r.id) == null &&
      !SocialScope.read(context).isBusinessContext;

  void resumeIntent(RestaurantProfileData r, {required bool? isSaved}) {
    final intent = widget.initialIntent;
    final originalUid = uid;
    if (intent == null ||
        intentHandled ||
        originalUid == null ||
        (intent == RestaurantProfileIntent.save && isSaved == null)) {
      return;
    }
    intentHandled = true;
    final store = SocialScope.read(context);
    final accountSession = store.accountSessionVersion;
    bool actionIsCurrent() =>
        mounted &&
        uid == originalUid &&
        widget.id == r.id &&
        store.accountSessionVersion == accountSession &&
        ModalRoute.of(context)?.isCurrent == true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!actionIsCurrent()) return;
      final l = AppLocalizations.of(context);
      if (intent == RestaurantProfileIntent.review) {
        if (canReview(r)) {
          await writeReview(r);
        } else {
          message(l.storyReviewPersonalOnly);
        }
        return;
      }
      if (isSaved == true) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.guestSaveResume),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.bizSave),
            ),
          ],
        ),
      );
      if (confirm == true && actionIsCurrent()) await save(true);
    });
  }

  Future<void> writeReview(RestaurantProfileData r) async {
    await widget.onReview(r);
    if (mounted && widget.id == r.id) setState(() => reviewSummary = null);
  }

  Future<void> directions(RestaurantProfileData r) async {
    if (navigating) return;
    final uri = r.directionsUri;
    if (uri == null) {
      message(AppLocalizations.of(context).rpNoLocation);
      return;
    }
    setState(() => navigating = true);
    final originalUid = uid;
    try {
      final opened =
          await (widget.openDirections?.call(uri) ??
              launchRestaurantDirections(uri));
      if (!opened) throw StateError('Maps unavailable');
      ProductTelemetry.instance.log(ProductEvent.directionsOpened);
      // Analytics are best effort, never a precondition for opening Maps.
      if (originalUid != null) {
        unawaited(
          repo.metric(r.id, originalUid, 'directions').catchError((_) {}),
        );
      }
    } catch (_) {
      if (mounted) message(AppLocalizations.of(context).rpDirectionsError);
    } finally {
      if (mounted) setState(() => navigating = false);
    }
  }

  void recordView(RestaurantProfileData r) {
    if (tracked.add('$uid/${r.id}')) {
      ProductTelemetry.instance.restaurantOpened(r.id);
    }
    if (uid == null ||
        SocialScope.read(context).managedBusiness(r.id) != null ||
        !viewed.add('$uid/${r.id}')) {
      return;
    }
    unawaited(repo.metric(r.id, uid!, 'views').catchError((_) {}));
  }

  Future<void> viewer(List<String> ids, int index, String title) =>
      Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => RestaurantMediaViewer(
            ids: ids,
            initialPage: index,
            title: title,
            imageBuilder: widget.imageBuilder,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l.bizProfile,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        centerTitle: true,
        actions: widget.actions,
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<RestaurantProfileData?>(
          stream: profile,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _Status(
                icon: Icons.cloud_off_outlined,
                title: l.bizLoadError,
                action: l.retry,
                onAction: () => setState(connect),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final r = snapshot.data;
            if (r == null || !r.discoverable) {
              return _Status(
                icon: Icons.storefront_outlined,
                title: l.rpUnavailable,
              );
            }
            recordView(r);
            final managed = SocialScope.of(context).managedBusiness(r.id);
            final owner = managed != null && r.verified && r.active;
            final listingPhoto = r.cover.isEmpty && widget.imageBuilder == null
                ? restaurantListingPhotos[r.id]
                : null;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: CustomScrollView(
                  key: PageStorageKey('restaurant-${r.id}'),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: AspectRatio(
                                aspectRatio: 2.15,
                                child: listingPhoto == null
                                    ? image(r.cover, BoxFit.cover, 1200)
                                    : RestaurantListingCover(
                                        photo: listingPhoto,
                                      ),
                              ),
                            ),
                            if (listingPhoto != null)
                              RestaurantPhotoCredit(photo: listingPhoto),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surface,
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                    ),
                                  ),
                                  child: RestaurantLogo(
                                    r,
                                    size: 64,
                                    radius: 13,
                                    decodeWidth: 240,
                                    imageBuilder: widget.imageBuilder,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text.rich(
                                        TextSpan(
                                          text: r.name,
                                          children: [
                                            if (r.verified)
                                              WidgetSpan(
                                                alignment:
                                                    PlaceholderAlignment.middle,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsetsDirectional.only(
                                                        start: 6,
                                                      ),
                                                  child: Tooltip(
                                                    message: l.rpVerified,
                                                    excludeFromSemantics: true,
                                                    child: Semantics(
                                                      label: l.rpVerified,
                                                      child: Icon(
                                                        Icons.verified,
                                                        size: 22,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .primary,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        key: const ValueKey('restaurant-name'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if (r.category.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: Text(
                                            r.category,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if ((repo, uid)
                                    case (
                                      FirestoreRestaurantProfileRepository
                                      source,
                                      final viewer?,
                                    )
                                    when !owner)
                                  SafetyReportMenu(
                                    target: ReportTarget.restaurant(r.id),
                                    media: source.media,
                                    viewerUid: viewer,
                                  ),
                              ],
                            ),
                            if (r.text('verificationStatus') == 'unclaimed')
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  l.dirUnclaimed,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (r.location.isNotEmpty)
                              _Detail(
                                icon: Icons.location_on_outlined,
                                text: r.location,
                              ),
                            if (r.locationConfirmed)
                              _Detail(
                                icon: Icons.pin_drop_outlined,
                                text: l.listingLocationConfirmed,
                              ),
                            if (r.listingCheckedAt case final checked?)
                              _Detail(
                                icon: Icons.info_outline,
                                text: l.listingChecked(
                                  MaterialLocalizations.of(context)
                                      .formatMediumDate(checked),
                                ),
                              ),
                            if (r.hours.isNotEmpty)
                              _Detail(
                                icon: Icons.schedule_outlined,
                                text: r.hoursConfirmed
                                    ? r.hours
                                    : l.listingHoursUnconfirmedValue(r.hours),
                              ),
                            if (r.hours.isEmpty)
                              _Detail(
                                icon: Icons.schedule_outlined,
                                text: l.listingHoursUnconfirmed,
                              ),
                            if (r.publicEmail.isNotEmpty)
                              _Detail(
                                icon: Icons.mail_outline,
                                text: r.publicEmail,
                              ),
                            if (r.publicPhone.isNotEmpty)
                              _Detail(
                                icon: Icons.phone_outlined,
                                text: r.publicPhone,
                              ),
                            if (r.description.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: _Bio(r.description),
                              ),
                            TextButton(
                              key: const ValueKey('restaurant-followers'),
                              onPressed: () => widget.onFollowers(r),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                alignment: AlignmentDirectional.centerStart,
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .onSurface,
                                minimumSize: const Size(44, 44),
                              ),
                              child: Text(l.rpFollowers(r.followers)),
                            ),
                            if (owner) ...[
                              LayoutBuilder(
                                builder: (context, constraints) => Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    _Action(
                                      label: l.addStory,
                                      icon: Icons.add_photo_alternate_outlined,
                                      primary: true,
                                      onPressed: () =>
                                          openBusinessStory(context, r.id),
                                    ),
                                    _Action(
                                      label: l.editProfile,
                                      icon: Icons.edit_outlined,
                                      onPressed: () => widget.onEdit(managed),
                                    ),
                                    _Action(
                                      label: l.bizDashboard,
                                      icon: Icons.storefront_outlined,
                                      onPressed: () =>
                                          widget.onDashboard(managed),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            _actions(r, owner),
                            TextButton.icon(
                              style: _textButtonStyle(context),
                              onPressed: () =>
                                  suggestRestaurantCorrection(context, r.id),
                              icon: const Icon(
                                Icons.edit_note_outlined,
                                size: 20,
                              ),
                              label: Text(l.correctionTitle),
                            ),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _Tabs(
                        labels: [l.rpCommunity, l.bizPhotos, l.bizMenu],
                        selected: tab,
                        scale: MediaQuery.textScalerOf(context)
                            .scale(1)
                            .clamp(1, 3),
                        onSelected: (value) {
                          if (value == 2 && tab != 2) {
                            ProductTelemetry.instance.log(
                              ProductEvent.menuViewed,
                            );
                          }
                          setState(() => tab = value);
                        },
                      ),
                    ),
                    if (tab == 0)
                      ..._community(r, owner)
                    else
                      ..._gallery(r, owner ? managed : null, menu: tab == 2),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _actions(RestaurantProfileData r, bool owner) {
    final l = AppLocalizations.of(context), store = SocialScope.of(context);
    return StreamBuilder<bool>(
      stream: saved,
      builder: (context, snapshot) {
        final isSaved = snapshot.data == true;
        resumeIntent(
          r,
          isSaved:
              snapshot.hasError ||
                  snapshot.connectionState == ConnectionState.waiting
              ? null
              : snapshot.data,
        );
        final isFollowing = store.followedRestaurants.contains(r.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final buttons = <Widget>[
                  if (!owner)
                    _Action(
                      key: const ValueKey('restaurant-follow'),
                      label: isFollowing ? l.following : l.bizFollow,
                      icon: isFollowing
                          ? Icons.person_remove_outlined
                          : Icons.person_add_outlined,
                      primary: !isFollowing,
                      busy: following,
                      onPressed:
                          uid == null || store.cloudSocial == null || following
                          ? null
                          : follow,
                    ),
                  _Action(
                    key: const ValueKey('restaurant-save'),
                    label: isSaved ? l.saved : l.bizSave,
                    icon: isSaved ? Icons.bookmark : Icons.bookmark_border,
                    busy:
                        saving ||
                        (saved != null &&
                            snapshot.connectionState ==
                                ConnectionState.waiting),
                    onPressed:
                        uid == null ||
                            !snapshot.hasData ||
                            snapshot.hasError ||
                            saving
                        ? null
                        : () => save(!isSaved),
                  ),
                  _Action(
                    key: const ValueKey('restaurant-directions'),
                    label: l.rpDirections,
                    icon: Icons.directions_outlined,
                    busy: navigating,
                    onPressed: navigating ? null : () => directions(r),
                  ),
                ];
                // At large text sizes or narrow widths actions wrap, never compress labels.
                final textScale = MediaQuery.textScalerOf(context).scale(1);
                final columns = textScale > 1.4 || constraints.maxWidth < 330
                    ? (constraints.maxWidth < 280 || textScale > 2 ? 1 : 2)
                    : buttons.length;
                final width =
                    (constraints.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: buttons
                      .map((b) => SizedBox(width: width, child: b))
                      .toList(),
                );
              },
            ),
            if (snapshot.hasError)
              TextButton.icon(
                style: _textButtonStyle(context),
                onPressed: () => setState(() => saved = repo.saved(r.id, uid!)),
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(l.rpSavedError),
              ),
          ],
        );
      },
    );
  }

  List<Widget> _community(RestaurantProfileData r, bool owner) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.of(context);
    Widget stories({required bool authored}) => _RestaurantStories(
      key: ValueKey((
        r.id,
        store.profileUserId,
        store.accountSessionVersion,
        authored,
      )),
      restaurantId: r.id,
      repository: repo,
      authored: authored,
      mentionBuilder: _mention,
    );
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Heading(
                l.bizFeedback,
                action: canReview(r) ? l.rpWriteReview : null,
                onAction: () => writeReview(r),
              ),
              if (repo case final FirestoreRestaurantProfileRepository source)
                FutureBuilder<RestaurantReviewSummary?>(
                  future: reviewSummary ??= source.reviewSummary(r.id),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return TextButton(
                        onPressed: () => setState(() => reviewSummary = null),
                        child: Text(l.reviewSummaryRetry),
                      );
                    }
                    final result = snapshot.data;
                    final average = result?.average;
                    if (result == null || average == null) {
                      return const SizedBox.shrink();
                    }
                    final score = NumberFormat(
                      '0.0',
                      l.localeName,
                    ).format(average);
                    return _Detail(
                      icon: Icons.star_rounded,
                      text: l.restaurantReviewAverage(score, result.count),
                    );
                  },
                ),
              StreamBuilder<List<RestaurantFeedback>>(
                stream: reviews,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _Status(
                      icon: Icons.cloud_off_outlined,
                      title: l.rpFeedbackError,
                      action: l.retry,
                      onAction: () => setState(
                        () => reviews = repo.feedback(r.id, reviewLimit),
                      ),
                    );
                  }
                  if (!snapshot.hasData) return const _Loading();
                  if (snapshot.data!.isEmpty) {
                    return _Status(
                      icon: Icons.chat_bubble_outline,
                      title: l.rpNoFeedback,
                      subtitle: l.rpNoFeedbackBody,
                    );
                  }
                  return Column(
                    children: [
                      for (final review in snapshot.data!)
                        if (SocialScope.of(context)
                            .showsActor(review.uid, review.authorRestaurantId))
                          _feedback(review),
                      if (snapshot.data!.length >= reviewLimit &&
                          reviewLimit < 100)
                        TextButton(
                          style: _textButtonStyle(context),
                          onPressed: () => setState(() {
                            reviewLimit = (reviewLimit + 10).clamp(1, 100);
                            reviews = repo.feedback(r.id, reviewLimit);
                          }),
                          child: Text(l.rpMoreReviews),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      stories(authored: false),
      if (r.verified) stories(authored: true),
    ];
  }

  Widget _feedback(RestaurantFeedback review) {
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return SocialActor(
      uid: review.uid,
      name: review.name,
      restaurantId: review.authorRestaurantId,
      builder: (context, actor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            actor.isBusiness
                ? actor.avatar(context)
                : avatar(review.uid, actor.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: scheme.onSurface,
                          minimumSize: const Size(44, 44),
                          alignment: AlignmentDirectional.centerStart,
                        ),
                        onPressed: () => actor.open(context),
                        child: Text(
                          actor.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (review.rating != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${NumberFormat.decimalPattern(AppLocalizations.of(context).localeName).format(review.rating)}/5',
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (actor.isBusiness)
                    Text(
                      l.reviewFromBusiness,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  Text(review.text),
                  if (review.aspectRatings.isNotEmpty ||
                      review.recommended != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          for (final entry in review.aspectRatings.entries)
                            Text(
                              l.reviewAspectScore(
                                restaurantReviewAspectLabel(l, entry.key),
                                entry.value,
                              ),
                            ),
                          if (review.recommended case final recommended?)
                            Text(
                              recommended
                                  ? l.reviewRecommends
                                  : l.reviewWouldNotRecommend,
                            ),
                        ],
                      ),
                    ),
                  if (review.createdAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: RelativeTime(review.createdAt!),
                    ),
                ],
              ),
            ),
            if ((repo, uid) case (
              FirestoreRestaurantProfileRepository source,
              final viewer?,
            ))
              SafetyReportMenu(
                target: ReportTarget.restaurantReview(review.id, widget.id),
                media: source.media,
                viewerUid: viewer,
                authorUid: review.uid,
                authorRestaurantId: review.authorRestaurantId,
              ),
          ],
        ),
      ),
    );
  }

  void openMention(FoodPost post, ValueChanged<FoodPost?> onChanged) {
    if (widget.onPost != null) {
      widget.onPost!(post);
    } else {
      openPost(context, post, onUpdated: onChanged);
    }
  }

  Widget _mention(FoodPost post, ValueChanged<FoodPost?> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SocialActor(
          uid: post.author,
          name: post.authorName,
          restaurantId: post.authorRestaurantId,
          builder: (context, actor) => Row(
            children: [
              actor.isBusiness
                  ? actor.avatar(context)
                  : avatar(post.author, actor.name),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 44),
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onSurface,
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      onPressed: () => actor.open(context),
                      child: Text(actor.name),
                    ),
                    if (post.createdAt != null) RelativeTime(post.createdAt!),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openMention(post, onChanged),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1.6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  post.video
                      ? _VideoThumbnail(post: post)
                      : image(
                          post.media.replaceFirst('local-media:', ''),
                          BoxFit.cover,
                          720,
                        ),
                  if (post.video)
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill,
                        size: 48,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (post.caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              post.caption,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        widget.engagementBuilder?.call(post.id) ??
            PostEngagementLine(id: post.id),
        TextButton(
          style: _textButtonStyle(context),
          onPressed: () => openMention(post, onChanged),
          child: Text(AppLocalizations.of(context).rpViewPost),
        ),
      ],
    ),
  );

  List<Widget> _gallery(
    RestaurantProfileData r,
    RestaurantProfileData? managed, {
    required bool menu,
  }) {
    final l = AppLocalizations.of(context),
        ids = r.media(menu ? 'menuIds' : 'photoIds');
    final meals = menu
        ? (r.values['menuItems'] as List? ?? [])
              .map(BusinessMenuItem.parse)
              .whereType<BusinessMenuItem>()
              .where((item) => item.reviewStatus == 'approved')
              .toList()
        : <BusinessMenuItem>[];
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Heading(
                menu ? l.bizMenu : l.bizPhotos,
                action: managed != null ? l.rpManageMedia : null,
                onAction: () {
                  if (managed != null) widget.onManageMedia(managed);
                },
              ),
              if (menu && (meals.isNotEmpty || ids.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: RestaurantMenuProvenance(r),
                ),
              if (menu && r.text('menuCoverage') == 'partial') ...[
                Text(
                  l.dirPartialMenu,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (menu &&
                  r.text('menuCoverage') == 'partial' &&
                  r.text('menuScope') != 'branch')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(l.dirBrandMenuHint),
                ),
              if (menu && ids.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    l.rpMenuHint,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (ids.isEmpty && meals.isEmpty)
                _Status(
                  icon: menu
                      ? Icons.menu_book_outlined
                      : Icons.photo_library_outlined,
                  title: menu ? l.rpNoMenu : l.rpNoPhotos,
                  subtitle: menu ? l.rpNoMenuBody : l.rpNoPhotosBody,
                ),
            ],
          ),
        ),
      ),
      if (meals.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: meals.length,
            itemBuilder: (context, index) => InkWell(
              key: ValueKey(meals[index].id),
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MenuItemDetail(
                    restaurantId: r.id,
                    itemId: meals[index].id,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BusinessMenuRow(meals[index]),
                  Text(
                    l.itemReviews,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      if (ids.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: Directionality(
            textDirection: TextDirection.ltr,
            child: SliverLayoutBuilder(
              builder: (context, constraints) => SliverGrid.builder(
                gridDelegate: _MediaGrid(
                  crossAxisCount: menu
                      ? (constraints.crossAxisExtent >= 600 ? 3 : 2)
                      : (constraints.crossAxisExtent >= 600 ? 4 : 3),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: menu ? .72 : 1,
                ),
                itemCount: ids.length,
                itemBuilder: (context, index) => Semantics(
                  button: true,
                  label: l.rpPage(index + 1, ids.length),
                  child: InkWell(
                    key: ValueKey('restaurant-media-$index'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        viewer(ids, index, menu ? l.bizMenu : l.bizPhotos),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: image(
                          ids[index],
                          menu ? BoxFit.contain : BoxFit.cover,
                          menu ? 720 : 360,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }
}

// Authenticated video thumbnails use the same protected endpoint as the feed.
class _VideoThumbnail extends StatelessWidget {
  const _VideoThumbnail({required this.post});
  final FoodPost post;
  @override
  Widget build(BuildContext context) => restaurantImage(
    context,
    post.media.replaceFirst('local-media:', ''),
    BoxFit.cover,
    480,
    thumbnail: true,
  );
}

class _Action extends StatelessWidget {
  const _Action({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.busy = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary, busy;
  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: primary
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else
            Icon(icon, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
    final buttonStyle =
        (primary ? FilledButton.styleFrom : OutlinedButton.styleFrom)(
          minimumSize: const Size(44, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          foregroundColor: primary
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.primary,
          side: primary
              ? null
              : BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
    return primary
        ? FilledButton(style: buttonStyle, onPressed: onPressed, child: content)
        : OutlinedButton(
            style: buttonStyle,
            onPressed: onPressed,
            child: content,
          );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Bio extends StatefulWidget {
  const _Bio(this.text);
  final String text;
  @override
  State<_Bio> createState() => _BioState();
}

class _BioState extends State<_Bio> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final style = Theme.of(context).textTheme.bodyMedium;
      final measure = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        maxLines: 3,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final overflows = measure.didExceedMaxLines;
      measure.dispose();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            alignment: AlignmentDirectional.topStart,
            child: Text(
              widget.text,
              maxLines: expanded ? null : 3,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (overflows)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.primary,
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
              ),
              onPressed: () => setState(() => expanded = !expanded),
              child: Text(
                expanded
                    ? AppLocalizations.of(context).rpReadLess
                    : AppLocalizations.of(context).rpReadMore,
              ),
            ),
        ],
      );
    },
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (action != null)
          TextButton(
            style: _textButtonStyle(context),
            onPressed: onAction,
            child: Text(action!),
          ),
      ],
    ),
  );
}

class _RestaurantStories extends StatefulWidget {
  const _RestaurantStories({
    required super.key,
    required this.restaurantId,
    required this.repository,
    required this.authored,
    required this.mentionBuilder,
  });

  final String restaurantId;
  final RestaurantProfileRepository repository;
  final bool authored;
  final Widget Function(FoodPost, ValueChanged<FoodPost?>) mentionBuilder;

  @override
  State<_RestaurantStories> createState() => _RestaurantStoriesState();
}

class _RestaurantStoriesState extends State<_RestaurantStories> {
  final _headingKey = GlobalKey();
  StreamSubscription<List<FoodPost>>? _updates;
  StreamSubscription<(String?, int?)>? _head;
  PostGridPage? _page;
  int _pageVersion = 0;
  bool _loading = false, _failed = false, _headChanged = false;
  bool _moreNewer = false, _moreOlder = false;
  FeedDirection _direction = FeedDirection.older;
  FeedCursor? _boundary;

  @override
  void initState() {
    super.initState();
    final repo = widget.repository, id = widget.restaurantId;
    final stream = widget.authored
        ? repo.authoredPosts(id, 1)
        : repo.mentions(id, 1);
    _head = stream
        .map((posts) => (posts.firstOrNull?.id, posts.firstOrNull?.revision))
        .distinct()
        .skip(1)
        .listen((_) {
          if (_moreNewer || (_loading && _boundary != null)) return;
          if (_loading) {
            _headChanged = true;
          } else {
            unawaited(_load());
          }
        }, onError: (Object _) {});
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_head?.cancel());
    unawaited(_updates?.cancel());
    super.dispose();
  }

  Future<void> _load({
    FeedDirection direction = FeedDirection.older,
    FeedCursor? boundary,
  }) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      _direction = direction;
      _boundary = boundary;
    });
    try {
      final page = await widget.repository.storyPage(
        widget.restaurantId,
        authored: widget.authored,
        direction: direction,
        boundary: boundary,
      );
      if (!mounted) return;
      final exhausted = page.first == null && boundary != null;
      setState(() {
        _loading = false;
        if (exhausted) {
          if (direction == FeedDirection.older) {
            _moreOlder = false;
          } else {
            _moreNewer = false;
          }
          return;
        }
        _page = page;
        _moreOlder = direction == FeedDirection.newer || page.hasMore;
        _moreNewer = direction == FeedDirection.newer
            ? page.hasMore
            : boundary != null;
      });
      if (!exhausted) {
        _watchPage(page.posts);
        if (boundary != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final heading = _headingKey.currentContext;
            if (heading != null) {
              unawaited(
                Scrollable.ensureVisible(
                  heading,
                  alignment: .14,
                  duration: MediaQuery.disableAnimationsOf(heading)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                ),
              );
            }
          });
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
    if (_headChanged) {
      _headChanged = false;
      if (!_moreNewer && !_failed) unawaited(_load());
    }
  }

  void _watchPage(List<FoodPost> posts) {
    final version = ++_pageVersion;
    unawaited(_updates?.cancel());
    _updates = null;
    if (posts.isEmpty) return;
    _updates = widget.repository
        .watchStories(
          widget.restaurantId,
          posts.map((post) => post.id).toList(),
          authored: widget.authored,
        )
        .listen((updates) {
          if (!mounted || version != _pageVersion) return;
          final previous = _page!.posts;
          final byId = {for (final update in updates) update.id: update};
          final next = [
            for (final post in previous)
              if (byId[post.id] case final row?)
                row.revision >= post.revision ? row : post,
          ];
          if (next.length == previous.length &&
              Iterable<int>.generate(next.length)
                  .every((i) => next[i].revision == previous[i].revision)) {
            return;
          }
          _replace(next);
        }, onError: (Object _) {});
  }

  void _replace(List<FoodPost> posts) {
    final page = _page!;
    setState(() {
      _page = (
        posts: posts,
        first: page.first,
        last: page.last,
        hasMore: page.hasMore,
      );
    });
  }

  void _postChanged(String id, FoodPost? updated) {
    final previous = _page?.posts;
    if (!mounted || previous == null) return;
    _replace([
      for (final post in previous)
        if (post.id != id) post else ?updated,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final page = _page;
    final store = SocialScope.of(context);
    final posts =
        page?.posts.where(store.showsPost).toList() ?? const <FoodPost>[];
    if (widget.authored &&
        posts.isEmpty &&
        !_loading &&
        !_failed &&
        !_moreNewer &&
        !_moreOlder) {
      return const SliverToBoxAdapter();
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            key: _headingKey,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Heading(
              widget.authored ? l.restaurantOwnStories : l.bizMentions,
            ),
          ),
        ),
        if (posts.isNotEmpty)
          if (widget.authored)
            SliverToBoxAdapter(
              child: PhotoGrid(posts, onPostChanged: _postChanged),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: posts.length,
                itemBuilder: (_, i) {
                  final post = posts[i];
                  return KeyedSubtree(
                    key: ValueKey(post.id),
                    child: widget.mentionBuilder(
                      post,
                      (updated) => _postChanged(post.id, updated),
                    ),
                  );
                },
              ),
            ),
        SliverToBoxAdapter(
          child: _loading
              ? const _Loading()
              : _failed
              ? _Status(
                  icon: Icons.cloud_off_outlined,
                  title: widget.authored ? l.bizLoadError : l.rpMentionsError,
                  action: l.retry,
                  onAction: () =>
                      _load(direction: _direction, boundary: _boundary),
                )
              : _moreNewer || _moreOlder
              ? Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    if (_moreNewer)
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .previousPageTooltip,
                        onPressed: () => _load(
                          direction: FeedDirection.newer,
                          boundary: page!.first,
                        ),
                        icon: const BackButtonIcon(),
                      ),
                    if (_moreOlder)
                      TextButton(
                        style: _textButtonStyle(context),
                        onPressed: () => _load(boundary: page!.last),
                        child: Text(l.rpMorePosts),
                      ),
                  ],
                )
              : posts.isEmpty
              ? _Status(
                  icon: Icons.alternate_email,
                  title: l.rpNoMentions,
                  subtitle: l.rpNoMentionsBody,
                )
              : null,
        ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String? subtitle, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 28,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (action != null)
            TextButton(
              style: _textButtonStyle(context),
              onPressed: onAction,
              child: Text(action!),
            ),
        ],
      ),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

class _Tabs extends SliverPersistentHeaderDelegate {
  _Tabs({
    required this.labels,
    required this.selected,
    required this.onSelected,
    required this.scale,
  });
  final List<String> labels;
  final int selected;
  final double scale;
  final ValueChanged<int> onSelected;
  @override
  double get minExtent => 52 * scale;
  @override
  double get maxExtent => minExtent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < labels.length; index++) ...[
            if (index > 0) const SizedBox(width: 24),
            Semantics(
              selected: selected == index,
              child: InkWell(
                onTap: () => onSelected(index),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: selected == index
                            ? Theme.of(context).colorScheme.primary
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    labels[index],
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected == index
                          ? (Theme.of(context).brightness == Brightness.light
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurface)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  @override
  bool shouldRebuild(_Tabs oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.scale != scale ||
      oldDelegate.labels.join() != labels.join();
}

/// Restaurant photo/menu order is physical, independent of interface direction.
class _MediaGrid extends SliverGridDelegateWithFixedCrossAxisCount {
  const _MediaGrid({
    required super.crossAxisCount,
    required super.childAspectRatio,
    required super.mainAxisSpacing,
    required super.crossAxisSpacing,
  });
  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => super.getLayout(
    constraints.copyWith(crossAxisDirection: AxisDirection.right),
  );
}

ButtonStyle _textButtonStyle(BuildContext context) => TextButton.styleFrom(
  foregroundColor: Theme.of(context).brightness == Brightness.dark
      ? Theme.of(context).colorScheme.onSurface
      : Theme.of(context).colorScheme.primary,
);
