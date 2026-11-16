import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'brand_icons.dart';
import 'business_menu.dart';
import 'business_menu_widgets.dart';
import 'dish_plate_icon.dart';
import 'l10n/app_localizations.dart';
import 'menu_recognition.dart';
import 'permissions.dart';
import 'social_store.dart';
import 'widgets.dart';

class MenuScannerScreen extends StatefulWidget {
  const MenuScannerScreen({
    super.key,
    this.restaurantId,
    this.manage = false,
    this.repository,
    this.recognizer = const DeviceMenuRecognizer(),
    this.pickImage,
  });
  final String? restaurantId;
  final bool manage;
  final BusinessMenuRepository? repository;
  final MenuRecognizer recognizer;
  final Future<String?> Function(ImageSource)? pickImage;
  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen> {
  BusinessMenuRepository? repo;
  Stream<BusinessMenuData?>? stream;
  BusinessMenuData? base;
  String? uid, id, imagePath, error, requestId;
  final items = <BusinessMenuItem>[];
  final selected = <String>{};
  late String phase = widget.manage ? 'results' : 'capture';
  bool saving = false;
  int generation = 0;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    final nextUid = store.accountKind == 'business'
        ? store.profileUserId
        : null;
    final nextId = widget.restaurantId ?? nextUid;
    if (uid != nextUid || id != nextId) {
      uid = nextUid;
      id = nextId;
      generation++;
      base = null;
      items.clear();
      selected.clear();
      error = null;
      imagePath = null;
      requestId = null;
      phase = widget.manage ? 'results' : 'capture';
      saving = false;
      stream = uid == null || id == null
          ? null
          : (repo ??= widget.repository ?? CloudBusinessMenuRepository()).watch(
              id!,
            );
    }
  }

  Future<void> pick(ImageSource source) async {
    if (saving) return;
    final token = generation, originalUid = uid;
    if (source == ImageSource.camera && widget.pickImage == null) {
      final status = await DishcravePermissions.instance.request(
        AppPermission.camera,
      );
      if (!mounted || generation != token) return;
      if (status != PermissionAccess.granted) {
        setState(() => error = AppLocalizations.of(context).msCamera);
        return;
      }
    }
    try {
      final path = widget.pickImage != null
          ? await widget.pickImage!(source)
          : (await ImagePicker().pickImage(
              source: source,
              maxWidth: 2400,
              imageQuality: 90,
              requestFullMetadata: false,
            ))?.path;
      if (path == null || !mounted || generation != token || uid != originalUid) {
        return;
      }
      setState(() {
        imagePath = path;
        phase = 'processing';
        error = null;
      });
      final found = await widget.recognizer.recognize(path);
      if (!mounted || generation != token || uid != originalUid) return;
      setState(() {
        final known = items
            .map((v) => '${v.name.toLowerCase()}/${v.priceCents}')
            .toSet();
        for (final item in found) {
          if (items.length >= 100) break;
          if (known.add('${item.name.toLowerCase()}/${item.priceCents}')) {
            items.add(item);
            selected.add(item.id);
          }
        }
        phase = 'results';
        requestId = null;
        if (found.isEmpty) error = AppLocalizations.of(context).msNoItems;
      });
    } catch (_) {
      if (mounted && generation == token) {
        setState(() {
          phase = 'results';
          error = AppLocalizations.of(context).msReadFailed;
        });
      }
    }
  }

  Future<void> edit([int? index]) async {
    if (saving) return;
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
        selected.add(result.id);
      } else {
        items[index] = result;
      }
      requestId = null;
      phase = 'results';
      error = null;
    });
  }

  Future<void> save() async {
    if (saving || base == null || uid == null || id == null) return;
    if (selected.isEmpty && base!.items.isNotEmpty) {
      final l = AppLocalizations.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l.msClearConfirm),
          content: Text(l.msClearBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.msSaveMenu),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || saving) return;
    }
    final originalUid = uid!, target = id!, token = generation;
    setState(() {
      saving = true;
      error = null;
      requestId ??= newMenuId();
    });
    try {
      await repo!.save(
        target,
        originalUid,
        items.where((v) => selected.contains(v.id)).toList(),
        base!.revision,
        requestId!,
      );
      if (!mounted ||
          generation != token ||
          SocialScope.of(context).profileUserId != originalUid) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).msSaved)),
      );
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted && generation == token) {
        setState(() => error = AppLocalizations.of(context).msSaveFailed);
      }
    } finally {
      if (mounted && generation == token) setState(() => saving = false);
    }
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
        title: Text(widget.manage ? l.msManage : l.ui102),
        actions: [
          if (phase == 'results')
            IconButton(
              tooltip: l.completion36,
              onPressed: saving
                  ? null
                  : () => setState(() => phase = 'capture'),
              icon: const BrandIcon(Icons.auto_awesome),
            ),
        ],
      ),
      body: uid == null || id == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandIcon(Icons.lock_outline),
                  Text(l.msOwnersOnly),
                ],
              ),
            )
          : StreamBuilder<BusinessMenuData?>(
              stream: stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.bizLoadError),
                        TextButton(
                          onPressed: () =>
                              setState(() => stream = repo!.watch(id!)),
                          child: Text(l.retry),
                        ),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(l.msSetup),
                    ),
                  );
                }
                final data = snapshot.data!;
                if (!data.managers.contains(uid)) {
                  return Center(child: Text(l.msOwnersOnly));
                }
                if (base == null) {
                  base = data;
                  items.addAll(data.items);
                  selected.addAll(data.items.map((v) => v.id));
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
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
                    Expanded(
                      child: switch (phase) {
                        'processing' => Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const BrandIcon(Icons.auto_awesome, size: 32),
                              const SizedBox(height: 20),
                              const CircularProgressIndicator.adaptive(),
                              const SizedBox(height: 16),
                              Text(l.ui5),
                            ],
                          ),
                        ),
                        'capture' => _capture(),
                        _ => _results(),
                      },
                    ),
                    if (phase == 'results')
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const ValueKey('save-business-menu'),
                              onPressed:
                                  saving ||
                                      (items.isEmpty && base!.items.isEmpty)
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
                              label: Text(saving ? l.msSaving : l.msSaveMenu),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }

  Widget _capture() {
    final l = AppLocalizations.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const BrandIcon(Icons.auto_awesome, size: 36),
          const SizedBox(height: 20),
          Text(l.ui68, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(l.msScanHint, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => pick(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: Text(l.ui81),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => pick(ImageSource.gallery),
              icon: const BrandIcon(Icons.photo_library_outlined),
              label: Text(l.ui14),
            ),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () => edit(),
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
    );
  }

  Widget _results() {
    final l = AppLocalizations.of(context);
    return Column(
      children: [
        if (imagePath != null)
          SizedBox(
            height: 100,
            width: double.infinity,
            child: FoodImage(imagePath!, fit: BoxFit.contain),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(l.msReviewHint),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == items.length) {
                return ListTile(
                  leading: const DishPlateIcon(size: 24),
                  title: Text(l.ui2),
                  onTap: saving ? null : () => edit(),
                );
              }
              final item = items[index];
              return ListTile(
                key: ValueKey(item.id),
                leading: Checkbox(
                  value: selected.contains(item.id),
                  onChanged: saving
                      ? null
                      : (value) => setState(() {
                          value == true
                              ? selected.add(item.id)
                              : selected.remove(item.id);
                          requestId = null;
                        }),
                ),
                title: Text(item.name),
                subtitle: Text(
                  [
                    item.category,
                    menuPrice(context, item.priceCents),
                  ].where((v) => v.isNotEmpty).join(' · '),
                ),
                trailing: IconButton(
                  tooltip: l.ui29,
                  onPressed: saving ? null : () => edit(index),
                  icon: const BrandIcon(Icons.edit_outlined),
                ),
                onTap: saving ? null : () => edit(index),
              );
            },
          ),
        ),
      ],
    );
  }
}
