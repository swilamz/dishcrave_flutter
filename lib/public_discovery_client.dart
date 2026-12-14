import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:http/http.dart' as http;

import 'restaurant_catalog.dart';
import 'restaurant_profile_repository.dart';

typedef PublicRestaurantDetail = ({
  RestaurantProfileData restaurant,
  List<({int rating, String text, DateTime? createdAt})> reviews,
});

/// The guest API uses a separate read-only client with no Firebase token source.
class PublicDiscoveryClient {
  PublicDiscoveryClient({required this.base, http.Client? client})
    : _client = client ?? http.Client();

  static final configuredBase = parseBase(
    const String.fromEnvironment('PUBLIC_DISCOVERY_BASE_URL'),
  );
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  final Uri base;
  final http.Client _client;

  static Uri? parseBase(String configured) {
    final uri = Uri.tryParse(configured);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.hasQuery ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        (uri.scheme != 'https' && (kReleaseMode || uri.scheme != 'http'))) {
      return null;
    }
    return uri;
  }

  RestaurantCatalog catalog() => RestaurantCatalog((after, _) async {
    final path = base
        .resolve('/v1/discovery/restaurants')
        .replace(queryParameters: after == null ? null : {'after': after});
    final data = await _get(path);
    final entries = data['restaurants'];
    final next = data['next'];
    if (entries is! List ||
        entries.length > 24 ||
        (next != null && (next is! String || !_id.hasMatch(next)))) {
      throw const FormatException('Invalid discovery page.');
    }
    return (
      rows: entries.map(_listing).toList(),
      cached: false,
      next: next as String?,
    );
  });

  Future<PublicRestaurantDetail> detail(String id) async {
    if (!_id.hasMatch(id)) {
      throw const FormatException('Invalid restaurant ID.');
    }
    final data = await _get(base.resolve('/v1/discovery/restaurants/$id'));
    final row = _listing(data['restaurant']);
    if (row.id != id) throw const FormatException('Wrong restaurant ID.');
    final reviews = data['reviews'];
    return (
      restaurant: row,
      reviews: [
        if (reviews is List)
          for (final review in reviews.take(8))
            if (review is Map &&
                review['rating'] is int &&
                review['rating'] >= 1 &&
                review['rating'] <= 5 &&
                review['text'] is String)
              (
                rating: review['rating'] as int,
                text: review['text'] as String,
                createdAt: review['createdAt'] is String
                    ? DateTime.tryParse(review['createdAt'] as String)
                    : null,
              ),
      ],
    );
  }

  RestaurantProfileData _listing(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        !_id.hasMatch(value['id'] as String) ||
        value['name'] is! String ||
        !['approved', 'unclaimed'].contains(value['verificationStatus'])) {
      throw const FormatException('Invalid restaurant listing.');
    }
    // The guest client can only render public metadata and confirmed coordinates.
    const fields = {
      'name',
      'customerRating',
      'nameAr',
      'brand',
      'branch',
      'city',
      'neighborhood',
      'address',
      'addressAr',
      'location',
      'category',
      'cuisine',
      'categories',
      'description',
      'hours',
      'verificationStatus',
      'restaurantAvailability',
      'availabilityEvidence',
      'menuCoverage',
      'menuScope',
      'menuSourceUrl',
      'menuVerifiedAt',
      'menuUpdatedAt',
      'hoursEvidence',
      'openingSchedule',
      'diningEvidence',
      'dietaryEvidence',
      'research',
      'latitude',
      'longitude',
      'locationEvidenceVerified',
      'locationEvidence',
      'googlePlaceId',
      'placeIdEvidenceVerified',
      'placeIdEvidence',
      'menuItems',
    };
    return RestaurantProfileData.public(value['id'] as String, {
      for (final entry in value.entries)
        if (fields.contains(entry.key)) entry.key: entry.value,
    });
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      await response.stream.listen((_) {}).cancel();
      throw const FormatException('Public discovery unavailable.');
    }
    final bytes = await response.stream
        .fold(BytesBuilder(copy: false), (body, chunk) {
          if (body.length + chunk.length > 512 * 1024) {
            throw const FormatException(
              'Discovery response exceeded its limit.',
            );
          }
          return body..add(chunk);
        })
        .timeout(const Duration(seconds: 10));
    final data = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid discovery response.');
    }
    return data;
  }

  void close() => _client.close();
}
