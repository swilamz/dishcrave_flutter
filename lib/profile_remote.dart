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
  String? _loadedUid;
  String _previousHandle = '';
  int _generation = 0;

  @override
  Future<bool> isHandleAvailable(String handle) async {
    final uid = _loadedUid;
    if (uid == null ||
        !handlePattern.hasMatch(handle) ||
        isHandleTaken(handle)) {
      return false;
    }
    final result = await LocalMediaClient.shared.socialRequest(
      '/v1/profile/availability',
      {'handle': handle},
      expectedUid: uid,
    );
    return result['available'] == true;
  }

  DocumentReference<Map<String, dynamic>> _doc(String userId) =>
      _firestore.collection('users').doc(userId);

  @override
  Future<ProfileRecord?> load(String userId) async {
    final generation = ++_generation;
    _loadedUid = null;
    // Only the server can establish that this is a new account.
    final snapshot = await _doc(userId)
        .get(const GetOptions(source: Source.server));
    final profile = decodeProfile(
      snapshot.data(),
      fromCache: snapshot.metadata.isFromCache,
      pendingWrites: snapshot.metadata.hasPendingWrites,
    );
    if (generation == _generation) {
      _loadedUid = userId;
      _previousHandle = profile?.handle ?? '';
    }
    return profile;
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
    if (data['accountKind'] == 'business') {
      draft.handle = '';
    } else if (data['profileComplete'] == true) {
      draft.handle = data['handle']?.toString() ?? '';
    } else if (rawDraft is Map && rawDraft['proposedHandle'] is String) {
      draft.handle = rawDraft['proposedHandle'] as String;
    }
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
    final generation = _generation;
    final previous = _previousHandle;
    void checkRead() {
      if (_loadedUid != userId || generation != _generation) {
        throw StateError('Reload your profile before saving.');
      }
    }

    checkRead();
    final business =
        accountKind == 'business' ||
        (!profileComplete && draft.kind == 'business');
    if (!business) {
      draft.avatar = await LocalMediaClient.shared.uploadAvatar(draft.avatar);
    }
    checkRead();
    // Suggestions remain private until the user actually finishes onboarding.
    final published = business || !profileComplete ? '' : handle;
    final payload = <String, dynamic>{
      'email': draft.email,
      'displayName': displayName,
      'handle': published,
      'provider': draft.provider.isEmpty ? 'email' : draft.provider,
      'profileComplete': profileComplete,
      'accountKind': accountKind,
      'draft': {
        ...draft.toJson(),
        'handle': published,
        if (!business && !profileComplete) 'proposedHandle': draft.handle,
      },
    };
    if (profileComplete && published != previous) {
      try {
        final response = await LocalMediaClient.shared.socialRequest(
          '/v1/profile',
          {...payload, 'previous': previous},
          method: 'PUT',
          expectedUid: userId,
          checkSession: checkRead,
        );
        checkRead();
        if (response['handle'] != published) {
          throw StateError('Username was not confirmed.');
        }
      } on MediaFailure catch (e) {
        throw ProfileApiException(
          message: e.message,
          method: 'PUT',
          path: '/v1/profile',
          statusCode: e.code == 'handle_taken' ? 409 : null,
        );
      }
    } else {
      await _doc(userId)
          .set({...payload, 'updatedAt': FieldValue.serverTimestamp()});
    }
    checkRead();
    _previousHandle = published;
  }
}
