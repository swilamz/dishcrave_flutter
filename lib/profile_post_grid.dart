import 'package:flutter/material.dart';
import 'inline_loading.dart';

import 'feed_timeline.dart';
import 'firestore_posts.dart';
import 'l10n/app_localizations.dart';
import 'post_widgets.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';

/// Open an author's posts or an account's bookmarks independently of Home.
class ProfilePostGrid extends StatefulWidget {
  const ProfilePostGrid({
    super.key,
    required this.repository,
    required this.uid,
    this.saved = false,
    this.onPostDeleted,
  });

  final FirestorePosts repository;
  final String uid;
  final bool saved;
  final VoidCallback? onPostDeleted;

  @override
  ProfilePostGridState createState() => ProfilePostGridState();
}

class ProfilePostGridState extends State<ProfilePostGrid> {
  PostGridPage? _page;
  bool _loading = false,
      _failed = false,
      _moreOlder = false,
      _moreNewer = false;
  FeedDirection _direction = FeedDirection.older;
  FeedCursor? _boundary;
  int _generation = 0;

  Future<void> refresh() => _load(direction: _direction, boundary: _boundary);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfilePostGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid ||
        oldWidget.saved != widget.saved ||
        oldWidget.repository != widget.repository) {
      _generation++;
      _loading = false;
      _page = null;
      _load();
    }
  }

  Future<void> _load({
    FeedDirection direction = FeedDirection.older,
    FeedCursor? boundary,
  }) async {
    if (_loading) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
      _direction = direction;
      _boundary = boundary;
    });
    try {
      final result = await widget.repository.profilePage(
        widget.uid,
        saved: widget.saved,
        direction: direction,
        boundary: boundary,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        if (result.first == null && boundary != null) {
          if (direction == FeedDirection.older) {
            _moreOlder = false;
          } else {
            _moreNewer = false;
          }
          return;
        }
        _page = result;
        _moreOlder = direction == FeedDirection.older ? result.hasMore : true;
        _moreNewer = direction == FeedDirection.newer
            ? result.hasMore
            : boundary != null;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final page = _page;
    final store = SocialScope.maybeOf(context);
    final visiblePosts = page?.posts
        .where((post) => store?.showsPost(post) ?? true)
        .toList();
    return Column(
      children: [
        if (visiblePosts != null && visiblePosts.isNotEmpty)
          PhotoGrid(
            visiblePosts,
            onPostChanged: (id, post) {
              _postChanged(id, post);
              if (post == null) widget.onPostDeleted?.call();
            },
            onSavedChanged: widget.saved
                ? (id, saved) {
                    if (!saved) _postChanged(id, null);
                  }
                : null,
          )
        else if (!_loading &&
            !_failed &&
            (widget.saved || page?.hasMore != true))
          EmptyState(l.noRecent, l.newStories),
        if (_loading) const InlineLoading(),
        if (_failed)
          TextButton(
            onPressed: () => _load(direction: _direction, boundary: _boundary),
            child: Text(l.retry),
          )
        else if (page != null)
          Wrap(
            children: [
              if (_moreNewer)
                IconButton(
                  tooltip: MaterialLocalizations.of(context)
                      .previousPageTooltip,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _loading
                      ? null
                      : () => _load(
                          direction: FeedDirection.newer,
                          boundary: page.first,
                        ),
                ),
              if (_moreOlder)
                TextButton(
                  onPressed: _loading ? null : () => _load(boundary: page.last),
                  child: Text(l.bizLoadMore),
                ),
            ],
          ),
      ],
    );
  }

  void _postChanged(String id, FoodPost? updated) {
    final current = _page;
    if (!mounted ||
        current == null ||
        !current.posts.any((post) => post.id == id)) {
      return;
    }
    setState(() {
      _page = (
        posts: [
          for (final post in current.posts)
            if (post.id != id) post else ?updated,
        ],
        first: current.first,
        last: current.last,
        hasMore: current.hasMore,
      );
    });
  }
}
