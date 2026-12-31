import 'dart:async';

import 'package:flutter/material.dart';

import 'community_reads.dart';
import 'firestore_posts.dart';
import 'l10n/app_localizations.dart';
import 'social_models.dart';

typedef SearchPage<T> = ({List<T> items, String? after});

extension CommunitySearch on FirestorePosts {
  Future<SearchPage<T>> searchCommunity<T>({
    required String viewer,
    required String query,
    required String kind,
    required T Function(CommunityRow) decodeRow,
    String? after,
    String? category,
    bool personal = false,
  }) async {
    final result = await media.socialRequest('/v1/community/search', {
      'query': query,
      'kind': kind,
      'after': ?after,
      'category': ?category,
      'personal': personal,
    }, expectedUid: viewer);
    return (
      items: CommunityPage(result).docs.map(decodeRow).toList(),
      after: result['after'] as String?,
    );
  }
}

Creator searchCreator(CommunityRow row) => Creator(
  row.id,
  row.data()['displayName'] as String,
  row.data()['handle'] as String,
  '',
  '',
);

/// The key includes the viewer, query and filters. A late response from a
/// disposed results list cannot populate a different search.
class CommunityResults<T> extends StatefulWidget {
  const CommunityResults({
    required super.key,
    required this.load,
    required this.id,
    required this.builder,
  });
  final Future<SearchPage<T>> Function(String?) load;
  final String Function(T) id;
  final Widget Function(List<T>) builder;
  @override
  State<CommunityResults<T>> createState() => _CommunityResultsState<T>();
}

class _CommunityResultsState<T> extends State<CommunityResults<T>> {
  final _items = <String, T>{};
  String? _after;
  bool _loading = false, _failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.load(_after);
      if (!mounted) return;
      for (final item in page.items) {
        _items[widget.id(item)] = item;
      }
      _after = page.after;
    } catch (_) {
      if (mounted) _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      children: [
        if (_items.isNotEmpty || (!_loading && !_failed && _after == null))
          widget.builder(_items.values.toList()),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          )
        else if (_failed || _after != null) ...[
          if (_failed) Text(l.bizLoadError),
          TextButton(
            onPressed: _load,
            child: Text(_failed ? l.retry : l.bizLoadMore),
          ),
        ],
      ],
    );
  }
}
