import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'local_media_client.dart';

enum ClosureSignInMethod { apple, google, password, phone }

/// Identity operations apply to the current account and never sign in a
/// different person. The server checks the resulting token's auth_time.
abstract interface class AccountClosureAuthentication {
  String? get authenticatedClosureUid;

  Set<ClosureSignInMethod> closureSignInMethods(String uid);

  Future<void> reauthenticateForClosure(
    String uid,
    ClosureSignInMethod method, {
    String? password,
    String? phoneChallenge,
    String? smsCode,
  });

  /// A null result means the registered phone was verified automatically.
  Future<String?> sendClosurePhoneCode(String uid);
}

enum ClosureStatus { requested, processing, retrying, completed, failed }

class ClosurePreview {
  const ClosurePreview(this.business, this.restaurants);

  final bool business;
  final List<({String name, bool needsManagementReview})> restaurants;
}

class ClosureReceipt {
  const ClosureReceipt(this.secret, this.created, this.pendingUid);

  final String secret;
  final DateTime created;
  final String? pendingUid;

  static final pattern = RegExp(r'^[0-9a-f]{64}$');

  static ClosureReceipt? read(String stored) {
    try {
      final value = jsonDecode(stored);
      if (value is! Map<String, dynamic> ||
          value['secret'] is! String ||
          !pattern.hasMatch(value['secret'] as String) ||
          value['created'] is! int ||
          (value['uid'] != null && value['uid'] is! String)) {
        return null;
      }
      return ClosureReceipt(
        value['secret'] as String,
        DateTime.fromMillisecondsSinceEpoch(value['created'] as int),
        value['uid'] as String?,
      );
    } on FormatException {
      return null;
    }
  }

  String encode() => jsonEncode({
    'secret': secret,
    'created': created.millisecondsSinceEpoch,
    'uid': ?pendingUid,
  });
}

class AccountClosureService {
  const AccountClosureService(this.media);

  static const endpoint = '/v1/safety/account-closure';
  static const _receiptKey = 'account.closure.receipts.v1';
  final LocalMediaClient media;

  Future<ClosurePreview> preview(String uid) async {
    final data = await media.socialRequest(
      endpoint,
      const {},
      method: 'GET',
      expectedUid: uid,
    );
    final kind = data['accountKind'];
    final restaurants = data['managedRestaurants'];
    if ((kind != 'business' && kind != 'personal') || restaurants is! List) {
      throw const FormatException('Invalid account deletion preview');
    }
    return ClosurePreview(kind == 'business', [
      for (final restaurant in restaurants)
        (
          name: restaurant['name'] as String,
          needsManagementReview: restaurant['needsManagementReview'] as bool,
        ),
    ]);
  }

  Future<ClosureStatus> submit(String uid, ClosureReceipt receipt) async {
    final data = await media.socialRequest(
      endpoint,
      {'confirm': true, 'receipt': receipt.secret},
      expectedUid: uid,
      refreshToken: true,
    );
    if (data['receipt'] != receipt.secret) {
      throw const FormatException('Invalid account deletion acknowledgment');
    }
    return _status(data);
  }

  Future<ClosureStatus?> status(ClosureReceipt receipt) async {
    try {
      return _status(await media.accountClosureStatus(receipt.secret));
    } on MediaFailure catch (error) {
      if (error.code == 'closure_receipt_missing') return null;
      rethrow;
    }
  }

  ClosureStatus _status(Map<String, dynamic> data) =>
      ClosureStatus.values.byName(data['status'] as String);

  List<ClosureReceipt> _read(SharedPreferences preferences) => [
    for (final entry in preferences.getStringList(_receiptKey) ?? <String>[])
      ?ClosureReceipt.read(entry),
  ];

  Future<List<ClosureReceipt>> receipts() async =>
      _read(await SharedPreferences.getInstance());

  Future<void> _save(
    SharedPreferences preferences,
    List<ClosureReceipt> receipts,
  ) async {
    final saved = await preferences.setStringList(
      _receiptKey,
      receipts.map((receipt) => receipt.encode()).toList(),
    );
    if (!saved) throw StateError('Account deletion receipt was not saved');
  }

  Future<ClosureReceipt> prepareReceipt(String uid) async {
    final preferences = await SharedPreferences.getInstance();
    final entries = _read(preferences);
    for (final receipt in entries) {
      if (receipt.pendingUid == uid) return receipt;
    }
    final random = Random.secure();
    final secret = List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final receipt = ClosureReceipt(secret, DateTime.now(), uid);
    // Keep the original receipt even if the network drops after acceptance.
    await _save(preferences, [receipt, ...entries]);
    return receipt;
  }

  Future<void> clearReceiptOwner(ClosureReceipt accepted) async {
    final preferences = await SharedPreferences.getInstance();
    final entries = _read(preferences);
    await _save(preferences, [
      for (final receipt in entries)
        receipt.secret == accepted.secret
            ? ClosureReceipt(receipt.secret, receipt.created, null)
            : receipt,
    ]);
  }
}
