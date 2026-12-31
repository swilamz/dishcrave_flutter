import 'local_media_client.dart';

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_device_writes.dart';
import 'menu_scan_draft.dart';
import 'home_feed_cache.dart';
export 'account_device_writes.dart' show closingAccountsOnDevice;

String storyDraftPrefix(String uid) =>
    'storyDraft.v2.${base64Url.encode(utf8.encode(uid))}.';

Future<void> clearClosureDrafts(String uid, {String? avatarPath}) async {
  await stopAccountWrites(uid);
  LocalMediaClient.shared.clearSession(uid: uid);
  await LocalMediaClient.shared.diskCache?.idle;
  final preferences = await SharedPreferences.getInstance();
  final keys = {
    HomeFeedCache.key(uid),
    'passport.v1.$uid',
    'passport.issued.$uid',
    'social.pendingFollowMigration.$uid',
    'social.followMigration.$uid',
  };
  try {
    final state = jsonDecode(preferences.getString('social.state') ?? 'null');
    if (state is Map && state['profileUserId'] == uid) {
      keys.addAll(['social.state', 'savedRestaurants']);
    }
  } on FormatException {
    // Never remove an unidentifiable shared snapshot.
  }
  final cleared = await Future.wait(
    keys.where(preferences.containsKey).map(preferences.remove).toList(),
  );
  if (cleared.contains(false)) throw StateError('Account cleanup failed.');
  final base = 'mediaDraft.$uid';
  final prefix = storyDraftPrefix(uid);
  final drafts = preferences
      .getKeys()
      .where((key) => key == base || key.startsWith(prefix))
      .toList();
  final files = <String>{?avatarPath};
  for (final draftKey in drafts) {
    try {
      final data = jsonDecode(preferences.getString(draftKey) ?? 'null');
      if (data is Map && data['media'] is List) {
        for (final item in data['media'] as List) {
          if (item case {'path': final String path}) files.add(path);
        }
      }
    } on FormatException {
      // The corrupted draft has no recoverable paths.
    }
  }
  if (files.any((path) => _copiedMediaName.hasMatch(path.split('/').last))) {
    final documents = await getApplicationDocumentsDirectory();
    final folder = '${documents.path}/dishcrave-media';
    for (final path in files) {
      if (path.startsWith('$folder/') &&
          _copiedMediaName.hasMatch(path.substring(folder.length + 1)) &&
          await File(path).exists()) {
        await File(path).delete();
      }
    }
  }
  for (final key in drafts) {
    if (!await preferences.remove(key)) {
      throw StateError('Could not remove the deleted account’s local draft.');
    }
  }
  if (preferences.getString('mediaDraftPicker') case final picker?
      when picker.startsWith(prefix)) {
    await preferences.remove('mediaDraftPicker');
  }

  final scans = MenuScanDraftStore();
  for (final key in preferences.getKeys()) {
    const prefix = 'menu_scan_v2_';
    if (!key.startsWith(prefix)) continue;
    String owner;
    try {
      owner = utf8.decode(base64Url.decode(key.substring(prefix.length)));
    } on FormatException {
      continue;
    }
    if (owner.startsWith('$uid/')) {
      await scans.clear(uid, owner.substring(uid.length + 1));
    }
  }
}

final _copiedMediaName = RegExp(r'^\d{12,18}\.[a-z0-9]{1,6}$');
