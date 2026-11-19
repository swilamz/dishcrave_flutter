import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'business.dart';
import 'restaurant_picker.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_listing_photo.dart';
import 'restaurant_profile_repository.dart';
import 'social_store.dart';
import 'widgets.dart';

bool matchesBusinessPlace(
  RestaurantProfileData r,
  String query,
  String category,
) {
  final search = query.trim().toLowerCase();
  if (!restaurantMatches(r, search)) {
    return false;
  }
  if (category == 'All') return true;
  final value = r.category.toLowerCase();
  if (category == 'Coffee') {
    return ['coffee', 'cafe', 'café', 'قهوة', 'مقهى'].any(value.contains);
  }
  return value.contains(category.toLowerCase());
}

class BusinessPlacesList extends StatefulWidget {
  const BusinessPlacesList({
    super.key,
    required this.query,
    required this.category,
    this.source,
    this.showEmpty = false,
  });
  final String query, category;
  final bool showEmpty;
  final Stream<List<RestaurantProfileData>>? source;
  @override
  State<BusinessPlacesList> createState() => _BusinessPlacesListState();
}

class _BusinessPlacesListState extends State<BusinessPlacesList> {
  late Stream<List<RestaurantProfileData>> stream;
  int visibleLimit = 6;
  void connect() {
    stream =
        widget.source ??
        FirebaseFirestore.instance
            .collection('restaurants')
            .orderBy('name')
            .limit(30)
            .snapshots()
            .map(
              (s) => s.docs
                  .map((d) => RestaurantProfileData(d.id, d.data()))
                  .toList(),
            );
  }

  @override
  void initState() {
    super.initState();
    connect();
  }

  @override
  void didUpdateWidget(BusinessPlacesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) connect();
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<RestaurantProfileData>>(
    stream: stream,
    builder: (context, snapshot) {
      final l = AppLocalizations.of(context);
      if (snapshot.hasError) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(l.placesCloudError),
              TextButton(
                onPressed: () => setState(connect),
                child: Text(l.retry),
              ),
            ],
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(20),
          child: LinearProgressIndicator(),
        );
      }
      final rows = snapshot.data!
          .where((r) => matchesBusinessPlace(r, widget.query, widget.category))
          .toList();
      if (rows.isEmpty && widget.showEmpty) return EmptyState(l.ui48, l.ui86);
      return Column(
        children: [
          for (final row in rows.take(visibleLimit))
            Padding(
              key: ValueKey(row.id),
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              child: BusinessPlaceCard(row),
            ),
          if (rows.length > visibleLimit)
            TextButton(
              onPressed: () => setState(() => visibleLimit += 6),
              child: Text(l.placesMore),
            ),
        ],
      );
    },
  );
}

class BusinessPlaceCard extends StatefulWidget {
  const BusinessPlaceCard(
    this.restaurant, {
    super.key,
    this.repository,
    this.imageBuilder,
    this.onOpen,
  });
  final RestaurantProfileData restaurant;
  final RestaurantProfileRepository? repository;
  final RestaurantImageBuilder? imageBuilder;
  final VoidCallback? onOpen;
  @override
  State<BusinessPlaceCard> createState() => _BusinessPlaceCardState();
}

class _BusinessPlaceCardState extends State<BusinessPlaceCard> {
  RestaurantProfileRepository? repo;
  Stream<bool>? stream;
  String? uid;
  bool saving = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SocialScope.of(context).profileUserId;
    if (uid != next) {
      uid = next;
      saving = false;
      stream = uid == null
          ? null
          : (repo ??=
                    widget.repository ?? FirestoreRestaurantProfileRepository())
                .saved(widget.restaurant.id, uid!);
    }
  }

  @override
  void didUpdateWidget(BusinessPlaceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.restaurant.id != widget.restaurant.id && uid != null) {
      stream = repo!.saved(widget.restaurant.id, uid!);
      saving = false;
    }
  }

  Future<void> save(bool selected) async {
    if (saving || uid == null) return;
    final originalUid = uid!, id = widget.restaurant.id;
    setState(() => saving = true);
    try {
      await repo!.save(id, originalUid, selected);
    } catch (_) {
      if (mounted && uid == originalUid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).bizSaveError)),
        );
      }
    } finally {
      if (mounted && uid == originalUid) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant,
        l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    final listingPhoto = r.cover.isEmpty ? restaurantListingPhotos[r.id] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 2.15,
            child: Stack(
              fit: StackFit.expand,
              children: [
                InkWell(
                  onTap:
                      widget.onOpen ??
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RestaurantBusinessProfile(id: r.id),
                        ),
                      ),
                  child: listingPhoto != null && widget.imageBuilder == null
                      ? RestaurantListingCover(photo: listingPhoto)
                      : r.cover.isEmpty && widget.imageBuilder == null
                      ? RestaurantCoverPlaceholder(
                          name: r.name,
                          category: r.category,
                        )
                      : (widget.imageBuilder ??
                            (id, fit, width) => restaurantImage(
                              context,
                              id,
                              fit,
                              width,
                            ))(r.cover, BoxFit.cover, 1000),
                ),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: StreamBuilder<bool>(
                    stream: stream,
                    builder: (context, snapshot) => IconButton.filled(
                      tooltip: snapshot.hasError
                          ? l.retry
                          : snapshot.data == true
                          ? l.placesUnsave(r.name)
                          : l.placesSave(r.name),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface,
                        foregroundColor: scheme.primary,
                      ),
                      onPressed:
                          uid == null ||
                              saving ||
                              (!snapshot.hasData && !snapshot.hasError)
                          ? null
                          : snapshot.hasError
                          ? () =>
                                setState(() => stream = repo!.saved(r.id, uid!))
                          : () => save(snapshot.data != true),
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              snapshot.hasError
                                  ? Icons.refresh
                                  : snapshot.data == true
                                  ? Icons.bookmark
                                  : Icons.bookmark_border,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap:
              widget.onOpen ??
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RestaurantBusinessProfile(id: r.id),
                ),
              ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox.square(
                    dimension: 32,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child:
                          (widget.imageBuilder ??
                          (id, fit, width) => restaurantImage(
                            context,
                            id,
                            fit,
                            width,
                          ))(r.logo, BoxFit.contain, 120),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: r.name,
                        children: [
                          if (r.verified)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 6,
                                ),
                                child: Tooltip(
                                  message: l.rpVerified,
                                  child: Icon(
                                    Icons.verified,
                                    color: scheme.primary,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (r.category.isNotEmpty)
                Text(
                  r.category,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              if (r.location.isNotEmpty)
                Text(
                  r.location,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
