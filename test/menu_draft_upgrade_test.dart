import 'dart:convert';
import 'dart:io';

import 'package:dishcrave_flutter/menu_scan_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _filename = '0123456789abcdef0123456789abcdef.image';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy copied pages resolve inside current support root after iOS container relocation', () async {
    final sandbox = await Directory.systemTemp.createTemp(
      'menu-draft-relocation',
    );
    addTearDown(() => sandbox.delete(recursive: true));
    final oldRoot = await Directory(
      '${sandbox.path}/old-container/menu-scan-drafts',
    ).create(recursive: true);
    final newRoot = await Directory(
      '${sandbox.path}/new-container/menu-scan-drafts',
    ).create(recursive: true);
    final oldImage = await File('${oldRoot.path}/$_filename')
        .writeAsBytes([1, 2, 3]);
    final newImage = await File('${newRoot.path}/$_filename')
        .writeAsBytes([1, 2, 3]);
    final store = MenuScanDraftStore(directory: () async => newRoot);
    SharedPreferences.setMockInitialValues({
      store.key('owner', 'cafe'): jsonEncode({
        'pages': [oldImage.path],
        'sources': {'item': oldImage.path},
        'revision': 7,
      }),
    });
    final draft = await store.load('owner', 'cafe');
    expect(draft!['pages'], [newImage.path]);
    expect(draft['sources'], {'item': newImage.path});
    expect(draft['revision'], 7);
    expect(await oldImage.exists(), isTrue);
  });
  test('new drafts persist portable names and restore copied pages after root relocation', () async {
    SharedPreferences.setMockInitialValues({});
    final sandbox = await Directory.systemTemp.createTemp(
      'menu-draft-portable',
    );
    addTearDown(() => sandbox.delete(recursive: true));
    final oldRoot = await Directory(
      '${sandbox.path}/old-container/menu-scan-drafts',
    ).create(recursive: true);
    final newRoot = await Directory(
      '${sandbox.path}/new-container/menu-scan-drafts',
    ).create(recursive: true);
    final original = await File('${sandbox.path}/original.jpg')
        .writeAsBytes([1, 2, 3]);
    final oldStore = MenuScanDraftStore(directory: () async => oldRoot);
    final copiedPath = await oldStore.keepPage(original.path);
    final filename = copiedPath.split('/').last;
    final newCopy = await File(copiedPath).copy('${newRoot.path}/$filename');
    await oldStore.save('owner', 'cafe', {
      'pages': [copiedPath],
      'sources': {'item': copiedPath},
    });
    final preferences = await SharedPreferences.getInstance();
    final stored = jsonDecode(
      preferences.getString(oldStore.key('owner', 'cafe'))!,
    );
    expect(stored['pages'], ['menu-draft:$filename']);
    expect(stored['sources'], {'item': 'menu-draft:$filename'});
    final newStore = MenuScanDraftStore(directory: () async => newRoot);
    final loaded = await newStore.load('owner', 'cafe');
    expect(loaded!['pages'], [newCopy.path]);
    expect(loaded['sources'], {'item': newCopy.path});
    // Even callers resaving portable records must retain the referenced file.
    await newStore.save('owner', 'cafe', Map<String, dynamic>.from(stored));
    expect(await newCopy.exists(), isTrue);
    await newStore.clear('owner', 'cafe');
    expect(await newCopy.exists(), isFalse);
    expect(await File(copiedPath).exists(), isTrue);
    expect(await original.exists(), isTrue);
  });

  test(
    'migration never rewrites arbitrary originals or traversal references',
    () async {
      final sandbox = await Directory.systemTemp.createTemp('menu-draft-safe');
      addTearDown(() => sandbox.delete(recursive: true));
      final owned = await Directory('${sandbox.path}/menu-scan-drafts')
          .create();
      final currentCopy = await File('${owned.path}/$_filename')
          .writeAsBytes([1]);
      final original = await File('${sandbox.path}/$_filename')
          .writeAsBytes([2]);
      final unexpected = await File('${owned.path}/original.jpg')
          .writeAsBytes([3]);
      final store = MenuScanDraftStore(directory: () async => owned);
      final references = [
        original.path,
        unexpected.path,
        'menu-draft:../original.jpg',
        '${owned.path}/../$_filename',
        'menu-draft:not-generated.image',
      ];
      SharedPreferences.setMockInitialValues({
        store.key('owner', 'cafe'): jsonEncode({'pages': references}),
      });
      expect((await store.load('owner', 'cafe'))!['pages'], references);
      await store.clear('owner', 'cafe');
      expect(await original.exists(), isTrue);
      expect(await unexpected.exists(), isTrue);
      expect(await currentCopy.exists(), isTrue);
    },
  );
}
