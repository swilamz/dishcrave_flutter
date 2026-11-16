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
  bool failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
  }

  void reload() {
    failed = false;
    request = (widget.client ?? LocalMediaClient.shared)
        .image(widget.id, thumbnail: widget.thumbnail)
        .catchError((Object error, StackTrace stack) {
          failed = true;
          Error.throwWithStackTrace(error, stack);
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A successful image stays cached. Failed avatars/thumbnails recover after
    // the user reconnects Tailscale in another app and returns to Dishcrave.
    if (state == AppLifecycleState.resumed && failed && mounted) {
      setState(reload);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(RemoteMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.thumbnail != widget.thumbnail ||
        oldWidget.client != widget.client) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: request,
    builder: (context, state) {
      if (state.hasData) {
        return Image.memory(
          state.data!,
          fit: widget.fit,
          cacheWidth: widget.decodeWidth,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          errorBuilder: widget.errorBuilder == null
              ? null
              : (_, error, stack) =>
                    widget.errorBuilder!(() => setState(reload)),
        );
      }
      if (state.hasError) {
        if (widget.errorBuilder != null) {
          return widget.errorBuilder!(() => setState(reload));
        }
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
                    onPressed: () => setState(reload),
                    child: Text(AppLocalizations.of(context).retry),
                  ),
                ],
              ),
            ),
          ),
        );
      }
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
}
