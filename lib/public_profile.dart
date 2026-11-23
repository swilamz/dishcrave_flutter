import 'package:cloud_firestore/cloud_firestore.dart';

import 'social_connections.dart';
import 'business.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'social_store.dart';
import 'profile.dart';
import 'profile_post_grid.dart';
import 'social_models.dart';
import 'post_widgets.dart';
import 'widgets.dart';
import 'local_media_client.dart';

final _openingProfiles = <String>{};
Future<void> openUserProfile(BuildContext context, String uid) async {
  if (!_openingProfiles.add(uid)) return;
  try {
    FocusManager.instance.primaryFocus?.unfocus();
    final store = SocialScope.of(context);
    if (uid == store.profileUserId || uid == 'me') {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (context) {
            if (SocialScope.of(context).isBusinessContext) {
              return const ProfileScreen();
            }
            return Scaffold(
              appBar: AppBar(title: Text(AppLocalizations.of(context).profile)),
              body: const ProfileScreen(),
            );
          },
        ),
      );
      return;
    }
    final demo = creators.where((c) => c.id == uid);
    if (demo.isNotEmpty) {
      await openCreator(context, demo.first);
      return;
    }
    if (uid == criticDemo.author) {
      await openCreator(
        context,
        Creator(
          uid,
          criticDemo.authorName,
          criticDemo.authorHandle,
          'Fictional demonstration food critic',
          'coffee',
        ),
      );
      return;
    }
    if (uid.startsWith('demo-')) {
      await openCreator(
        context,
        Creator(
          uid,
          'Demo food lover',
          uid.replaceFirst('demo-', 'demo.'),
          'Fictional demonstration account',
          'coffee',
        ),
      );
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => PublicUserProfile(uid)),
    );
  } finally {
    _openingProfiles.remove(uid);
  }
}

class PublicUserProfile extends StatefulWidget {
  const PublicUserProfile(this.uid, {super.key});
  final String uid;
  @override
  State<PublicUserProfile> createState() => _PublicUserProfileState();
}

class _PublicUserProfileState extends State<PublicUserProfile> {
  late Future<Map<String, dynamic>> request = LocalMediaClient.shared
      .publicProfile(widget.uid);
  Widget _page(BuildContext context, Widget body) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).profile)),
    body: body,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _page(
          context,
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(AppLocalizations.of(context).profileUnavailable),
                TextButton(
                  onPressed: () => setState(
                    () => request = LocalMediaClient.shared.publicProfile(
                      widget.uid,
                    ),
                  ),
                  child: Text(AppLocalizations.of(context).retry),
                ),
              ],
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return _page(context, const Center(child: CircularProgressIndicator()));
      }
      final p = snapshot.data!;
      if (p['restaurantId'] case final String id) {
        return RestaurantBusinessProfile(id: id);
      }
      final store = SocialScope.of(context);
      final posts = store.posts
          .where((p) => p.author == widget.uid && p.authorRestaurantId == null)
          .toList();
      return _page(
        context,
        ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(child: UserAvatar(widget.uid, p['name'], size: 88)),
            const SizedBox(height: 16),
            Text(
              p['name'],
              style: Theme.of(context).textTheme.headlineMedium!
                  .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
            ),
            Text('@${p['handle']}', textDirection: TextDirection.ltr),
            Text(p['bio']),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('publicProfiles')
                  .doc(widget.uid)
                  .snapshots(),
              builder: (context, snapshot) => Wrap(
                children: [
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ConnectionsScreen(
                          uid: widget.uid,
                          following: false,
                        ),
                      ),
                    ),
                    child: Text(
                      '${snapshot.data?.data()?['followerCount'] ?? 0} ${AppLocalizations.of(context).bizFollowers}',
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ConnectionsScreen(uid: widget.uid, following: true),
                      ),
                    ),
                    child: Text(
                      '${snapshot.data?.data()?['followingCount'] ?? 0} ${AppLocalizations.of(context).following}',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (store.canFollow(widget.uid))
              FilledButton(
                onPressed: () => store.toggle(store.following, widget.uid),
                child: Text(
                  store.following.contains(widget.uid)
                      ? AppLocalizations.of(context).following
                      : AppLocalizations.of(context).follow,
                ),
              ),
            const SizedBox(height: 20),
            if (store.remotePosts case final repository?)
              ProfilePostGrid(repository: repository, uid: widget.uid)
            else if (posts.isEmpty)
              EmptyState(
                AppLocalizations.of(context).noRecent,
                AppLocalizations.of(context).newStories,
              )
            else
              PhotoGrid(posts),
          ],
        ),
      );
    },
  );
}
