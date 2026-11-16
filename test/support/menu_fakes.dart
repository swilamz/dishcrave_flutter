import 'dart:async';

import 'package:dishcrave_flutter/business_menu.dart';
import 'package:dishcrave_flutter/menu_recognition.dart';

class MenuMemoryRepository implements BusinessMenuRepository {
  MenuMemoryRepository({
    List<BusinessMenuItem> items = const [],
    String manager = 'owner',
  }) : record = BusinessMenuData('restaurant', {
         'name': 'Test Café',
         'managerUids': [manager],
         'menuVersion': 0,
         'menuItems': items.map((v) => v.toJson()).toList(),
       });
  BusinessMenuData record;
  int saves = 0;
  bool fail = false;
  Completer<void>? pending;
  List<BusinessMenuItem>? savedItems;
  String? savedId, savedUid, lastRequestId;
  @override
  Stream<BusinessMenuData?> watch(String id) => Stream.value(record);
  @override
  Future<void> save(
    String id,
    String uid,
    List<BusinessMenuItem> items,
    int revision,
    String requestId,
  ) async {
    saves++;
    savedId = id;
    savedUid = uid;
    lastRequestId = requestId;
    if (pending != null) await pending!.future;
    if (fail) throw StateError('offline');
    if (!record.managers.contains(uid) || record.revision != revision) {
      throw StateError('conflict');
    }
    savedItems = List.of(items);
    record = BusinessMenuData(id, {
      'name': record.name,
      'managerUids': record.managers,
      'menuVersion': revision + 1,
      'menuItems': items.map((v) => v.toJson()).toList(),
    });
  }
}

class MenuTestRecognizer implements MenuRecognizer {
  MenuTestRecognizer(this.items);
  final List<BusinessMenuItem> items;
  bool fail = false;
  @override
  Future<List<BusinessMenuItem>> recognize(String path) async {
    if (fail) throw StateError('OCR unavailable');
    return items;
  }
}
