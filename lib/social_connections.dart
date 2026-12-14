import 'restaurant_rating.dart';
import 'social_actor.dart';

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
    final store = SocialScope.of(context);
    final l = AppLocalizations.of(context),
        own = widget.uid == store.profileUserId;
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
                  label: Text(l.connectionPeople),
                  selected: !restaurants,
                  onSelected: (_) => setState(() {
                    restaurants = false;
                    limit = 30;
                  }),
                ),
                ChoiceChip(
                  label: Text(l.connectionRestaurants),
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
                final all = snapshot.data!.docs;
                final rows = all
                    .where(
                      (row) =>
                          restaurants ||
                          store.showsActor(
                            row.id,
                            widget.following
                                ? null
                                : row.data()['actorRestaurantId'] as String?,
                          ),
                    )
                    .toList();
                if (rows.isEmpty && all.length < limit) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        !widget.following
                            ? l.connectionNoFollowers
                            : restaurants
                            ? l.connectionNoRestaurants
                            : l.connectionNoPeople,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView(
                  children: [
                    for (final row in rows)
                      if (restaurants)
                        RestaurantConnectionRow(
                          key: ValueKey(row.id),
                          id: row.id,
                        )
                      else if (!widget.following &&
                          row.data()['actorRestaurantId'] is String)
                        RestaurantConnectionRow(
                          key: ValueKey(row.id),
                          id: row.data()['actorRestaurantId'] as String,
                        )
                      else
                        ConnectionRow(key: ValueKey(row.id), uid: row.id),
                    if (all.length == limit)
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

class RestaurantConnectionRow extends StatelessWidget {
  const RestaurantConnectionRow({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => SocialActor(
    uid: '',
    name: '',
    restaurantId: id,
    builder: (context, actor) => ListTile(
      leading: actor.avatar(context, size: 44),
      title: Text(actor.name),
      subtitle: actor.business?.customerRating == null
          ? null
          : RestaurantRating(actor.business?.customerRating),
      onTap: actor.business == null ? null : () => actor.open(context),
    ),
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
      if (snapshot.data?['restaurantId'] case final String id) {
        return RestaurantConnectionRow(id: id);
      }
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

const notificationPreferenceDefaults = <String, bool>{
  'followers': true,
  'comments': true,
  'likes': true,
  'restaurantFollowers': true,
  'mentions': true,
  'reviews': true,
  'verification': true,
  'push': false,
};

bool notificationPreferencesInitialized(Map<String, dynamic>? values) =>
    values != null &&
    notificationPreferenceDefaults.keys.every((key) => values[key] is bool);

/// Update only the selected preference on an initialized document. Initial
/// creation/legacy repair reads the latest document in a transaction so another
/// device's concurrent selection cannot be overwritten by stale defaults.
Future<void> saveNotificationPreference(
  DocumentReference<Map<String, dynamic>> ref,
  Map<String, dynamic>? current,
  String key,
  bool value,
) async {
  if (!notificationPreferenceDefaults.containsKey(key) || key == 'push') {
    throw ArgumentError.value(key, 'key', 'Unsupported preference');
  }
  if (notificationPreferencesInitialized(current)) {
    await ref.update({key: value});
    return;
  }
  await ref.firestore.runTransaction((transaction) async {
    final latest = await transaction.get(ref);
    transaction.set(ref, {
      ...notificationPreferenceDefaults,
      ...?latest.data(),
      key: value,
    });
  });
}

class NotificationPreferencesScreen extends StatelessWidget {
  const NotificationPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = SocialScope.of(context).profileUserId,
        l = AppLocalizations.of(context);
    if (uid == null) {
      return Scaffold(appBar: AppBar(title: Text(l.bizNotifications)));
    }
    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('notifications');
    return Scaffold(
      appBar: AppBar(title: Text(l.bizNotifications)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        key: ValueKey(uid),
        stream: ref.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final current = snapshot.data?.data();
          return NotificationPreferencesList(
            key: ValueKey(uid),
            values: current,
            onChanged: (key, value) =>
                saveNotificationPreference(ref, current, key, value),
          );
        },
      ),
    );
  }
}

class NotificationPreferencesList extends StatefulWidget {
  const NotificationPreferencesList({
    super.key,
    required this.values,
    required this.onChanged,
  });

  final Map<String, dynamic>? values;
  final Future<void> Function(String key, bool value) onChanged;

  @override
  State<NotificationPreferencesList> createState() =>
      _NotificationPreferencesListState();
}

class _NotificationPreferencesListState
    extends State<NotificationPreferencesList> {
  final _pending = <String>{};

  Future<void> change(String key, bool value) async {
    if (_pending.contains(key)) return;
    // Ordinary field updates are optimistic in Firestore and may queue while
    // offline. Only initial/legacy document transactions need a pending lock.
    final initializing = !notificationPreferencesInitialized(widget.values);
    if (initializing) setState(() => _pending.add(key));
    try {
      await widget.onChanged(key, value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).bizSaveError)),
        );
      }
    } finally {
      if (mounted && initializing) setState(() => _pending.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = {
      'followers': l.bizFollowers,
      'comments': l.bizComments,
      'likes': l.bizLikes,
      'restaurantFollowers': l.bizRestaurantFollowers,
      'mentions': l.bizMentions,
      'reviews': l.bizFeedback,
      'verification': l.bizVerificationUpdates,
    };
    final values = {...notificationPreferenceDefaults, ...?widget.values};
    return ListView(
      children: [
        for (final entry in labels.entries)
          SwitchListTile(
            key: ValueKey('notification-${entry.key}'),
            title: Text(entry.value),
            value: values[entry.key] == true,
            onChanged: _pending.contains(entry.key)
                ? null
                : (value) => change(entry.key, value),
          ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(l.bizPushUnavailable),
        ),
      ],
    );
  }
}
