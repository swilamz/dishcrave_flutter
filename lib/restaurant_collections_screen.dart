import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'inline_loading.dart';

import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'product_telemetry.dart';
import 'restaurant_collections_repository.dart';
import 'restaurant_picker.dart';
import 'social_connections.dart';
import 'social_store.dart';
import 'widgets.dart';

Future<void> openRestaurantCollections(BuildContext context) async {
  final store = SocialScope.read(context);
  final uid = store.profileUserId;
  if (uid == null) return;
  final session = store.accountSessionVersion;
  final db = store.remotePosts?.db ?? FirebaseFirestore.instance;
  final repository = RestaurantCollectionsRepository(
    uid: uid,
    media: store.remotePosts?.media ?? LocalMediaClient.shared,
    isCurrent: () =>
        store.profileUserId == uid && store.accountSessionVersion == session,
    revisionChanges: db
        .doc('users/$uid/socialCounters/restaurantCollections')
        .snapshots()
        .map((snapshot) => snapshot.data()?['revision'] as int? ?? 0)
        .distinct(),
    newId: () => db.collection('users/$uid/restaurantCollections').doc().id,
  );
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RestaurantCollectionsScreen(repository: repository),
    ),
  );
}

class RestaurantCollectionsScreen extends StatefulWidget {
  const RestaurantCollectionsScreen({super.key, required this.repository});
  final RestaurantCollectionsRepository repository;

  @override
  State<RestaurantCollectionsScreen> createState() => _CollectionsState();
}

class _CollectionsState extends State<RestaurantCollectionsScreen> {
  final collections = <RestaurantCollection>[];
  late final repository = widget.repository;
  StreamSubscription<int>? revision;
  String? next;
  bool loading = false, loaded = false, failed = false, refreshPending = false;

  @override
  void initState() {
    super.initState();
    unawaited(load());
    revision = repository.revisionChanges.listen((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        unawaited(load());
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    unawaited(revision?.cancel());
    super.dispose();
  }

  Future<void> load({bool append = false}) async {
    if (!repository.active) return;
    if (loading) {
      if (!append) refreshPending = true;
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final page = await repository.page(append ? next : null);
      if (!mounted || !repository.active) return;
      setState(() {
        if (!append) collections.clear();
        final known = collections.map((collection) => collection.id).toSet();
        collections.addAll(
          page.collections.where((collection) => known.add(collection.id)),
        );
        next = page.next;
        loaded = true;
      });
    } catch (_) {
      if (mounted && repository.active) setState(() => failed = true);
    } finally {
      if (mounted) {
        setState(() => loading = false);
        if (refreshPending) {
          refreshPending = false;
          unawaited(load());
        }
      }
    }
  }

  Future<void> create() async {
    final l = AppLocalizations.of(context), id = repository.newId();
    final changed = await _nameDialog(
      context,
      title: l.collectionsCreate,
      isCurrent: () => repository.active,
      submit: (name) async {
        await repository.create(id, name);
      },
    );
    if (changed && mounted) await load();
  }

  Future<void> open(RestaurantCollection collection) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _RestaurantCollectionScreen(
          repository: repository,
          initial: collection,
        ),
      ),
    );
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    SocialScope.of(context);
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.collectionsTitle)),
      body: !repository.active
          ? Center(child: Text(l.collectionsAccountChanged))
          : SafeArea(
              child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        onPressed: create,
                        icon: const Icon(Icons.add),
                        label: Text(l.collectionsCreate),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final collection in collections)
                      ListTile(
                        key: ValueKey(collection.id),
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(collection.name),
                        subtitle: Text(
                          l.collectionsPlaceCount(collection.count),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => open(collection),
                      ),
                    if (loading) const InlineLoading(),
                    if (failed) _collectionRetry(context, load),
                    if (loaded && collections.isEmpty && !loading && !failed)
                      EmptyState(
                        l.collectionsEmpty,
                        l.collectionsEmptyBody,
                        icon: Icons.folder_open,
                      ),
                    if (next != null && !loading && !failed)
                      TextButton(
                        onPressed: () => load(append: true),
                        child: Text(l.placesMore),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _RestaurantCollectionScreen extends StatefulWidget {
  const _RestaurantCollectionScreen({
    required this.repository,
    required this.initial,
  });
  final RestaurantCollectionsRepository repository;
  final RestaurantCollection initial;

  @override
  State<_RestaurantCollectionScreen> createState() => _CollectionState();
}

class _CollectionState extends State<_RestaurantCollectionScreen> {
  late final repository = widget.repository;
  late RestaurantCollection collection = widget.initial;
  StreamSubscription<int>? revision;
  bool ready = false,
      loading = false,
      busy = false,
      failed = false,
      refreshPending = false;

  @override
  void initState() {
    super.initState();
    ProductTelemetry.instance.log(ProductEvent.collectionOpened);
    unawaited(load());
    revision = repository.revisionChanges.listen(
      (_) => unawaited(load()),
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    unawaited(revision?.cancel());
    super.dispose();
  }

  Future<void> load() async {
    if (!repository.active) return;
    if (loading || busy) {
      refreshPending = true;
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final current = await repository.read(collection.id);
      if (mounted && repository.active) {
        setState(() {
          collection = current;
          ready = true;
        });
      }
    } catch (_) {
      if (mounted && repository.active) {
        setState(() {
          failed = true;
          ready = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
        refreshIfChanged();
      }
    }
  }

  void refreshIfChanged() {
    if (!refreshPending) return;
    refreshPending = false;
    unawaited(load());
  }

  Future<void> rename() async {
    final l = AppLocalizations.of(context);
    var original = collection;
    await _nameDialog(
      context,
      title: l.collectionsRename,
      initial: original.name,
      isCurrent: () => repository.active,
      submit: (name) async {
        try {
          final next = await repository.rename(original, name);
          if (mounted && repository.active) setState(() => collection = next);
        } on MediaFailure catch (error) {
          if (error.code == 'collection_changed') {
            await load();
            original = collection;
          }
          rethrow;
        }
      },
    );
    if (mounted) await load();
  }

  Future<void> removeCollection() async {
    final l = AppLocalizations.of(context), original = collection;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.collectionsDelete),
        content: Text(l.collectionsDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !repository.active || busy) return;
    setState(() => busy = true);
    try {
      await repository.delete(original);
      if (mounted && repository.active) Navigator.pop(context);
    } catch (error) {
      if (mounted && repository.active) {
        notice(context, _collectionError(l, error));
        refreshPending = true;
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        refreshIfChanged();
      }
    }
  }

  Future<void> add() async {
    final restaurant = await pickRestaurant(context);
    if (restaurant != null && mounted) await setMembership(restaurant.id, true);
  }

  Future<void> setMembership(String restaurantId, bool selected) async {
    if (!repository.active || busy || !ready) return;
    final l = AppLocalizations.of(context);
    setState(() => busy = true);
    try {
      final result = await repository.setMembership(
        collection,
        restaurantId,
        selected,
      );
      if (mounted && repository.active) setState(() => collection = result);
    } catch (error) {
      if (mounted && repository.active) {
        notice(context, _collectionError(l, error));
        if (error is MediaFailure && error.code == 'collection_changed') {
          refreshPending = true;
        }
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        refreshIfChanged();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    SocialScope.of(context);
    final l = AppLocalizations.of(context);
    final active = repository.active;
    return Scaffold(
      appBar: AppBar(
        title: Text(active ? collection.name : l.collectionsTitle),
        actions: [
          if (active && ready && !failed)
            PopupMenuButton<String>(
              enabled: !busy,
              onSelected: (action) =>
                  action == 'rename' ? rename() : removeCollection(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'rename',
                  child: Text(l.collectionsRename),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(l.collectionsDelete),
                ),
              ],
            ),
        ],
      ),
      body: !active
          ? Center(child: Text(l.collectionsAccountChanged))
          : SafeArea(
              child: RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (loading || busy) const InlineLoading(),
                    if (failed) _collectionRetry(context, load),
                    if (ready && !failed) ...[
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : add,
                          icon: const Icon(Icons.add),
                          label: Text(l.collectionsAddPlace),
                        ),
                      ),
                      if (collection.restaurantIds.isEmpty)
                        EmptyState(
                          l.collectionsNoPlaces,
                          l.collectionsNoPlacesBody,
                          icon: Icons.bookmark_outline,
                        ),
                      for (final id in collection.restaurantIds)
                        Row(
                          key: ValueKey(id),
                          children: [
                            Expanded(child: RestaurantConnectionRow(id: id)),
                            IconButton(
                              tooltip: l.collectionsRemovePlace,
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: busy
                                  ? null
                                  : () => setMembership(id, false),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

Widget _collectionRetry(BuildContext context, VoidCallback retry) {
  final l = AppLocalizations.of(context);
  return Column(
    children: [
      EmptyState(l.collectionsError, l.collectionsRetryBody),
      TextButton(onPressed: retry, child: Text(l.retry)),
    ],
  );
}

String _collectionError(AppLocalizations l, Object error) => switch (error) {
  MediaFailure(code: 'collection_account_changed') =>
    l.collectionsAccountChanged,
  MediaFailure(code: 'collection_changed') => l.collectionsChanged,
  MediaFailure(code: 'collection_full') => l.collectionsFull,
  MediaFailure(code: 'restaurant_unavailable') => l.rpUnavailable,
  _ => l.collectionsError,
};

Future<bool> _nameDialog(
  BuildContext context, {
  required String title,
  String? initial,
  required bool Function() isCurrent,
  required Future<void> Function(String name) submit,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NameDialog(
        title: title,
        initial: initial,
        isCurrent: isCurrent,
        submit: submit,
      ),
    ) ==
    true;

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.isCurrent,
    required this.submit,
  });
  final String title;
  final String? initial;
  final bool Function() isCurrent;
  final Future<void> Function(String) submit;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final name = TextEditingController(text: widget.initial);
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || name.text.trim().isEmpty) return;
    final l = AppLocalizations.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.submit(name.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = _collectionError(l, failure);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    SocialScope.maybeOf(context);
    final l = AppLocalizations.of(context);
    if (!widget.isCurrent()) {
      return AlertDialog(
        content: Text(l.collectionsAccountChanged),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
        ],
      );
    }
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(widget.title),
        scrollable: true,
        content: TextField(
          controller: name,
          enabled: !busy,
          maxLength: 70,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => save(),
          decoration: InputDecoration(
            labelText: l.collectionsName,
            errorText: error,
          ),
          onChanged: (_) => setState(() => error = null),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: (busy || name.text.trim().isEmpty) ? null : save,
            child: Text(l.bizSave),
          ),
        ],
      ),
    );
  }
}
