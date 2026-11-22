import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/app_localizations.dart';

class RestaurantListingPhoto {
  const RestaurantListingPhoto(
    this.id,
    this.title,
    this.author,
    this.license,
    this.licensePath, {
    this.captureYear,
  });

  final String id, title, author, license, licensePath;
  final int? captureYear;

  String get asset => 'assets/restaurant-covers/$id.jpg';
  Uri get source => Uri.https(
    'commons.wikimedia.org',
    '/wiki/File:${title.replaceAll(' ', '_')}',
  );
  Uri get licenseUrl => Uri.https('creativecommons.org', licensePath);

  String label(AppLocalizations l) => captureYear == null
      ? l.restaurantIllustrativePhoto
      : l.restaurantVenuePhotoYear(DateTime(captureYear!));
}

const _listingPhotos = [
  RestaurantListingPhoto(
    'alex-delices-raml',
    'Interior of Délices Patisserie 02.jpg',
    'Marsupium',
    'CC BY 4.0',
    '/licenses/by/4.0/',
    captureYear: 2024,
  ),
  RestaurantListingPhoto(
    'alex-trianon-le-salon',
    '2010 Alexandria Egypt 4717664543.jpg',
    'Mohamed Adel',
    'CC BY-SA 2.0',
    '/licenses/by-sa/2.0/',
    captureYear: 2010,
  ),
  RestaurantListingPhoto(
    'alex-mohamed-ahmed-raml',
    'Ful medames.jpg',
    'Zachbe',
    'CC BY-SA 3.0',
    '/licenses/by-sa/3.0/',
  ),
  RestaurantListingPhoto(
    'alex-balbaa-sidi-beshr',
    'Main dish. A plate of Kofta (3997518877).jpg',
    'Jadi',
    'CC BY 2.0',
    '/licenses/by/2.0/',
  ),
  RestaurantListingPhoto(
    'alex-sea-gull-el-max',
    'Shrimp prawns grilling grills cooking food.jpg',
    'Jon Sullivan',
    'Public domain',
    '/publicdomain/mark/1.0/',
  ),
  RestaurantListingPhoto(
    'alex-bruxies-fouad',
    'Iced latte.jpg',
    'Kritzolina',
    'CC BY-SA 4.0',
    '/licenses/by-sa/4.0/',
  ),
  RestaurantListingPhoto(
    'alex-cilantro-alex-library',
    'Cappuccino on the table.jpg',
    'Leontereyes',
    'CC BY-SA 4.0',
    '/licenses/by-sa/4.0/',
  ),
  RestaurantListingPhoto(
    'alex-costa-san-stefano',
    'Breakfast on a table (Unsplash).jpg',
    'Katerina Pavlickova',
    'CC0 1.0',
    '/publicdomain/zero/1.0/',
  ),
  RestaurantListingPhoto(
    'alex-holmes-city-centre',
    'Cheeseburger closeup.jpg',
    'Amin',
    'CC BY-SA 4.0',
    '/licenses/by-sa/4.0/',
  ),
  RestaurantListingPhoto(
    'alex-minouche-san-stefano',
    'Margherita Pizza.jpg',
    'Robertodan',
    'CC BY-SA 3.0',
    '/licenses/by-sa/3.0/',
  ),
];

final restaurantListingPhotos = Map.unmodifiable({
  for (final photo in _listingPhotos) photo.id: photo,
});

class RestaurantListingCover extends StatelessWidget {
  const RestaurantListingCover({super.key, required this.photo});
  final RestaurantListingPhoto photo;

  @override
  Widget build(BuildContext context) {
    final cover = Image.asset(
      photo.asset,
      fit: BoxFit.cover,
      cacheWidth: 1000,
      excludeFromSemantics: true,
    );
    if (photo.captureYear == null) return cover;

    final l = AppLocalizations.of(context);
    final reduceTransparency = MediaQuery.highContrastOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        cover,
        PositionedDirectional(
          start: 10,
          bottom: 10,
          end: 10,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: reduceTransparency
                    ? Colors.black
                    : Colors.black.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Text(
                  photo.label(l),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RestaurantPhotoCredit extends StatelessWidget {
  const RestaurantPhotoCredit({super.key, required this.photo});
  final RestaurantListingPhoto photo;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.restaurantPhotoCredits),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(photo.title),
                  Text('${photo.author} · ${photo.license}'),
                  if (photo.captureYear == null) Text(photo.label(l)),
                  const SizedBox(height: 8),
                  Text(l.restaurantPhotoChanges),
                  TextButton(
                    onPressed: () => launchUrl(
                      photo.source,
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(l.restaurantPhotoSource),
                  ),
                  TextButton(
                    onPressed: () => launchUrl(
                      photo.licenseUrl,
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(l.restaurantPhotoLicense),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ],
          ),
        ),
        child: Text(l.restaurantPhotoCredits),
      ),
    );
  }
}
