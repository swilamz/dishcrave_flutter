import 'business.dart';
import 'restaurant_logo.dart';
import 'restaurant_profile_repository.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'local_media_client.dart';
import 'widgets.dart';
import 'public_profile.dart';
import 'social_store.dart';
import 'l10n/app_localizations.dart';

class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({
    super.key,
    required this.uid,
    required this.following,
    this.restaurant = false,
  });
  final String uid;
  final bool following, restaurant;
  @override
  State<ConnectionsScreen> createState() => _ConnectionsState();
}

class _ConnectionsState extends State<ConnectionsScreen> {
  int limit = 30;
  bool restaurants = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        own = widget.uid == SocialScope.of(context).profileUserId;
    final query = FirebaseFirestore.instance
        .collection(widget.restaurant ? 'restaurants' : 'users')
        .doc(widget.uid)
        .collection(
          widget.following
              ? (restaurants ? 'followingRestaurants' : 'following')
              : 'followers',
        )
        .orderBy('createdAt', descending: true)
        .limit(limit);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.following ? l.following : l.bizFollowers),
      ),
      body: Column(
        children: [
          if (widget.following && own)
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l.profile),
                  selected: !restaurants,
                  onSelected: (_) => setState(() {
                    restaurants = false;
                    limit = 30;
                  }),
                ),
                ChoiceChip(
                  label: Text(l.bizDiscover),
                  selected: restaurants,
                  onSelected: (_) => setState(() {
                    restaurants = true;
                    limit = 30;
                  }),
                ),
              ],
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: query.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text(l.bizLoadError));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snapshot.data!.docs;
                if (rows.isEmpty) {
                  return Center(child: Text(l.bizEmptyFollowing));
                }
                return ListView(
                  children: [
                    for (final row in rows)
                      restaurants
                          ? RestaurantConnectionRow(id: row.id)
                          : ConnectionRow(uid: row.id),
                    if (rows.length == limit)
                      TextButton(
                        onPressed: () => setState(() => limit += 30),
                        child: Text(l.bizLoadMore),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class RestaurantConnectionRow extends StatefulWidget {
  const RestaurantConnectionRow({super.key, required this.id});
  final String id;
  @override
  State<RestaurantConnectionRow> createState() =>
      _RestaurantConnectionRowState();
}

class _RestaurantConnectionRowState extends State<RestaurantConnectionRow> {
  late final request = FirebaseFirestore.instance
      .collection('restaurants')
      .doc(widget.id)
      .get();
  @override
  Widget build(BuildContext context) =>
      FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: request,
        builder: (context, snapshot) {
          final data = snapshot.data?.data();
          if (data == null) return const SizedBox.shrink();
          final r = RestaurantProfileData(widget.id, data);
          return ListTile(
            leading: RestaurantLogo(r, size: 44, radius: 12, decodeWidth: 132),
            title: Text(r.name),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RestaurantBusinessProfile(id: widget.id),
              ),
            ),
          );
        },
      );
}

class ConnectionRow extends StatefulWidget {
  const ConnectionRow({super.key, required this.uid});
  final String uid;
  @override
  State<ConnectionRow> createState() => _ConnectionRowState();
}

class _ConnectionRowState extends State<ConnectionRow> {
  late final Future<Map<String, dynamic>> profile = LocalMediaClient.shared
      .publicProfile(widget.uid);
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: profile,
    builder: (context, snapshot) {
      final data = snapshot.data,
          name =
              data?['name'] as String? ?? AppLocalizations.of(context).profile;
      return ListTile(
        leading: UserAvatar(
          widget.uid,
          name,
          onTap: () => openUserProfile(context, widget.uid),
        ),
        title: Text(name),
        subtitle: Text(data?['handle'] ?? ''),
        onTap: () => openUserProfile(context, widget.uid),
      );
    },
  );
}

class NotificationPreferencesScreen extends StatelessWidget {
  const NotificationPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = SocialScope.of(context).profileUserId!,
        l = AppLocalizations.of(context);
    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('notifications');
    final labels = {
      'followers': l.bizFollowers,
      'comments': l.bizComments,
      'likes': l.bizLikes,
      'restaurantFollowers': l.bizRestaurantFollowers,
      'mentions': l.bizMentions,
      'reviews': l.bizFeedback,
      'verification': l.bizVerificationUpdates,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l.bizNotifications)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final values = <String, dynamic>{
            for (final k in labels.keys) k: true,
            'push': false,
            ...?snapshot.data?.data(),
          };
          return ListView(
            children: [
              for (final entry in labels.entries)
                SwitchListTile(
                  title: Text(entry.value),
                  value: values[entry.key] == true,
                  onChanged: (v) async {
                    try {
                      await ref.set({...values, entry.key: v});
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(l.bizSaveError)));
                      }
                    }
                  },
                ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(l.bizPushUnavailable),
              ),
            ],
          );
        },
      ),
    );
  }
}
