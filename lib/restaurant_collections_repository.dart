import 'local_media_client.dart';

class RestaurantCollection {
  RestaurantCollection._(
    this.id,
    this.name,
    this.count,
    this.revision,
    this.restaurantIds,
  );

  factory RestaurantCollection.parse(Object? value, {bool detail = false}) {
    if (value is! Map ||
        value['id'] is! String ||
        !_collectionId.hasMatch(value['id'] as String) ||
        value['name'] is! String ||
        value['count'] is! int ||
        value['revision'] is! int) {
      throw const FormatException('Invalid collection response.');
    }
    final ids = <String>[];
    if (detail) {
      final items = value['restaurantIds'];
      if (items is! List ||
          items.length > 100 ||
          items.length != value['count'] ||
          items.any(
            (item) => item is! String || !_restaurantId.hasMatch(item),
          ) ||
          items.toSet().length != items.length) {
        throw const FormatException('Invalid collection places.');
      }
      ids.addAll(items.cast<String>());
    }
    return RestaurantCollection._(
      value['id'],
      value['name'],
      value['count'],
      value['revision'],
      List.unmodifiable(ids),
    );
  }

  static final _collectionId = RegExp(r'^[A-Za-z0-9_-]{20,64}$');
  static final _restaurantId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  final String id, name;
  final int count, revision;
  final List<String> restaurantIds;
}

typedef RestaurantCollectionsPage = ({
  List<RestaurantCollection> collections,
  String? next,
});

class RestaurantCollectionsRepository {
  const RestaurantCollectionsRepository({
    required this.uid,
    required this.media,
    required this.isCurrent,
    required this.revisionChanges,
    required this.newId,
  });

  static const _base = '/v1/me/restaurant-collections';
  final String uid;
  final LocalMediaClient media;
  final bool Function() isCurrent;
  final Stream<int> revisionChanges;
  final String Function() newId;
  bool get active => isCurrent() && media.userId == uid;

  void _checkSession() {
    if (!active) {
      throw const MediaFailure(
        'Account changed.',
        code: 'collection_account_changed',
      );
    }
  }

  Future<Map<String, dynamic>> _request(
    String path,
    String method, [
    Map<String, dynamic> body = const {},
  ]) async {
    _checkSession();
    final result = await media.socialRequest(
      path,
      body,
      method: method,
      expectedUid: uid,
      checkSession: _checkSession,
    );
    _checkSession();
    return result;
  }

  Future<RestaurantCollectionsPage> page([String? after]) async {
    final path = after == null
        ? _base
        : '$_base?after=${Uri.encodeQueryComponent(after)}';
    final result = await _request(path, 'GET');
    final rows = result['collections'], next = result['next'];
    if (rows is! List || (next != null && next is! String)) {
      throw const FormatException('Invalid collections page.');
    }
    return (
      collections: rows.map(RestaurantCollection.parse).toList(),
      next: next as String?,
    );
  }

  Future<RestaurantCollection> read(String id) async =>
      RestaurantCollection.parse(
        await _request('$_base/${Uri.encodeComponent(id)}', 'GET'),
        detail: true,
      );

  Future<RestaurantCollection> create(String id, String name) async =>
      RestaurantCollection.parse(
        await _request(_base, 'POST', {'id': id, 'name': name}),
        detail: true,
      );

  Future<RestaurantCollection> rename(
    RestaurantCollection current,
    String name,
  ) => _edit(current, 'rename', {'name': name});

  Future<RestaurantCollection> setMembership(
    RestaurantCollection current,
    String restaurantId,
    bool selected,
  ) => _edit(current, selected ? 'add' : 'remove', {
    'restaurantId': restaurantId,
  });

  Future<RestaurantCollection> _edit(
    RestaurantCollection current,
    String action,
    Map<String, dynamic> fields,
  ) async => RestaurantCollection.parse(
    await _request('$_base/${Uri.encodeComponent(current.id)}', 'PATCH', {
      'action': action,
      'expectedRevision': current.revision,
      ...fields,
    }),
    detail: true,
  );

  Future<void> delete(RestaurantCollection current) async {
    final result = await _request(
      '$_base/${Uri.encodeComponent(current.id)}',
      'DELETE',
      {'expectedRevision': current.revision},
    );
    if (result['deleted'] != true) {
      throw const FormatException('Collection deletion was not confirmed.');
    }
  }
}
