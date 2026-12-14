import 'package:flutter/material.dart';

import 'business_menu_widgets.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_catalog.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_profile_repository.dart';

class RestaurantFilterButton extends StatelessWidget {
  const RestaurantFilterButton({
    super.key,
    required this.catalog,
    required this.filters,
    required this.onChanged,
  });
  final RestaurantCatalog catalog;
  final RestaurantFilters filters;
  final ValueChanged<RestaurantFilters> onChanged;

  int get activeCount => [
    filters.cuisine,
    filters.neighborhood,
    filters.city,
    filters.availability,
    filters.dining,
    filters.dietary,
    filters.itemBudget,
    if (filters.openNow) true,
  ].whereType<Object>().length;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed:
                catalog.rows?.isNotEmpty == true ||
                    filters != noRestaurantFilters
                ? () async {
                    final next = await showModalBottomSheet<RestaurantFilters>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => _FiltersSheet(
                        initial: filters,
                        rows: catalog.rows ?? const [],
                      ),
                    );
                    if (next != null && context.mounted) onChanged(next);
                  }
                : null,
            icon: Icon(
              filters == noRestaurantFilters
                  ? Icons.tune
                  : Icons.filter_alt_outlined,
            ),
            label: Text(
              [
                AppLocalizations.of(context).discoveryFilters,
                if (activeCount > 0)
                  '(${MaterialLocalizations.of(context).formatDecimal(activeCount)})',
              ].join(' '),
            ),
          ),
          if (filters != noRestaurantFilters)
            TextButton(
              onPressed: () => onChanged(noRestaurantFilters),
              child: Text(AppLocalizations.of(context).discoveryClearFilters),
            ),
        ],
      ),
    ),
  );
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({required this.initial, required this.rows});
  final RestaurantFilters initial;
  final List<RestaurantProfileData> rows;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late String? cuisine = widget.initial.cuisine,
      city = widget.initial.city,
      neighborhood = widget.initial.neighborhood,
      availability = widget.initial.availability,
      dining = widget.initial.dining,
      dietary = widget.initial.dietary;
  late int? budget = widget.initial.itemBudget;
  late bool openNow = widget.initial.openNow;
  final budgetLimits = const [10000, 15000, 25000, 50000];

  Widget select(
    String label,
    String? current,
    Map<String, String> values,
    ValueChanged<String?> change,
  ) {
    if (values.isEmpty && current == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final shown = {
      ...values,
      if (current != null && !values.containsKey(current)) current: current,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        initialValue: current ?? '',
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          DropdownMenuItem(value: '', child: Text(l.discoveryFilterAny)),
          for (final entry in shown.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) => change(value == '' ? null : value),
      ),
    );
  }

  Map<String, String> textOptions(Iterable<String> values) => {
    for (final value
        in (values.where((value) => value.isNotEmpty).toSet().toList()..sort()))
      value: value,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final rows = widget.rows;
    final availabilityOptions = {
      'operating': l.discoveryOperating,
      'temporarily_closed': l.discoveryTemporarilyClosed,
      'permanently_closed': l.discoveryPermanentlyClosed,
    };
    final diningOptions = {
      'dine_in': l.discoveryDineIn,
      'takeaway': l.discoveryTakeaway,
    };
    final dietaryOptions = {
      'vegan': l.discoveryVegan,
      'vegetarian': l.discoveryVegetarian,
      'halal': l.discoveryHalal,
      'gluten_free': l.discoveryGlutenFree,
    };
    final hasBudget =
        budget != null ||
        rows.any((row) => lowestPublishedEgpPrice(row) != null);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.discoveryFilters,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                children: [
                  select(
                    l.discoveryCuisine,
                    cuisine,
                    textOptions(rows.expand(restaurantCuisines)),
                    (value) => cuisine = value,
                  ),
                  select(
                    l.discoveryCity,
                    city,
                    textOptions(rows.map((row) => row.city)),
                    (value) => city = value,
                  ),
                  select(
                    l.discoveryNeighborhood,
                    neighborhood,
                    textOptions(rows.map((row) => row.neighborhood)),
                    (value) => neighborhood = value,
                  ),
                  select(l.discoveryAvailability, availability, {
                    for (final key in availabilityValues)
                      if (key == availability ||
                          rows.any((row) => row.verifiedAvailability == key))
                        key: availabilityOptions[key]!,
                  }, (value) => availability = value),
                  select(l.discoveryDining, dining, {
                    for (final key in diningValues)
                      if (key == dining ||
                          rows.any(
                            (row) => row
                                .verifiedOptions('diningEvidence')
                                .contains(key),
                          ))
                        key: diningOptions[key]!,
                  }, (value) => dining = value),
                  select(l.discoveryDietary, dietary, {
                    for (final key in dietaryValues)
                      if (key == dietary ||
                          rows.any(
                            (row) => row
                                .verifiedOptions('dietaryEvidence')
                                .contains(key),
                          ))
                        key: dietaryOptions[key]!,
                  }, (value) => dietary = value),
                  if (hasBudget) ...[
                    select(
                      l.discoveryMenuBudget,
                      budget?.toString(),
                      {
                        for (final limit in budgetLimits)
                          '$limit': l.discoveryBudgetLimit(
                            menuPrice(context, limit),
                          ),
                      },
                      (value) =>
                          budget = value == null ? null : int.tryParse(value),
                    ),
                    Text(
                      l.discoveryBudgetExplanation,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (openNow || rows.any((row) => row.openingSchedule != null))
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.discoveryOpenNow),
                      subtitle: Text(l.discoveryHoursEvidence),
                      value: openNow,
                      onChanged: (value) => setState(() => openNow = value),
                    ),
                ],
              ),
            ),
            const Divider(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, (
                cuisine: cuisine,
                neighborhood: neighborhood,
                city: city,
                availability: availability,
                dining: dining,
                dietary: dietary,
                itemBudget: budget,
                openNow: openNow,
              )),
              child: Text(l.discoveryApplyFilters),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, noRestaurantFilters),
              child: Text(l.discoveryClearFilters),
            ),
          ],
        ),
      ),
    );
  }
}
