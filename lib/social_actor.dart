import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'business.dart';
import 'clickable_avatar.dart';
import 'l10n/app_localizations.dart';
import 'public_profile.dart';
import 'restaurant_logo.dart';
import 'restaurant_profile_repository.dart';
import 'social_store.dart';
import 'widgets.dart';

/// Resolves a public business principal by its stable restaurant ID. A missing
/// or restricted business renders a business placeholder, never the login.
class SocialActor extends StatefulWidget {
  const SocialActor({
    super.key,
    required this.uid,
    required this.name,
    required this.builder,
    this.restaurantId,
    this.handle = '',
    this.repository,
  });

  final String uid, name, handle;
  final String? restaurantId;
  final RestaurantProfileRepository? repository;
  final Widget Function(BuildContext, SocialActorIdentity) builder;

  @override
  State<SocialActor> createState() => _SocialActorState();
}

class _SocialActorState extends State<SocialActor> {
  FirebaseFirestore? _db;
  Stream<RestaurantProfileData?>? _restaurant;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _publicProfile;

  void _connect() {
    final id = widget.restaurantId;
    final repository =
        widget.repository ??
        (_db == null ? null : FirestoreRestaurantProfileRepository(db: _db));
    _restaurant = id == null ? null : repository?.restaurant(id);
    _publicProfile =
        id == null && widget.uid.isNotEmpty && !widget.uid.startsWith('demo-')
        ? _db
              ?.doc('publicProfiles/${widget.uid}')
              .snapshots(includeMetadataChanges: true)
        : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = SocialScope.maybeOf(context)?.remotePosts?.db;
    if (db != _db || (_restaurant == null && widget.repository != null)) {
      _db = db;
      _connect();
    }
  }

  @override
  void didUpdateWidget(SocialActor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.restaurantId != oldWidget.restaurantId ||
        widget.uid != oldWidget.uid ||
        widget.repository != oldWidget.repository) {
      _connect();
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.restaurantId;
    if (id == null) {
      final store = SocialScope.maybeOf(context);
      final ownBusinessLogin =
          store?.accountKind == 'business' &&
          store?.profileUserId == widget.uid;
      if (_publicProfile != null || ownBusinessLogin) {
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          key: ValueKey(widget.uid),
          stream: ownBusinessLogin ? null : _publicProfile,
          builder: (context, snapshot) {
            // Older records may carry a personal label for a login now
            // protected by rules. Don't infer historical authorship from a
            // company the login represents today.
            final hidden =
                ownBusinessLogin ||
                snapshot.hasError ||
                snapshot.data?.metadata.isFromCache != false;
            final avatarId = snapshot.data?.data()?['avatarId'] as String?;
            return widget.builder(
              context,
              SocialActorIdentity(
                uid: widget.uid,
                name: hidden
                    ? AppLocalizations.of(context).profileUnavailable
                    : widget.name,
                handle: hidden ? '' : widget.handle,
                profileObscured: hidden,
                profilePhoto: hidden || avatarId == null
                    ? ''
                    : 'local-media:$avatarId',
              ),
            );
          },
        );
      }
      return widget.builder(
        context,
        SocialActorIdentity(
          uid: widget.uid,
          name: widget.name,
          handle: widget.handle,
        ),
      );
    }
    return StreamBuilder<RestaurantProfileData?>(
      key: ValueKey(id),
      stream: _restaurant,
      builder: (context, snapshot) {
        final row = snapshot.data;
        final business = row?.active == true ? row : null;
        return widget.builder(
          context,
          SocialActorIdentity(
            uid: widget.uid,
            restaurantId: id,
            business: business,
            name: business?.name ?? AppLocalizations.of(context).bizProfile,
          ),
        );
      },
    );
  }
}

class SocialActorIdentity {
  const SocialActorIdentity({
    required this.uid,
    required this.name,
    this.handle = '',
    this.restaurantId,
    this.business,
    this.profilePhoto,
    this.profileObscured = false,
  });

  final String uid, name, handle;
  final String? restaurantId;
  final String? profilePhoto;
  final bool profileObscured;
  final RestaurantProfileData? business;
  bool get isBusiness => restaurantId != null;

  Future<void> open(BuildContext context) async {
    final id = restaurantId;
    if (id == null) {
      if (uid.isNotEmpty) await openUserProfile(context, uid);
    } else if (business != null) {
      final remote = SocialScope.maybeOf(context)?.remotePosts;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => RestaurantBusinessProfile(
            id: id,
            repository: remote == null
                ? null
                : FirestoreRestaurantProfileRepository(
                    db: remote.db,
                    media: remote.media,
                  ),
          ),
        ),
      );
    }
  }

  Widget avatar(
    BuildContext context, {
    double size = 42,
    bool local = false,
    String photo = '',
    Future<void> Function()? onTap,
  }) {
    final openActor = onTap ?? () => open(context);
    if (!isBusiness) {
      return local || profilePhoto != null
          ? Avatar(
              name,
              size: size,
              photo: local ? photo : (profilePhoto ?? ''),
              onTap: openActor,
            )
          : UserAvatar(uid, name, size: size, onTap: openActor);
    }
    final logo = RestaurantLogo(
      business ?? RestaurantProfileData(restaurantId!, {'name': name}),
      size: size,
      radius: size / 2,
      decodeWidth: (size * 3).round(),
    );
    if (business == null) return logo;
    return ClickableAvatar(label: name, onTap: openActor, child: logo);
  }
}
