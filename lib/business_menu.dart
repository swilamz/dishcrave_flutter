import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';

String newMenuId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class BusinessMenuItem {
  const BusinessMenuItem({
    required this.id,
    required this.name,
    required this.priceCents,
    this.category = '',
  });
  final String id, name, category;
  final int priceCents;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'priceCents': priceCents,
    'currency': 'EGP',
  };
  static BusinessMenuItem? parse(Object? input) {
    if (input is! Map) return null;
    final id = input['id'],
        name = input['name'],
        cents = input['priceCents'],
        category = input['category'];
    if (id is! String ||
        name is! String ||
        name.trim().isEmpty ||
        cents is! int ||
        cents < 0 ||
        input['currency'] != 'EGP') {
      return null;
    }
    return BusinessMenuItem(
      id: id,
      name: name,
      priceCents: cents,
      category: category is String ? category : '',
    );
  }
}

class BusinessMenuData {
  BusinessMenuData(this.id, Map<String, dynamic> data)
    : name = data['name'] as String? ?? '',
      managers = List<String>.unmodifiable(
        (data['managerUids'] as List? ?? []).whereType<String>(),
      ),
      revision = (data['menuVersion'] as num?)?.toInt() ?? 0,
      items = List<BusinessMenuItem>.unmodifiable(
        (data['menuItems'] as List? ?? [])
            .map(BusinessMenuItem.parse)
            .whereType<BusinessMenuItem>(),
      );
  final String id, name;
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
