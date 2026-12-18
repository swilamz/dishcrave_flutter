import 'restaurant_rating.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'auth.dart';
import 'business_menu_widgets.dart';
import 'business_place_card.dart';
import 'interface_labels.dart';
import 'ios_refresh.dart';
import 'l10n/app_localizations.dart';
import 'product_telemetry.dart';
import 'public_discovery_client.dart';
import 'restaurant_catalog.dart';
import 'restaurant_actions.dart';
import 'restaurant_directions.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_filters_sheet.dart';
import 'restaurant_logo.dart';
import 'restaurant_map.dart';
import 'restaurant_menu_provenance.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';
import 'widgets.dart';

typedef GuestDiscoveryResult = ({
  AuthSession session,
  String restaurantId,
  RestaurantProfileIntent intent,
});

class GuestDiscovery extends StatefulWidget {
  const GuestDiscovery({super.key, required this.client, required this.auth});
  final PublicDiscoveryClient client;
  final AuthRepository auth;

  @override
  State<GuestDiscovery> createState() => _GuestDiscoveryState();
}

class _GuestDiscoveryState extends State<GuestDiscovery> {
  late final RestaurantCatalog catalog = widget.client.catalog();
  final search = TextEditingController();
  Timer? debounce;
  String query = '', category = 'All';
  RestaurantFilters filters = noRestaurantFilters;
  bool mapOpened = false, showMap = false;

  @override
  void initState() {
    super.initState();
    ProductTelemetry.instance.log(ProductEvent.exploreOpened);
    unawaited(catalog.loadMore(batches: 2));
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    catalog.dispose();
    super.dispose();
  }

  Future<void> open(String id) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final result = await Navigator.of(context).push<GuestDiscoveryResult>(
      MaterialPageRoute(
        builder: (_) =>
            _GuestRestaurant(id: id, client: widget.client, auth: widget.auth),
      ),
    );
    if (mounted && result != null) Navigator.of(context).pop(result);
  }

  void changeSection(bool map) {
    FocusScope.of(context).unfocus();
    setState(() {
      showMap = map;
      mapOpened = mapOpened || map;
    });
  }

  void updateCatalogSearch() => catalog.setSearching(
    normalizeRestaurantSearch(query).isNotEmpty ||
        category != 'All' ||
        filters != noRestaurantFilters,
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.dirPlaces)),
      body: SafeArea(
        child: IosRefreshView(
          onRefresh: catalog.pullToRefresh,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SearchBar(
                controller: search,
                hintText: l.guestSearchHint,
                leading: const Icon(Icons.search),
                onChanged: (value) {
                  debounce?.cancel();
                  debounce = Timer(const Duration(milliseconds: 220), () {
                    setState(() => query = value);
                    updateCatalogSearch();
                  });
                },
              ),
            ),
            CategoryStrip(
              selected: category,
              onSelect: (value) {
                setState(() => category = value);
                updateCatalogSearch();
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    showCheckmark: false,
                    backgroundColor: Colors.transparent,
                    label: Text(l.dirPlaces),
                    selected: !showMap,
                    onSelected: (_) => changeSection(false),
                  ),
                  ChoiceChip(
                    showCheckmark: false,
                    backgroundColor: Colors.transparent,
                    label: Text(discoveryLabel(context, 'Map')),
                    selected: showMap,
                    onSelected: (_) => changeSection(true),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: RestaurantFilterButton(
                catalog: catalog,
                filters: filters,
                onChanged: (value) {
                  setState(() => filters = value);
                  catalog.watchOpeningTimes(value.openNow);
                  updateCatalogSearch();
                },
              ),
            ),
            if (mapOpened)
              Visibility(
                maintainState: true,
                visible: showMap,
                child: RestaurantMap(
                  query: query,
                  category: category,
                  filters: filters,
                  catalog: catalog,
                  openProfile: open,
                  onBrowse: () => changeSection(false),
                ),
              ),
            if (!showMap)
              BusinessPlacesList(
                query: query,
                category: category,
                filters: filters,
                catalog: catalog,
                compact: true,
                onOpen: open,
                onClear: () {
                  debounce?.cancel();
                  search.clear();
                  catalog.watchOpeningTimes(false);
                  setState(() {
                    query = '';
                    category = 'All';
                    filters = noRestaurantFilters;
                  });
                  updateCatalogSearch();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _GuestRestaurant extends StatefulWidget {
  const _GuestRestaurant({
    required this.id,
    required this.client,
    required this.auth,
  });
  final String id;
  final PublicDiscoveryClient client;
  final AuthRepository auth;

  @override
  State<_GuestRestaurant> createState() => _GuestRestaurantState();
}

class _GuestRestaurantState extends State<_GuestRestaurant> {
  late Future<PublicRestaurantDetail> detail = widget.client.detail(widget.id);
  bool tracked = false;

  Future<void> signIn(RestaurantProfileIntent intent) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final l = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          intent == RestaurantProfileIntent.save
              ? l.guestSaveSignIn
              : l.guestReviewSignIn,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.login),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    final session = await Navigator.of(context).push<AuthSession>(
      MaterialPageRoute(
        builder: (authContext) => AuthScreen(
          repository: widget.auth,
          onAuthenticated: (session) => Navigator.of(authContext).pop(session),
        ),
      ),
    );
    if (mounted && session != null) {
      Navigator.of(context)
          .pop((session: session, restaurantId: widget.id, intent: intent));
    }
  }

  Future<void> directions(Uri uri) async {
    try {
      if (await launchRestaurantDirections(uri)) {
        ProductTelemetry.instance.log(ProductEvent.directionsOpened);
        return;
      }
    } catch (_) {
      // A disabled or unavailable Maps app uses the same retry message.
    }
    if (mounted) {
      notice(context, AppLocalizations.of(context).rpDirectionsError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), style = Theme.of(context).textTheme;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(l.bizProfile)),
      body: FutureBuilder<PublicRestaurantDetail>(
        future: detail,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return Center(
              child: TextButton.icon(
                onPressed: () =>
                    setState(() => detail = widget.client.detail(widget.id)),
                icon: const Icon(Icons.refresh),
                label: Text('${l.bizLoadError} ${l.retry}'),
              ),
            );
          }
          final r = data.restaurant;
          if (!tracked) {
            tracked = true;
            ProductTelemetry.instance.restaurantOpened(r.id);
          }
          final items = restaurantItems(r);
          final name = arabic && r.arabicName.isNotEmpty
              ? r.arabicName
              : r.name;
          final addressAr = r.text('addressAr');
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Row(
                children: [
                  RestaurantLogo(r, size: 56, radius: 14, decodeWidth: 168),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name, style: style.headlineSmall)),
                  if (r.verified)
                    Tooltip(
                      message: l.rpVerified,
                      child: const Icon(Icons.verified_outlined),
                    ),
                ],
              ),
              RestaurantRating(
                r.customerRating,
                prominent: true,
                breakdown: true,
              ),
              const SizedBox(height: 8),
              for (final line in [
                r.category,
                r.description,
                arabic && addressAr.isNotEmpty ? addressAr : r.location,
              ])
                if (line.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(line),
                  ),
              if (r.text('verificationStatus') == 'unclaimed')
                Text(l.dirUnclaimed, style: style.bodySmall),
              if (r.locationConfirmed)
                Text(l.listingLocationConfirmed, style: style.bodySmall),
              if (r.listingCheckedAt case final checked?)
                Text(
                  l.listingChecked(
                    MaterialLocalizations.of(context).formatMediumDate(checked),
                  ),
                  style: style.bodySmall,
                ),
              if (r.verifiedAvailability == 'temporarily_closed')
                Text(l.discoveryTemporarilyClosed, style: style.bodySmall),
              if (r.verifiedAvailability == 'permanently_closed')
                Text(l.discoveryPermanentlyClosed, style: style.bodySmall),
              if (r.hours.isNotEmpty) ...[
                Text(
                  r.hoursConfirmed
                      ? r.hours
                      : l.listingHoursUnconfirmedValue(r.hours),
                ),
              ] else if (r.openingSchedule == null) ...[
                Text(l.listingHoursUnconfirmed, style: style.bodySmall),
              ],
              if (r.openingSchedule case final schedule?)
                Text(
                  schedule.isOpenAt(DateTime.now())
                      ? l.listingOpenNow
                      : l.listingClosedNow,
                  style: style.bodySmall,
                ),
              const SizedBox(height: 12),
              RestaurantActions(
                children: [
                  if (r.directionsUri case final uri?)
                    RestaurantAction(
                      onPressed: () => directions(uri),
                      icon: Icons.directions_outlined,
                      label: l.rpDirections,
                    ),
                  RestaurantAction(
                    onPressed: () => signIn(RestaurantProfileIntent.save),
                    icon: Icons.bookmark_outline,
                    label: l.bizSave,
                  ),
                  RestaurantAction(
                    onPressed: () => signIn(RestaurantProfileIntent.review),
                    icon: Icons.rate_review_outlined,
                    label: l.rpWriteReview,
                  ),
                ],
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(l.bizMenu, style: style.titleLarge),
                if (r.menuCoverage == 'partial')
                  Text(l.dirPartialMenu, style: style.bodySmall),
                if (r.menuScope == 'brand')
                  Text(l.dirBrandMenuHint, style: style.bodySmall),
                if (r.menuCoverage == 'complete')
                  Text(l.dirCompleteMenu, style: style.bodySmall),
                RestaurantMenuProvenance(r),
                for (final item in items) BusinessMenuRow(item),
              ] else ...[
                const SizedBox(height: 24),
                Text(l.bizMenu, style: style.titleLarge),
                RestaurantMenuProvenance(r),
                Text(l.dirNoItems, style: style.bodySmall),
              ],
              if (data.reviews.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text(l.bizFeedback, style: style.titleLarge),
                for (final review in data.reviews)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.guestRating(review.rating),
                          style: style.labelLarge,
                        ),
                        if (review.createdAt case final createdAt?)
                          Text(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(createdAt),
                            style: style.bodySmall,
                          ),
                        Text(review.text),
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
