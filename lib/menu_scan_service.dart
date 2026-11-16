import 'dart:io';

import 'business_menu.dart';
import 'local_media_client.dart';

class MenuScanResult {
  const MenuScanResult(this.items, {this.warnings = const []});
  final List<BusinessMenuItem> items;
  final List<String> warnings;
  factory MenuScanResult.parse(Map<String, dynamic> json) {
    final raw = json['items'];
    if (raw is! List || raw.length > 100) {
      throw const FormatException('Invalid menu results');
    }
    final items = <BusinessMenuItem>[];
    final ids = <String>{};
    for (final value in raw) {
      final item = BusinessMenuItem.parse(value);
      if (item == null || !ids.add(item.id)) {
        throw const FormatException('Invalid menu item');
      }
      // An external extractor can never approve the owner's menu.
      items.add(item.copyWith(reviewStatus: 'pending'));
    }
    final warnings = json['warnings'] ?? [];
    if (warnings is! List || warnings.any((v) => v is! String)) {
      throw const FormatException('Invalid menu warnings');
    }
    return MenuScanResult(items, warnings: warnings.cast<String>());
  }
}

abstract class MenuScanService {
  Future<MenuScanResult> analyze({
    required String restaurantId,
    required String uid,
    required List<String> paths,
    required String requestId,
    void Function(double)? onUpload,
  });
}

/// Uploads through the existing authenticated media service; only stable IDs
/// cross the extraction API. Provider credentials stay on the MacBook backend.
class CloudMenuScanService implements MenuScanService {
  CloudMenuScanService({LocalMediaClient? client})
    : client = client ?? LocalMediaClient.shared;
  final LocalMediaClient client;
  final _uploads = <String, String>{};
  @override
  Future<MenuScanResult> analyze({
    required String restaurantId,
    required String uid,
    required List<String> paths,
    required String requestId,
    void Function(double)? onUpload,
  }) async {
    if (paths.isEmpty || paths.length > 6) {
      throw const FormatException('One to six pages required');
    }
    final ids = <String>[];
    for (var i = 0; i < paths.length; i++) {
      if (client.userId != uid) throw const MediaFailure('Account changed');
      final file = File(paths[i]);
      if (await file.length() > 15 * 1024 * 1024) {
        throw const MediaFailure('Menu image exceeds 15 MB');
      }
      final key = '$uid/$requestId/$i';
      var id = _uploads[key];
      if (id == null) {
        final upload = await client.upload(
          paths[i],
          'menuscan-$requestId',
          i,
          onProgress: (value) => onUpload?.call((i + value) / paths.length),
        );
        id = upload['mediaId'] as String?;
        if (id == null || upload['mediaType'] != 'image') {
          throw const FormatException('Invalid uploaded menu image');
        }
        _uploads[key] = id;
      }
      ids.add(id);
      onUpload?.call((i + 1) / paths.length);
    }
    final response = await client.socialRequest(
      '/v1/business/restaurants/${Uri.encodeComponent(restaurantId)}/menu/scan',
      {'mediaIds': ids, 'requestId': requestId},
      expectedUid: uid,
      timeout: const Duration(seconds: 110),
    );
    return MenuScanResult.parse(response);
  }
}
