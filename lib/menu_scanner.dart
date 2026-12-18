import 'form_layout.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'inline_loading.dart';
import 'package:image_picker/image_picker.dart';

import 'brand_icons.dart';
import 'business_menu.dart';
import 'business_menu_widgets.dart';
import 'dish_plate_icon.dart';
import 'l10n/app_localizations.dart';
import 'menu_recognition.dart';
import 'local_media_client.dart';
import 'menu_scan_draft.dart';
import 'menu_scan_service.dart';
import 'permissions.dart';
import 'social_store.dart';
import 'widgets.dart';

class MenuScannerScreen extends StatefulWidget {
  const MenuScannerScreen({
    super.key,
    this.restaurantId,
    this.manage = false,
    this.repository,
    this.recognizer,
    this.scanner,
    this.drafts,
    this.pickImage,
  });
  final String? restaurantId;
  final bool manage;
  final BusinessMenuRepository? repository;
  // Explicit test/legacy injection only; production uses the authenticated backend.
  final MenuRecognizer? recognizer;
  final MenuScanService? scanner;
  final MenuScanDraftStore? drafts;
  final Future<String?> Function(ImageSource)? pickImage;
  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen> {
  BusinessMenuRepository? repo;
  Stream<BusinessMenuData?>? stream;
  BusinessMenuData? base;
  late final scanner = widget.scanner ?? CloudMenuScanService();
  late final drafts = widget.drafts ?? MenuScanDraftStore();
  final pages = <String>[];
  final sources = <String, String>{};
  final items = <BusinessMenuItem>[];
  final selected = <String>{};
  String? uid, id, error, requestId, scanRequestId;
  late String phase = widget.manage ? 'results' : 'capture';
  bool saving = false,
      picking = false,
      restoring = true,
      stale = false,
      uncertainScan = false;
  int generation = 0;
  double? uploading;
  Future<void> writes = Future.value();
  bool get busy => saving || picking || restoring || phase == 'processing';
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    final nextUid = store.profileUserId;
    final nextId = widget.restaurantId ?? store.activeBusiness?.id;
    if (uid != nextUid || id != nextId) {
      if (uid != null && uid != nextUid) {
        final ownRoute = ModalRoute.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ownRoute != null) {
            Navigator.of(context).popUntil((route) => route == ownRoute);
          }
        });
      }
      uid = nextUid;
      id = nextId;
      generation++;
      base = null;
      items.clear();
      pages.clear();
      sources.clear();
      selected.clear();
      error = requestId = scanRequestId = null;
      phase = widget.manage ? 'results' : 'capture';
      saving = picking = stale = false;
      restoring = true;
      stream = uid == null || id == null
          ? null
          : (repo ??= widget.repository ?? CloudBusinessMenuRepository()).watch(
              id!,
            );
    }
  }

  Future<void> restore(BusinessMenuData data) async {
    final token = generation;
    Map<String, dynamic>? draft;
    try {
      draft = await drafts.load(uid!, id!);
    } catch (_) {
      /* Recovery must not block manual entry. */
    }
    if (!mounted || token != generation) return;
    setState(() {
      if (draft != null) {
        final raw = draft['items'] as List? ?? [];
        final restored = raw
            .map(BusinessMenuItem.parse)
            .whereType<BusinessMenuItem>()
            .toList();
        if (restored.length == raw.length && raw.length <= 100) {
          items
            ..clear()
            ..addAll(restored);
          pages.addAll(
            (draft['pages'] as List? ?? []).whereType<String>().take(6),
          );
          selected
            ..clear()
            ..addAll(
              (draft['selected'] as List? ?? []).whereType<String>().where(
                (v) => restored.any((i) => i.id == v),
              ),
            );
          sources.addAll(
            (draft['sources'] as Map? ?? {}).map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            ),
          );
          requestId = draft['requestId'] as String?;
          scanRequestId = draft['scanRequestId'] as String?;
          uncertainScan = draft['uncertainScan'] == true;
          stale = draft['revision'] != data.revision;
          error = stale
              ? AppLocalizations.of(context).scanDraftChanged
              : AppLocalizations.of(context).scanRestoreDraft;
          phase = items.isNotEmpty ? 'results' : 'capture';
        }
      }
      restoring = false;
    });
  }

  void persist() {
    if (uid == null || id == null || base == null || restoring) return;
    final owner = uid!, target = id!;
    final data = <String, dynamic>{
      'revision': base!.revision,
      'pages': List<String>.of(pages),
      'sources': Map<String, String>.of(sources),
      'items': items.map((v) => v.toJson()).toList(),
      'selected': selected.toList(),
      'requestId': requestId,
      'scanRequestId': scanRequestId,
      'uncertainScan': uncertainScan,
    };
    // Serial writes prevent a slower earlier edit from overwriting a newer one.
    writes = writes.then((_) => drafts.save(owner, target, data)).catchError((
      Object _,
    ) {
      if (mounted && uid == owner && id == target) {
        setState(() => error = AppLocalizations.of(context).scanDraftFailed);
      }
    });
  }

  Future<void> pick(ImageSource source) async {
    if (busy) return;
    final l = AppLocalizations.of(context), token = generation;
    if (pages.length == 6) {
      setState(() => error = l.scanPageLimit);
      return;
    }
    setState(() => picking = true);
    try {
      if (source == ImageSource.camera && widget.pickImage == null) {
        final status = await DishcravePermissions.instance.request(
          AppPermission.camera,
        );
        if (!mounted || generation != token) return;
        if (status != PermissionAccess.granted) {
          setState(() => error = l.msCamera);
          return;
        }
      }
      final paths = widget.pickImage != null
          ? [await widget.pickImage!(source)].whereType<String>().toList()
          : source == ImageSource.gallery
          ? (await ImagePicker().pickMultiImage(
              maxWidth: 3600,
              imageQuality: 95,
              limit: 6 - pages.length,
              requestFullMetadata: false,
            )).map((v) => v.path).toList()
          : [
              await ImagePicker().pickImage(
                source: source,
                maxWidth: 3600,
                imageQuality: 95,
                requestFullMetadata: false,
              ),
            ].whereType<XFile>().map((v) => v.path).toList();
      for (final path in paths.take(6 - pages.length)) {
        // ImagePicker cache paths may disappear after restart. Keep a private copy.
        final kept = widget.pickImage != null
            ? path
            : await drafts.keepPage(path);
        if (!mounted || token != generation) return;
        setState(() {
          pages.add(kept);
          error = null;
          scanRequestId = null;
        });
      }
      persist();
    } catch (_) {
      if (mounted && generation == token) {
        setState(() => error = l.msReadFailed);
      }
    } finally {
      if (mounted && token == generation) setState(() => picking = false);
    }
  }

  Future<void> analyze() async {
    if (busy || pages.isEmpty || uid == null || id == null) return;
    final operation = generation;
    if (uncertainScan) {
      final l = AppLocalizations.of(context);
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l.scanRetryConfirm),
          content: Text(l.scanRetryBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.scanAnalyze),
            ),
          ],
        ),
      );
      if (yes != true || !mounted || busy || operation != generation) return;
      scanRequestId = null;
      uncertainScan = false;
    }
    final token = generation,
        owner = uid!,
        target = id!,
        l = AppLocalizations.of(context);
    final source = List<String>.of(pages);
    setState(() {
      phase = 'processing';
      error = null;
      uploading = null;
      scanRequestId ??= newMenuId();
    });
    persist();
    try {
      final result = widget.recognizer != null
          ? MenuScanResult(await widget.recognizer!.recognize(source.first))
          : await scanner.analyze(
              restaurantId: target,
              uid: owner,
              paths: source,
              requestId: scanRequestId!,
              onUpload: (v) {
                if (mounted && generation == token) {
                  setState(() => uploading = v);
                }
              },
            );
      if (!mounted || generation != token) return;
      if (items.length + result.items.length > 100) {
        setState(() {
          phase = 'results';
          error = l.msLimit;
        });
        return;
      }
      setState(() {
        // Same cached scan IDs are ignored; similar names are flagged, never overwritten.
        final existingIds = items.map((v) => v.id).toSet();
        final signatures = items
            .map((v) => v.name.trim().toLowerCase())
            .toSet();
        for (final candidate in result.items) {
          if (!existingIds.add(candidate.id)) continue;
          final duplicate = !signatures.add(
            candidate.name.trim().toLowerCase(),
          );
          if (candidate.sourcePage != null &&
              candidate.sourcePage! > 0 &&
              candidate.sourcePage! <= source.length) {
            sources[candidate.id] = source[candidate.sourcePage! - 1];
          }
          items.add(
            candidate.copyWith(
              reviewStatus: 'pending',
              warnings: [
                ...candidate.warnings,
                if (duplicate) 'potential_duplicate',
              ],
            ),
          );
        }
        phase = 'results';
        requestId = null;
        error = result.items.isEmpty
            ? l.msNoItems
            : result.warnings.isNotEmpty
            ? l.scanGenericWarning
            : null;
      });
      persist();
    } on MediaFailure catch (failure) {
      if (mounted && generation == token) {
        setState(() {
          phase = 'capture';
          uncertainScan = [
            'menu_scan_retry',
            'menu_ai_timeout',
            'menu_ai_provider',
            'menu_ai_invalid',
          ].contains(failure.code);
          error = switch (failure.code) {
            'menu_ai_unconfigured' => l.scanNotConfigured,
            'menu_scan_quota' => l.scanQuotaReached,
            'menu_scan_retry' || 'menu_ai_timeout' => l.scanRetryNew,
            _ => l.scanServiceFailed,
          };
        });
      }
      persist();
    } on FormatException {
      if (mounted && generation == token) {
        setState(() {
          phase = 'capture';
          error = l.scanInvalidResponse;
        });
      }
    } catch (_) {
      if (mounted && generation == token) {
        setState(() {
          phase = 'capture';
          error = l.scanServiceFailed;
        });
      }
    }
  }

  Future<void> edit([int? index]) async {
    if (busy) return;
    final token = generation;
    if (index == null && items.length >= 100) {
      setState(() => error = AppLocalizations.of(context).msLimit);
      return;
    }
    final result = await editBusinessMenuItem(
      context,
      item: index == null ? null : items[index],
    );
    if (result == null || !mounted || generation != token) return;
    setState(() {
      if (index == null) {
        items.add(result);
      } else {
        items[index] = result;
      }
      selected.add(result.id);
      requestId = null;
      phase = 'results';
      error = null;
    });
    persist();
  }

  Future<void> approve(int index, bool value) async {
    if (busy) return;
    final item = items[index];
    if (value && item.currency == null) {
      await edit(index);
      return;
    }
    setState(() {
      if (value) {
        selected.add(item.id);
        items[index] = item.copyWith(reviewStatus: 'approved');
      } else {
        selected.remove(item.id);
      }
      requestId = null;
    });
    persist();
  }

  Future<void> save() async {
    if (busy || stale || base == null || uid == null || id == null) return;
    final l = AppLocalizations.of(context), token = generation;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.scanSaveApproved),
        content: Text(l.scanSaveConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l.bizSave),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || token != generation || busy) return;
    final owner = uid!, target = id!;
    setState(() {
      saving = true;
      error = null;
      requestId ??= newMenuId();
    });
    persist();
    try {
      await repo!.save(
        target,
        owner,
        items.where((v) => selected.contains(v.id)).toList(),
        base!.revision,
        requestId!,
      );
      if (!mounted || generation != token) return;
      await writes;
      try {
        await drafts.clear(owner, target);
      } catch (_) {
        /* The server-confirmed save still succeeded. */
      }
      if (!mounted || generation != token) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.msSaved)));
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted && generation == token) {
        setState(() => error = l.msSaveFailed);
      }
    } finally {
      if (mounted && generation == token) setState(() => saving = false);
    }
  }

  void preview(int index, {String? sourcePath}) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              '${AppLocalizations.of(c).scanSourcePage} ${index + 1}',
            ),
          ),
          body: InteractiveViewer(
            minScale: .5,
            maxScale: 5,
            child: Center(
              child: FoodImage(sourcePath ?? pages[index], fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          phase == 'results'
              ? widget.manage
                    ? l.msManage
                    : l.scanReviewTitle
              : l.ui102,
        ),
        actions: [
          if (phase == 'results')
            IconButton(
              tooltip: l.scanRescan,
              onPressed: busy ? null : () => setState(() => phase = 'capture'),
              icon: const BrandIcon(Icons.auto_awesome),
            ),
        ],
      ),
      body: FormViewport(
        bottom: false,
        child: uid == null || id == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandIcon(Icons.lock_outline),
                    const SizedBox(height: 12),
                    Text(l.msOwnersOnly),
                  ],
                ),
              )
            : StreamBuilder<BusinessMenuData?>(
                stream: stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () =>
                            setState(() => stream = repo!.watch(id!)),
                        child: Text(l.retry),
                      ),
                    );
                  }
                  final data = snapshot.data;
                  if (data == null) {
                    return snapshot.connectionState == ConnectionState.waiting
                        ? const Center(
                            child: CircularProgressIndicator.adaptive(),
                          )
                        : Center(child: Text(l.msSetup));
                  }
                  if (!data.canManage(uid)) {
                    return Center(child: Text(l.msOwnersOnly));
                  }
                  if (base == null) {
                    base = data;
                    items.addAll(data.items);
                    selected.addAll(data.items.map((v) => v.id));
                    unawaited(restore(data));
                  }
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            l.msFor(data.name),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          child: Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (stale)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: Text(l.scanDiscardDraft),
                                      content: Text(l.scanDiscardBody),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: Text(l.cancel),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: Text(l.scanLoadLatest),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || !mounted) return;
                                  final token = generation,
                                      owner = uid!,
                                      target = id!;
                                  await writes;
                                  try {
                                    await drafts.clear(owner, target);
                                  } catch (_) {}
                                  if (!mounted || token != generation) return;
                                  setState(() {
                                    items
                                      ..clear()
                                      ..addAll(data.items);
                                    selected
                                      ..clear()
                                      ..addAll(data.items.map((v) => v.id));
                                    pages.clear();
                                    sources.clear();
                                    base = data;
                                    stale = false;
                                    error = null;
                                    requestId = scanRequestId = null;
                                  });
                                },
                          child: Text(l.scanLoadLatest),
                        ),
                      if (restoring)
                        const Expanded(
                          child: Center(
                            child: CircularProgressIndicator.adaptive(),
                          ),
                        )
                      else
                        Expanded(
                          child: switch (phase) {
                            'processing' => Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const BrandIcon(
                                      Icons.auto_awesome,
                                      size: 32,
                                    ),
                                    const SizedBox(height: 20),
                                    if (uploading != null && uploading! < 1)
                                      InlineLoading(value: uploading)
                                    else
                                      const InlineLoading(),
                                    const SizedBox(height: 16),
                                    Text(
                                      uploading != null && uploading! < 1
                                          ? l.scanUploading
                                          : l.scanScanning,
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            'capture' => capture(),
                            _ => results(),
                          },
                        ),
                      if (phase == 'results' && !restoring)
                        SafeArea(
                          top: false,
                          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const ValueKey('save-business-menu'),
                              onPressed:
                                  busy ||
                                      stale ||
                                      (selected.isEmpty && base!.items.isEmpty)
                                  ? null
                                  : save,
                              icon: saving
                                  ? SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                      ),
                                    )
                                  : const Icon(Icons.check),
                              label: Text(
                                saving ? l.msSaving : l.scanSaveApproved,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget pageStrip() {
    final l = AppLocalizations.of(context);
    return SizedBox(
      height: 180,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: pages.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => SizedBox(
          width: 144,
          child: Column(
            children: [
              Expanded(
                child: Semantics(
                  label: '${l.scanSourcePage} ${i + 1}',
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => preview(i),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 144,
                        child: FoodImage(pages[i], fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: l.scanMoveEarlier,
                    onPressed: busy || i == 0
                        ? null
                        : () {
                            setState(() {
                              final p = pages.removeAt(i);
                              pages.insert(i - 1, p);
                              scanRequestId = null;
                            });
                            persist();
                          },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: l.scanRemovePage,
                    onPressed: busy
                        ? null
                        : () {
                            setState(() {
                              pages.removeAt(i);
                              scanRequestId = null;
                            });
                            persist();
                          },
                    icon: const Icon(Icons.close),
                  ),
                  IconButton(
                    tooltip: l.scanMoveLater,
                    onPressed: busy || i == pages.length - 1
                        ? null
                        : () {
                            setState(() {
                              final p = pages.removeAt(i);
                              pages.insert(i + 1, p);
                              scanRequestId = null;
                            });
                            persist();
                          },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget capture() {
    final l = AppLocalizations.of(context);
    return ListView(
      padding: EdgeInsets.only(
        top: 8,
        bottom: MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const BrandIcon(Icons.auto_awesome, size: 36),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            children: [
              Text(
                l.scanAddPhotos,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(l.scanCaptureHint, textAlign: TextAlign.center),
            ],
          ),
        ),
        if (pages.isNotEmpty) pageStrip(),
        Padding(
          padding: EdgeInsets.fromLTRB(20, pages.isEmpty ? 0 : 8, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : () => pick(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(l.ui81),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => pick(ImageSource.gallery),
                icon: const BrandIcon(Icons.photo_library_outlined),
                label: Text(l.ui14),
              ),
              if (pages.isNotEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('analyze-menu'),
                  onPressed: busy ? null : analyze,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(l.scanAnalyze),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                l.scanCloudHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton.icon(
                onPressed: busy ? null : () => edit(),
                icon: const DishPlateIcon(size: 20),
                label: Text(l.ui2),
              ),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => phase = 'results'),
                  child: Text(l.msReview),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget results() {
    final l = AppLocalizations.of(context);
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: items.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l.scanItemCount}: ${items.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(l.scanApprovalHint),
                const SizedBox(height: 8),
                Text(
                  l.scanImportedHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }
        if (index == items.length + 1) {
          return ListTile(
            leading: const DishPlateIcon(size: 24),
            title: Text(l.ui2),
            onTap: busy ? null : () => edit(),
          );
        }
        final i = index - 1, item = items[i];
        return Padding(
          key: ValueKey(item.id),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        semanticLabel: l.scanApproveItem,
                        value: selected.contains(item.id),
                        onChanged: busy ? null : (v) => approve(i, v == true),
                      ),
                      Expanded(child: BusinessMenuRow(item)),
                      IconButton(
                        tooltip: l.ui29,
                        onPressed: busy ? null : () => edit(i),
                        icon: const BrandIcon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                  if (item.reviewStatus != 'approved')
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        l.scanNeedsReview,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  if (item.priceCents == null && item.variants.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(l.scanMissingPrice),
                    ),
                  if (item.warnings.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        item.warnings.contains('potential_duplicate')
                            ? l.scanPotentialDuplicate
                            : l.scanGenericWarning,
                      ),
                    ),
                  if (item.sourceText != null)
                    ExpansionTile(
                      title: Text(l.scanSourceText),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SelectableText(item.sourceText!),
                        ),
                      ],
                    ),
                  Wrap(
                    children: [
                      if (sources[item.id] != null && item.sourcePage != null)
                        TextButton.icon(
                          onPressed: () => preview(
                            item.sourcePage! - 1,
                            sourcePath: sources[item.id],
                          ),
                          icon: const Icon(Icons.image_outlined),
                          label: Text('${l.scanSourcePage} ${item.sourcePage}'),
                        ),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () {
                                setState(() {
                                  selected.remove(item.id);
                                  sources.remove(item.id);
                                  items.removeAt(i);
                                  requestId = null;
                                });
                                persist();
                              },
                        icon: const Icon(Icons.close, size: 18),
                        label: Text(l.scanRemoveItem),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
