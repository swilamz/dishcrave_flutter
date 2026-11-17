import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'business.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';
import 'widgets.dart';

/// Never assigns guessed coordinates to imported listings. Maps receives the
/// researched address; the provider resolves it and lets the visitor confirm.
class RestaurantDirections extends StatefulWidget {
  const RestaurantDirections({super.key, required this.query});
  final String query;
  @override
  State<RestaurantDirections> createState() => _RestaurantDirectionsState();
}

class _RestaurantDirectionsState extends State<RestaurantDirections> {
  late final source = FirebaseFirestore.instance
      .collection('restaurants')
      .orderBy('name')
      .limit(50)
      .snapshots();
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.dirMapHint,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: source,
            builder: (context, s) {
              if (s.hasError) return Text(l.bizLoadError);
              if (!s.hasData) return const LinearProgressIndicator();
              return Column(
                children: [
                  for (final d in s.data!.docs)
                    if (restaurantMatches(
                      RestaurantProfileData(d.id, d.data()),
                      widget.query,
                    ))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(d.data()['name'] as String? ?? ''),
                        subtitle: Text(d.data()['address'] as String? ?? ''),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RestaurantBusinessProfile(id: d.id),
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: l.dirAddressOnly,
                          icon: const Icon(Icons.directions_outlined),
                          onPressed: () async {
                            final uri = RestaurantProfileData(
                              d.id,
                              d.data(),
                            ).directionsUri;
                            if (uri == null ||
                                !await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                )) {
                              if (context.mounted) {
                                notice(context, l.bizLoadError);
                              }
                            }
                          },
                        ),
                      ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
