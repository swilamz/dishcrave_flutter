import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'social_models.dart';
import 'local_media_client.dart';
import 'safety_report.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'media_carousel.dart';

final confirmedPublications = <String, DateTime>{};
final publicationSignals = ValueNotifier<int>(0);

class OwnerPostOptions extends StatefulWidget {
  const OwnerPostOptions(this.post, {super.key});
  final FoodPost post;
  @override
  State<OwnerPostOptions> createState() => _OwnerPostOptionsState();
}

class _OwnerPostOptionsState extends State<OwnerPostOptions> {
  Timer? timer;
  bool get confirming {
    final time = confirmedPublications[widget.post.id];
    return time != null &&
        DateTime.now().difference(time) < const Duration(seconds: 30);
  }

  void armConfirmation() {
    timer?.cancel();
    final time = confirmedPublications[widget.post.id];
    if (time != null) {
      final remaining =
          const Duration(seconds: 30) - DateTime.now().difference(time);
      if (!remaining.isNegative) {
        timer = Timer(remaining, () {
          confirmedPublications.remove(widget.post.id);
          if (mounted) setState(() {});
        });
      }
    }
  }

  void publicationChanged() {
    armConfirmation();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    publicationSignals.addListener(publicationChanged);
    armConfirmation();
  }

  @override
  void dispose() {
    publicationSignals.removeListener(publicationChanged);
    timer?.cancel();
    super.dispose();
  }

  Future<void> options() async {
    final store = SocialScope.maybeOf(context);
    final uid = store?.profileUserId, media = store?.remotePosts?.media;
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (c) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.post.createdAt != null &&
                DateTime.now().difference(widget.post.createdAt!) <
                    const Duration(minutes: 10))
              ListTile(
                leading: const BrandIcon(Icons.edit_outlined),
                title: Text(AppLocalizations.of(context).editPost),
                subtitle: Text(AppLocalizations.of(context).editWindow),
                onTap: () => Navigator.pop(c, 'edit'),
              ),
            ListTile(
              leading: const BrandIcon(Icons.delete_outline, color: Colors.red),
              title: Text(
                AppLocalizations.of(context).deletePost,
                style: TextStyle(color: Colors.red),
              ),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
            if (uid != null && media != null && !widget.post.demo)
              ListTile(
                leading: const BrandIcon(Icons.flag_outlined),
                title: Text(AppLocalizations.of(context).safetyReport),
                onTap: () => Navigator.pop(c, 'report'),
              ),
            ListTile(
              title: Text(AppLocalizations.of(context).cancel),
              onTap: () => Navigator.pop(c),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'report' && uid != null && media != null) {
      await showContentReport(
        context,
        ReportTarget.post(widget.post.id),
        media,
        uid,
      );
      return;
    }
    if (action == 'edit') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => EditPostScreen(widget.post)),
      );
    }
    if (action == 'delete' && mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(AppLocalizations.of(context).deleteTitle),
          content: Text(AppLocalizations.of(context).deleteWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(AppLocalizations.of(context).delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await LocalMediaClient.shared.deletePost(widget.post.id);
        if (mounted) notice(context, AppLocalizations.of(context).deleted);
      } catch (e) {
        if (mounted) {
          notice(context, AppLocalizations.of(context).deleteFailure);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 48,
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: confirming
          ? BrandIcon(
              Icons.check_circle_outline,
              key: ValueKey('confirmed'),
              color: Theme.of(context).colorScheme.primary,
            )
          : IconButton(
              key: const ValueKey('options'),
              tooltip: AppLocalizations.of(context).postOptions,
              onPressed: options,
              icon: const BrandIcon(Icons.more_horiz),
            ),
    ),
  );
}

class EditPostScreen extends StatefulWidget {
  const EditPostScreen(this.post, {super.key});
  final FoodPost post;
  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  late final caption = TextEditingController(text: widget.post.caption),
      location = TextEditingController(text: widget.post.location);
  late String category = widget.post.category;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    caption.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (caption.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await LocalMediaClient.shared.editPost(widget.post.id, {
        'expectedRevision': widget.post.revision,
        'caption': caption.text.trim(),
        'category': category,
        'location': location.text.trim(),
        'restaurantId': widget.post.restaurantId,
        'businessRestaurantId': widget.post.businessRestaurantId,
        'businessMenuItemId': widget.post.businessMenuItemId,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).editPost)),
    body: ListView(
      padding: const EdgeInsets.all(24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SizedBox(
          height: 260,
          child: MediaCarousel(
            items: widget.post.attachments,
            playVideos: false,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: caption,
          maxLength: 2201,
          minLines: 3,
          maxLines: 8,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).caption,
          ),
        ),
        DropdownButtonFormField<String>(
          initialValue: category,
          items:
              {
                    category,
                    'Pasta',
                    'Pizza',
                    'Burgers',
                    'Sushi',
                    'Dessert',
                    'Coffee',
                    'Other',
                  }
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(categoryLabel(context, s)),
                    ),
                  )
                  .toList(),
          onChanged: busy ? null : (v) => setState(() => category = v!),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: location,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).location,
          ),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
          ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(
            busy
                ? AppLocalizations.of(context).saving
                : AppLocalizations.of(context).saveChanges,
          ),
        ),
      ],
    ),
  );
}
