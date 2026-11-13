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
  });
  final Widget? fallback;
  final String id;
  final BoxFit fit;
  final bool thumbnail;
  @override
  State<RemoteMediaImage> createState() => _RemoteMediaImageState();
}

class _RemoteMediaImageState extends State<RemoteMediaImage> {
  late Future<Uint8List> request;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    request = LocalMediaClient.shared.image(
      widget.id,
      thumbnail: widget.thumbnail,
    );
  }

  @override
  void didUpdateWidget(RemoteMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.thumbnail != widget.thumbnail) {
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
          cacheWidth: 1000,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
        );
      }
      if (state.hasError) {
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
