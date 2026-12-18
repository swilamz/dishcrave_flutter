import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'local_media_client.dart';

/// Requests begin only when a lazily built feed/grid item mounts. Flutter's
/// image cache retains decoded images; no credentials are stored in URLs.
class RemoteMediaImage extends StatefulWidget {
  const RemoteMediaImage(
    this.id, {
    super.key,
    this.fit = BoxFit.cover,
    this.thumbnail = false,
    this.fallback,
    this.client,
    this.decodeWidth = 1000,
    this.errorBuilder,
  });
  final int? decodeWidth;
  final Widget Function(VoidCallback retry)? errorBuilder;
  final LocalMediaClient? client;
  final Widget? fallback;
  final String id;
  final BoxFit fit;
  final bool thumbnail;
  @override
  State<RemoteMediaImage> createState() => _RemoteMediaImageState();
}

class _RemoteMediaImageState extends State<RemoteMediaImage>
    with WidgetsBindingObserver {
  late Future<Uint8List> request;
  FeedImageRequest? _download;
  int? _requestSession;
  int _generation = 0;
  bool failed = false;
  LocalMediaClient get _client => widget.client ?? LocalMediaClient.shared;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
  }

  void reload({bool bypassCache = false}) {
    final generation = ++_generation;
    _download?.cancel();
    _download = null;
    failed = false;
    if (bypassCache) _client.evictImage(widget.id, thumbnail: widget.thumbnail);
    Future<Uint8List> load() async {
      try {
        final download = _client.requestImage(
          widget.id,
          thumbnail: widget.thumbnail,
        );
        _requestSession = _client.mediaSessionVersion;
        _download = download;
        return await download.bytes;
      } catch (_) {
        if (generation == _generation) failed = true;
        rethrow;
      }
    }

    request = load();
  }

  void retry() => setState(() => reload(bypassCache: true));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A successful image stays cached. Failed avatars/thumbnails recover after
    // the user reconnects Tailscale in another app and returns to Dishcrave.
    if (state == AppLifecycleState.resumed && failed && mounted) {
      retry();
    }
  }

  @override
  void didHaveMemoryPressure() => _client.clearCache();

  @override
  void dispose() {
    _generation++;
    _download?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(RemoteMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.thumbnail != widget.thumbnail ||
        oldWidget.client != widget.client ||
        _requestSession != _client.mediaSessionVersion) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    key: ObjectKey(request),
    future: request,
    initialData: _download?.initialBytes,
    builder: (context, state) {
      if (state.hasData && _requestSession == _client.mediaSessionVersion) {
        final decodeSize = widget.decodeWidth;
        final source = MemoryImage(state.data!);
        return Image(
          image: decodeSize == null
              ? source
              : ResizeImage(
                  source,
                  width: decodeSize,
                  height: decodeSize,
                  policy: ResizeImagePolicy.fit,
                ),
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) {
            failed = true;
            return _unavailable();
          },
        );
      }
      if (state.hasError) return _unavailable();
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    },
  );

  Widget _unavailable() {
    if (widget.errorBuilder != null) return widget.errorBuilder!(retry);
    if (widget.fallback != null) return widget.fallback!;
    return ColoredBox(
      color: Theme.of(context).colorScheme.onPrimary,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandIcon(
                Icons.wifi_off,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context).ui43,
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: retry,
                child: Text(AppLocalizations.of(context).retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
