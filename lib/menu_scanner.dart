import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'data.dart';
import 'social_store.dart';
import 'permissions.dart';
import 'widgets.dart';

class _ScannedMenuItem {
  _ScannedMenuItem({
    required this.name,
    required this.category,
    required this.price,
    this.selected = true,
  });
  String name;
  String category;
  double price;
  bool selected;
}

class MenuScannerScreen extends StatefulWidget {
  const MenuScannerScreen({super.key, this.restaurantId});
  final int? restaurantId;
  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen>
    with SingleTickerProviderStateMixin {
  String phase = 'capture'; // capture · processing · results
  String? imagePath;
  final items = <_ScannedMenuItem>[];
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  // ── Image capture ──────────────────────────────────────────

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.camera) {
      final access = await DishcravePermissions.instance.request(
        AppPermission.camera,
      );
      if (!mounted) return;
      if (access != PermissionAccess.granted) {
        notice(
          context,
          access == PermissionAccess.permanent
              ? 'Camera is off. You can allow it from Permissions in your profile.'
              : 'Camera stays off for now. You can still add a menu by hand.',
        );
        return;
      }
    }
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (file != null && mounted) {
        setState(() {
          imagePath = file.path;
          phase = 'processing';
        });
        _pulse.repeat(reverse: true);
        _analyzeMenu();
      }
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).completion16);
      }
    }
  }

  // ── Simulated AI analysis ──────────────────────────────────

  Future<void> _analyzeMenu() async {
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted) return;
    _pulse.stop();
    setState(() {
      items
        ..clear()
        ..addAll([
          _ScannedMenuItem(
            name: 'Grilled Chicken Plate',
            category: 'Main Course',
            price: 85,
          ),
          _ScannedMenuItem(
            name: 'Beef Kofta Wrap',
            category: 'Sandwiches',
            price: 65,
          ),
          _ScannedMenuItem(
            name: 'Fattoush Salad',
            category: 'Appetizers',
            price: 45,
          ),
          _ScannedMenuItem(
            name: 'Molokhia with Rice',
            category: 'Main Course',
            price: 70,
          ),
          _ScannedMenuItem(name: 'Kunafa', category: 'Desserts', price: 40),
          _ScannedMenuItem(
            name: 'Fresh Mango Juice',
            category: 'Beverages',
            price: 30,
          ),
          _ScannedMenuItem(
            name: 'Mixed Grill Platter',
            category: 'Main Course',
            price: 120,
          ),
          _ScannedMenuItem(
            name: 'Hummus with Pita',
            category: 'Appetizers',
            price: 35,
          ),
        ]);
      phase = 'results';
    });
  }

  // ── Edit / add items ───────────────────────────────────────

  void _editItem(int index) {
    final item = items[index];
    final nameC = TextEditingController(text: item.name);
    final priceC = TextEditingController(text: item.price.toStringAsFixed(0));
    final catC = TextEditingController(text: item.category);

    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(AppLocalizations.of(context).ui29),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameC,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).name,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: catC,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).ui11,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceC,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).ui57,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                items[index] = _ScannedMenuItem(
                  name: nameC.text.trim(),
                  category: catC.text.trim().isEmpty
                      ? 'Other'
                      : catC.text.trim(),
                  price: double.tryParse(priceC.text) ?? item.price,
                  selected: item.selected,
                );
              });
              Navigator.pop(c);
            },
            child: Text(AppLocalizations.of(context).ui63),
          ),
        ],
      ),
    );
  }

  void _addManualItem() {
    final nameC = TextEditingController();
    final priceC = TextEditingController();
    final catC = TextEditingController(text: 'Main Course');

    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(AppLocalizations.of(context).ui1),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameC,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).name,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: catC,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).ui11,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceC,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).ui57,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              if (nameC.text.trim().isNotEmpty) {
                setState(() {
                  items.add(
                    _ScannedMenuItem(
                      name: nameC.text.trim(),
                      category: catC.text.trim().isEmpty
                          ? 'Other'
                          : catC.text.trim(),
                      price: double.tryParse(priceC.text) ?? 0,
                    ),
                  );
                });
              }
              Navigator.pop(c);
            },
            child: Text(AppLocalizations.of(context).ui0),
          ),
        ],
      ),
    );
  }

  void _addItems() {
    final selected = items.where((i) => i.selected).toList();
    if (selected.isEmpty) {
      notice(context, AppLocalizations.of(context).completion37);
      return;
    }
    final targetRestaurantId = widget.restaurantId ?? 0;
    for (final item in selected) {
      restaurantMenu.add(
        MenuMeal(
          DateTime.now().microsecondsSinceEpoch % 10000000,
          targetRestaurantId,
          item.name,
          item.price,
        ),
      );
    }
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        icon: BrandIcon(
          Icons.check_circle,
          color: Theme.of(context).colorScheme.secondary,
          size: 48,
        ),
        title: Text(AppLocalizations.of(context).ui44),
        content: Text(
          '${selected.length} item${selected.length == 1 ? '' : 's'} '
          'added to your restaurant menu.',
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              Navigator.pop(context);
            },
            child: Text(AppLocalizations.of(context).ui28),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) =>
      SocialScope.of(context).accountKind != 'business'
      ? Scaffold(
          appBar: AppBar(),
          body: const Center(child: BrandIcon(Icons.lock_outline)),
        )
      : Scaffold(
          appBar: AppBar(
            title: Text(AppLocalizations.of(context).ui102),
            actions: [
              if (phase == 'results')
                TextButton(
                  onPressed: () => setState(() {
                    phase = 'capture';
                    imagePath = null;
                    items.clear();
                  }),
                  child: Text(AppLocalizations.of(context).ui66),
                ),
            ],
          ),
          body: switch (phase) {
            'capture' => _captureView(),
            'processing' => _processingView(),
            'results' => _resultsView(),
            _ => const SizedBox.shrink(),
          },
        );

  // ── Capture ────────────────────────────────────────────────

  Widget _captureView() => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: .1),
                  shape: BoxShape.circle,
                ),
                child: BrandIcon(
                  Icons.auto_awesome,
                  color: Theme.of(context).colorScheme.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                AppLocalizations.of(context).ui68,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context).completion42,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const BrandIcon(Icons.camera_alt_outlined),
                  label: Text(AppLocalizations.of(context).ui81),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const BrandIcon(Icons.photo_library_outlined),
                  label: Text(AppLocalizations.of(context).ui14),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        Text(
          AppLocalizations.of(context).completion40,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
      ],
    ),
  );

  // ── Processing ─────────────────────────────────────────────

  Widget _processingView() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (imagePath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 200,
                width: double.infinity,
                child: FoodImage(imagePath!),
              ),
            ),
          const SizedBox(height: 32),
          FadeTransition(
            opacity: _pulse.drive(Tween(begin: 0.4, end: 1.0)),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: .08),
                shape: BoxShape.circle,
              ),
              child: BrandIcon(
                Icons.auto_awesome,
                color: Theme.of(context).colorScheme.primary,
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            AppLocalizations.of(context).ui5,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context).completion34,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          const SizedBox(
            width: 180,
            child: LinearProgressIndicator(
              borderRadius: BorderRadius.all(Radius.circular(4)),
            ),
          ),
        ],
      ),
    ),
  );

  // ── Results ────────────────────────────────────────────────

  Widget _resultsView() {
    final selectedCount = items.where((i) => i.selected).length;
    return Column(
      children: [
        if (imagePath != null)
          SizedBox(
            height: 140,
            width: double.infinity,
            child: FoodImage(imagePath!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondary
                      .withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: BrandIcon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.secondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${items.length} items found',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      '$selectedCount selected \u00b7 Tap to edit',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  final allSelected = items.every((i) => i.selected);
                  setState(() {
                    for (final i in items) {
                      i.selected = !allSelected;
                    }
                  });
                },
                child: Text(
                  items.every((i) => i.selected)
                      ? 'Deselect all'
                      : 'Select all',
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: items.length + 1,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, indent: 20, endIndent: 20),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    child: BrandIcon(
                      Icons.add,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  title: Text(AppLocalizations.of(context).ui2),
                  subtitle: Text(
                    AppLocalizations.of(context).completion43,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                  onTap: _addManualItem,
                );
              }
              final item = items[index];
              final priceLabel = item.price == item.price.roundToDouble()
                  ? item.price.toStringAsFixed(0)
                  : item.price.toStringAsFixed(2);
              return ListTile(
                leading: Checkbox(
                  value: item.selected,
                  activeColor: Theme.of(context).colorScheme.primary,
                  onChanged: (v) => setState(() => item.selected = v ?? false),
                ),
                title: Text(
                  item.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: item.selected
                        ? null
                        : TextDecoration.lineThrough,
                    color: item.selected
                        ? null
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                subtitle: Text(
                  '${item.category} \u00b7 EGP $priceLabel',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
                trailing: IconButton(
                  icon: const BrandIcon(Icons.edit_outlined, size: 20),
                  onPressed: () => _editItem(index),
                ),
                onTap: () => _editItem(index),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: selectedCount > 0 ? _addItems : null,
                icon: const BrandIcon(Icons.add_business),
                label: Text(
                  'Add $selectedCount item${selectedCount == 1 ? '' : 's'} to menu',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
