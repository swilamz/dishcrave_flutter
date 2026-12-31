import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'dart:typed_data';
import 'dart:async';

import 'package:flutter/material.dart';

import 'local_media_client.dart';

int mediaDecodeSize(double pixels) =>
    ((pixels / 128).ceil() * 128).clamp(128, 1600);

ImageProvider mediaProvider(Uint8List bytes, int? size) {
  final source = MemoryImage(bytes);
  return size == null
      ? source
      : ResizeImage(
          source,
          width: size,
          height: size,
          policy: ResizeImagePolicy.fit,
        );
}

/// A single speculative slot. A mounted card shares the download and decode,
/// so canceling this lease cannot cancel the card's own request.
class FeedPreloader {
  (LocalMediaClient, String, bool, int, int)? _target;
  int _generation = 0;
  Timer? _delay;
  VoidCallback? _release;

  void cancel() {
    _generation++;
    _target = null;
    _delay?.cancel();
    _release?.call();
    _release = null;
  }

  void warm(
    BuildContext context,
    LocalMediaClient client,
    String id, {
    required bool thumbnail,
    required int size,
  }) {
    final target = (client, id, thumbnail, size, client.mediaSessionVersion);
    if (_target == target) return;
    cancel();
    _target = target;
    final generation = _generation;
    _delay = Timer(const Duration(milliseconds: 120), () async {
      if (!context.mounted || client.mediaSessionVersion != target.$5) return;
      try {
        final request = client.requestImage(id, thumbnail: thumbnail);
        final session = client.mediaSessionVersion;
        _release = request.cancel;
        final bytes = await request.bytes;
        if (!context.mounted ||
            generation != _generation ||
            client.mediaSessionVersion != session) {
          return;
        }
        await precacheImage(
          mediaProvider(bytes, size),
          context,
          onError: (_, _) {
            if (client.mediaSessionVersion == session) {
              client.evictImage(id, thumbnail: thumbnail);
            }
          },
        );
      } catch (_) {
        // Foreground requests own retry UI. Never loop on a failed prefetch.
      } finally {
        if (generation == _generation) {
          _release?.call();
          _release = null;
        }
      }
    });
  }
}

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
    _client.imageRevision.addListener(_refresh);
    reload();
  }

  Timer? _expiry;
  void _refresh() {
    if (mounted) setState(() => reload());
  }

  void reload({bool bypassCache = false}) {
    _expiry?.cancel();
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
        final data = await download.bytes;
        if (generation == _generation && _client.diskCache != null) {
          _expiry = Timer(const Duration(minutes: 10), _refresh);
        }
        return data;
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
    // A successful image stays cached. Failed avatars/thumbnails recover when
    // the user returns to Dishcrave after reconnecting.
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
    _expiry?.cancel();
    _client.imageRevision.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(RemoteMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      (oldWidget.client ?? LocalMediaClient.shared).imageRevision
          .removeListener(_refresh);
      _client.imageRevision.addListener(_refresh);
    }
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
        return Image(
          image: mediaProvider(state.data!, widget.decodeWidth),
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
