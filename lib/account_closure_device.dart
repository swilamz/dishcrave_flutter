import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'menu_scan_draft.dart';

/// Stops detached composer callbacks from rewriting a draft after sign-out.
final closingAccountsOnDevice = <String>{};

String storyDraftPrefix(String uid) =>
    'storyDraft.v2.${base64Url.encode(utf8.encode(uid))}.';

Future<void> clearClosureDrafts(String uid, {String? avatarPath}) async {
  closingAccountsOnDevice.add(uid);
  final preferences = await SharedPreferences.getInstance();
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
