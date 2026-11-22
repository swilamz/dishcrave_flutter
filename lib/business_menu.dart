import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';
import 'restaurant_profile_repository.dart';

String newMenuId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

const menuCurrencies = ['EGP', 'USD', 'EUR', 'GBP', 'SAR', 'AED'];
const _unchanged = Object();

/// An explicitly printed variation or add-on. Null is an unknown price, not free.
class MenuOption {
  const MenuOption({
    required this.name,
    required this.priceCents,
    this.appliesTo,
    this.sourceText,
  });
  final String name;
  final int? priceCents;
  final String? appliesTo, sourceText;
  Map<String, dynamic> toJson() => {
    'name': name,
    'priceCents': priceCents,
    if (appliesTo != null) 'appliesTo': appliesTo,
    if (sourceText != null) 'sourceText': sourceText,
  };
  static MenuOption? parse(Object? value) {
    if (value is! Map ||
        !_menuName(value['name']) ||
        !_menuCents(value['priceCents']) ||
        !_optionalString(value['appliesTo'], 200) ||
        !_optionalString(value['sourceText'], 2000)) {
      return null;
    }
    return MenuOption(
      name: value['name'],
      priceCents: value['priceCents'],
      appliesTo: value['appliesTo'],
      sourceText: value['sourceText'],
    );
  }
}

bool _menuName(Object? value) =>
    value is String && value.trim().isNotEmpty && value.length <= 120;
bool _menuCents(Object? value) =>
    value == null || value is int && value >= 0 && value <= 100000000;
bool _optionalString(Object? value, int max) =>
    value == null || value is String && value.length <= max;

class BusinessMenuItem {
  const BusinessMenuItem({
    required this.id,
    required this.name,
    required this.priceCents,
    this.category = '',
    this.currency = 'EGP',
    this.schemaVersion = 2,
    this.originalName,
    this.normalizedName,
    this.sourceCategory,
    this.description,
    this.variants = const [],
    this.modifiers = const [],
    this.sourcePage,
    this.sourceMediaId,
    this.sourceText,
    this.warnings = const [],
    this.reviewStatus = 'approved',
  });
  final String id, name, category, reviewStatus;
  final int? priceCents, sourcePage;
  final int schemaVersion;
  final String? currency,
      originalName,
      normalizedName,
      sourceCategory,
      description,
      sourceMediaId,
      sourceText;
  final List<MenuOption> variants, modifiers;
  final List<String> warnings;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'priceCents': priceCents,
    'currency': currency,
    'schemaVersion': schemaVersion,
    'reviewStatus': reviewStatus,
    'variants': variants.map((v) => v.toJson()).toList(),
    'modifiers': modifiers.map((v) => v.toJson()).toList(),
    'warnings': warnings,
    if (originalName != null) 'originalName': originalName,
    if (normalizedName != null) 'normalizedName': normalizedName,
    if (sourceCategory != null) 'sourceCategory': sourceCategory,
    if (description != null) 'description': description,
    if (sourcePage != null) 'sourcePage': sourcePage,
    if (sourceMediaId != null) 'sourceMediaId': sourceMediaId,
    if (sourceText != null) 'sourceText': sourceText,
  };

  BusinessMenuItem copyWith({
    String? id,
    String? name,
    String? category,
    String? reviewStatus,
    Object? priceCents = _unchanged,
    Object? currency = _unchanged,
    Object? originalName = _unchanged,
    Object? normalizedName = _unchanged,
    Object? sourceCategory = _unchanged,
    Object? description = _unchanged,
    Object? sourcePage = _unchanged,
    Object? sourceMediaId = _unchanged,
    Object? sourceText = _unchanged,
    List<MenuOption>? variants,
    List<MenuOption>? modifiers,
    List<String>? warnings,
  }) => BusinessMenuItem(
    id: id ?? this.id,
    name: name ?? this.name,
    category: category ?? this.category,
    priceCents: identical(priceCents, _unchanged)
        ? this.priceCents
        : priceCents as int?,
    currency: identical(currency, _unchanged)
        ? this.currency
        : currency as String?,
    originalName: identical(originalName, _unchanged)
        ? this.originalName
        : originalName as String?,
    normalizedName: identical(normalizedName, _unchanged)
        ? this.normalizedName
        : normalizedName as String?,
    sourceCategory: identical(sourceCategory, _unchanged)
        ? this.sourceCategory
        : sourceCategory as String?,
    description: identical(description, _unchanged)
        ? this.description
        : description as String?,
    sourcePage: identical(sourcePage, _unchanged)
        ? this.sourcePage
        : sourcePage as int?,
    sourceMediaId: identical(sourceMediaId, _unchanged)
        ? this.sourceMediaId
        : sourceMediaId as String?,
    sourceText: identical(sourceText, _unchanged)
        ? this.sourceText
        : sourceText as String?,
    variants: variants ?? this.variants,
    modifiers: modifiers ?? this.modifiers,
    warnings: warnings ?? this.warnings,
    reviewStatus: reviewStatus ?? this.reviewStatus,
  );

  static BusinessMenuItem? parse(Object? input) {
    if (input is! Map) return null;
    final id = input['id'],
        name = input['name'],
        cents = input['priceCents'],
        category = input['category'] ?? '';
    if (id is! String ||
        id.isEmpty ||
        id.length > 128 ||
        !_menuName(name) ||
        !input.containsKey('priceCents') ||
        !_menuCents(cents) ||
        category is! String ||
        category.length > 80 ||
        (input['currency'] != null &&
            !menuCurrencies.contains(input['currency'])) ||
        ![null, 1, 2].contains(input['schemaVersion']) ||
        ![null, 'pending', 'approved'].contains(input['reviewStatus'])) {
      return null;
    }
    for (final key in ['originalName', 'normalizedName', 'sourceCategory']) {
      if (!_optionalString(input[key], key == 'sourceCategory' ? 80 : 120)) {
        return null;
      }
    }
    if (!_optionalString(input['description'], 1000) ||
        !_optionalString(input['sourceText'], 4000) ||
        !_optionalString(input['sourceMediaId'], 128)) {
      return null;
    }
    final page = input['sourcePage'];
    if (page != null && (page is! int || page < 1 || page > 6)) return null;
    final options = <String, List<MenuOption>>{};
    for (final key in ['variants', 'modifiers']) {
      final raw = input[key] ?? [];
      if (raw is! List || raw.length > 20) return null;
      final parsed = raw.map(MenuOption.parse).toList();
      if (parsed.any((v) => v == null)) return null;
      options[key] = List.unmodifiable(parsed.cast<MenuOption>());
    }
    final warnings = input['warnings'] ?? [];
    if (warnings is! List ||
        warnings.length > 20 ||
        warnings.any((v) => v is! String || v.length > 100)) {
      return null;
    }
    return BusinessMenuItem(
      id: id,
      name: name,
      priceCents: cents,
      category: category,
      currency: input['currency'],
      originalName: input['originalName'],
      normalizedName: input['normalizedName'],
      sourceCategory: input['sourceCategory'],
      description: input['description'],
      variants: options['variants']!,
      modifiers: options['modifiers']!,
      sourcePage: page,
      sourceMediaId: input['sourceMediaId'],
      sourceText: input['sourceText'],
      warnings: List.unmodifiable(warnings.cast<String>()),
      reviewStatus: input['reviewStatus'] ?? 'approved',
    );
  }
}

class BusinessMenuData {
  BusinessMenuData(this.id, Map<String, dynamic> data)
    : _restaurant = RestaurantProfileData(id, data),
      managers = List<String>.unmodifiable(
        (data['managerUids'] as List? ?? []).whereType<String>(),
      ),
      revision = (data['menuVersion'] as num?)?.toInt() ?? 0,
      items = List<BusinessMenuItem>.unmodifiable(
        (data['menuItems'] as List? ?? [])
            .map(BusinessMenuItem.parse)
            .whereType<BusinessMenuItem>(),
      );
  final String id;
  final RestaurantProfileData _restaurant;
  String get name => _restaurant.name;
  bool canManage(String? uid) => _restaurant.canManage(uid);
  final List<String> managers;
  final int revision;
  final List<BusinessMenuItem> items;
}

abstract class BusinessMenuRepository {
  Stream<BusinessMenuData?> watch(String id);
  Future<void> save(
    String id,
    String uid,
    List<BusinessMenuItem> items,
    int revision,
    String requestId,
  );
}

class CloudBusinessMenuRepository implements BusinessMenuRepository {
  CloudBusinessMenuRepository({FirebaseFirestore? db, LocalMediaClient? client})
    : db = db ?? FirebaseFirestore.instance,
      client = client ?? LocalMediaClient.shared;
  final FirebaseFirestore db;
  final LocalMediaClient client;
  @override
  Stream<BusinessMenuData?> watch(String id) => db
      .doc('restaurants/$id')
      .snapshots()
      .map((d) => d.exists ? BusinessMenuData(d.id, d.data()!) : null);
  @override
  Future<void> save(
    String id,
    String uid,
    List<BusinessMenuItem> items,
    int revision,
    String requestId,
  ) async {
    final result = await client.socialRequest(
      '/v1/business/restaurants/${Uri.encodeComponent(id)}/menu',
      {
        'items': items.map((item) => item.toJson()).toList(),
        'expectedRevision': revision,
        'requestId': requestId,
      },
      method: 'PUT',
      expectedUid: uid,
    );
    if (result['saved'] != true) {
      throw const MediaFailure('Menu save was not confirmed.');
    }
  }
}
