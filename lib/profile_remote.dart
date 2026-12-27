import 'package:cloud_firestore/cloud_firestore.dart';

import 'profile_draft.dart';
import 'local_media_client.dart';

/// A profile API failure safe to show in the interface.
class ProfileApiException implements Exception {
  ProfileApiException({
    required this.message,
    required this.method,
    required this.path,
    this.statusCode,
  });

  final String message;
  final String method;
  final String path;
  final int? statusCode;

  @override
  String toString() => message;
}

class ProfileRecord {
  const ProfileRecord({
    required this.draft,
    required this.profileComplete,
    required this.accountKind,
    required this.displayName,
    required this.handle,
  });

  final ProfileDraft draft;
  final bool profileComplete;
  final String accountKind;
  final String displayName;
  final String handle;
}

/// Reads and writes `users/{uid}` for the signed-in account.
abstract class ProfileDirectory {
  Future<ProfileRecord?> load(String userId);
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  });

  Future<bool> isHandleAvailable(String handle) async => !isHandleTaken(handle);
}

class FirestoreProfileDirectory implements ProfileDirectory {
  FirestoreProfileDirectory({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Future<bool> isHandleAvailable(String handle) async => !isHandleTaken(handle);

  DocumentReference<Map<String, dynamic>> _doc(String userId) =>
      _firestore.collection('users').doc(userId);

  @override
  Future<ProfileRecord?> load(String userId) async {
    // Only the server can establish that this is a new account.
    final snapshot = await _doc(userId)
        .get(const GetOptions(source: Source.server));
    return decodeProfile(
      snapshot.data(),
      fromCache: snapshot.metadata.isFromCache,
      pendingWrites: snapshot.metadata.hasPendingWrites,
    );
  }

  static ProfileRecord? decodeProfile(
    Map<String, dynamic>? data, {
    required bool fromCache,
    required bool pendingWrites,
  }) {
    if (fromCache || pendingWrites) {
      throw StateError('Profile read was not confirmed by the server.');
    }
    if (data == null) return null;
    final rawDraft = data['draft'];
    final draft = rawDraft is Map
        ? ProfileDraft.fromJson(Map<String, dynamic>.from(rawDraft))
        : ProfileDraft();
    return ProfileRecord(
      draft: draft,
      profileComplete: data['profileComplete'] == true,
      accountKind: data['accountKind']?.toString() ?? '',
      displayName: data['displayName']?.toString() ?? '',
      handle: data['handle']?.toString() ?? '',
    );
  }

  @override
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  }) async {
    if (accountKind != 'business' && draft.kind != 'business') {
      draft.avatar = await LocalMediaClient.shared.uploadAvatar(draft.avatar);
    }
    await _doc(userId).set({
      'email': draft.email,
      'displayName': displayName,
      'handle': accountKind == 'business' ? '' : handle,
      'provider': draft.provider.isEmpty ? 'email' : draft.provider,
      'profileComplete': profileComplete,
      'accountKind': accountKind,
      'draft': draft.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
