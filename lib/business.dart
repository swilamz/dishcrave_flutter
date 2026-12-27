import 'form_layout.dart';
import 'business_profile_switcher.dart';
import 'restaurant_profile_repository.dart';
import 'restaurant_collections_screen.dart';
import 'review_stars.dart';
import 'restaurant_logo.dart';
import 'business_claim.dart';
import 'menu_scanner.dart';
import 'dish_plate_icon.dart';
import 'business_dashboard_screen.dart';
import 'restaurant_profile_screen.dart';
import 'verification_email_ui.dart';
import 'phone_number_input.dart';
import 'app_preferences.dart';
import 'social_connections.dart';
import 'widgets.dart';

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'inline_loading.dart';

import 'package:image_picker/image_picker.dart';

import 'brand_icons.dart';
import 'social_store.dart';
import 'local_media_client.dart';
import 'product_telemetry.dart';
import 'remote_media_image.dart';
import 'l10n/app_localizations.dart';

String businessStatus(BuildContext context, String? status) {
  final l = AppLocalizations.of(context);
  return switch (status) {
    'approved' => l.bizApproved,
    'rejected' => l.bizRejected,
    'changes_requested' => l.bizChanges,
    'draft' => l.bizDraft,
    _ => l.bizPending,
  };
}

class BusinessDashboard extends StatefulWidget {
  const BusinessDashboard({super.key, this.restaurantId, this.onProfile});
  final String? restaurantId;
  final VoidCallback? onProfile;
  @override
  State<BusinessDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<BusinessDashboard> {
  String? _applicationUid;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _application;

  void _watchApplication(String uid) {
    _applicationUid = uid;
    _application = FirebaseFirestore.instance
        .collection('businessApplications')
        .doc(uid)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context), l = AppLocalizations.of(context);
    final uid = store.profileUserId;
    if (uid == null || store.cloudSocial == null) {
      return Center(child: Text(l.bizSetup));
    }
    if (widget.restaurantId case final id?) return _dashboard(uid, id);
    if (store.businessContextLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (store.businessContextError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.bizLoadError),
            TextButton(
              onPressed: () => store.connectBusinessContext(),
              child: Text(l.retry),
            ),
          ],
        ),
      );
    }
    if (store.activeBusiness case final restaurant?) {
      return _dashboard(uid, restaurant.id);
    }
    if (store.managedBusinesses.length > 1) {
      return Center(
        child: FilledButton.icon(
          onPressed: () => showProfileSwitcher(context, businessOnly: true),
          icon: const BrandIcon(Icons.storefront_outlined),
          label: Text(l.storyChooseBusiness),
        ),
      );
    }
    if (_applicationUid != uid) _watchApplication(uid);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      key: ValueKey(uid),
      stream: _application,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => _watchApplication(uid)),
              child: Text(l.retry),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return BusinessDraftDashboard(uid: uid, data: snapshot.data!.data());
      },
    );
  }

  Widget _dashboard(String uid, String id) {
    return BusinessDashboardScreen(
      id: id,
      viewerUid: uid,
      notice: const VerificationEmailNotice(),
      draftBuilder: (_) =>
          Center(child: Text(AppLocalizations.of(context).rpUnavailable)),
      onProfile: (r) async {
        if (widget.onProfile case final showProfile?) {
          showProfile();
          return;
        }
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => RestaurantBusinessProfile(id: r.id),
          ),
        );
      },
      onEdit: (r) => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => EditRestaurantScreen(id: r.id, data: r.values),
        ),
      ),
      onMedia: (r) => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => BusinessMediaEditor(id: r.id, data: r.values),
        ),
      ),
      onFollowers: (r) => Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ConnectionsScreen(uid: r.id, following: false, restaurant: true),
        ),
      ),
    );
  }
}

class BusinessApplicationScreen extends StatefulWidget {
  const BusinessApplicationScreen({super.key});
  @override
  State<BusinessApplicationScreen> createState() => _ApplicationState();
}

class _ApplicationState extends State<BusinessApplicationScreen> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final key in [
      'name',
      'category',
      'description',
      'email',
      'phone',
      'applicant',
      'address',
      'location',
      'evidence',
      'hours',
    ])
      key: TextEditingController(),
  };
  String logo = '', cover = '';
  List<String> menus = [];
  bool busy = false, review = false, submitted = false;
  String? failure;
  bool initialized = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    final d = SocialScope.of(context).draft;
    logo = d.logo;
    cover = d.coverPhoto;
    final initial = {
      'name': d.businessName,
      'category': d.businessType,
      'description': d.businessBio,
      'email': d.businessEmail,
      'phone': d.phone,
      'applicant': d.displayName,
      'address': [
        d.street,
        d.area,
        d.businessCity,
      ].where((v) => v.trim().isNotEmpty).join(', '),
      'location': d.businessCity,
      'hours': d.hours.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
    };
    for (final e in initial.entries) {
      fields[e.key]!.text = e.value;
    }
    loadDraft();
  }

  Future<void> loadDraft() async {
    try {
      final uid = SocialScope.of(context).profileUserId;
      final saved =
          (await FirebaseFirestore.instance
                  .collection('businessApplications')
                  .doc(uid)
                  .get())
              .data();
      if (saved != null && saved['claimRestaurantId'] == null && mounted) {
        setState(() {
          for (final k in fields.keys) {
            fields[k]!.text = saved[k]?.toString() ?? fields[k]!.text;
            if (k == 'address' &&
                fields[k]!.text.replaceAll(',', '').trim().isEmpty) {
              fields[k]!.clear();
            }
          }
          logo = saved['logoId'] == null
              ? ''
              : 'local-media:${saved['logoId']}';
          cover = saved['coverId'] == null
              ? ''
              : 'local-media:${saved['coverId']}';
          menus = (saved['menuIds'] as List? ?? [])
              .map((v) => 'local-media:$v')
              .toList();
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pick(String kind) async {
    final picker = ImagePicker();
    if (kind == 'menu') {
      final files = await picker.pickMultiImage(limit: 6, imageQuality: 85);
      if (mounted && files.isNotEmpty) {
        setState(() => menus = files.take(6).map((f) => f.path).toList());
      }
    } else {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (mounted && file != null) {
        setState(() {
          if (kind == 'logo') {
            logo = file.path;
          } else {
            cover = file.path;
          }
        });
      }
    }
  }

  Widget preview(String path) => SizedBox(
    width: 88,
    height: 88,
    child: path.startsWith('local-media:')
        ? RemoteMediaImage(path.substring(12))
        : Image.file(File(path), fit: BoxFit.cover),
  );
  Future<String> upload(String path, int slot) async {
    if (path.startsWith('local-media:')) return path.substring(12);
    final result = await LocalMediaClient.shared.upload(
      path,
      'business-${DateTime.now().microsecondsSinceEpoch}',
      slot,
      onProgress: (_) {},
    );
    return result['mediaId'] as String;
  }

  Future<void> save(bool submit) async {
    if (busy) return;
    final l = AppLocalizations.of(context);
    if (submit && !form.currentState!.validate()) return;
    if (submit && (logo.isEmpty || cover.isEmpty)) {
      setState(() => failure = l.bizMediaRequired);
      return;
    }
    setState(() => busy = true);
    try {
      final logoId = logo.isEmpty ? null : await upload(logo, 0);
      if (logoId != null) logo = 'local-media:$logoId';
      final coverId = cover.isEmpty ? null : await upload(cover, 0);
      if (coverId != null) cover = 'local-media:$coverId';
      final menuIds = <String>[];
      for (var i = 0; i < menus.length; i++) {
        final id = await upload(menus[i], 0);
        menus[i] = 'local-media:$id';
        menuIds.add(id);
      }
      await AppPreferences.instance.syncEmailLocale();
      await LocalMediaClient.shared.socialRequest('/v1/business/application', {
        'submit': submit,
        'data': {
          for (final e in fields.entries) e.key: e.value.text.trim(),
          'logoId': ?logoId,
          'coverId': ?coverId,
          'menuIds': menuIds,
        },
      });
      if (mounted) setState(() => submitted = submit);
      if (!submit && mounted) Navigator.pop(context);
    } catch (error) {
      debugPrint(
        'Business application save failed (${error.runtimeType}): ${error is MediaFailure ? error.message : "Unexpected error"}',
      );
      if (mounted) setState(() => failure = l.bizSaveError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (submitted) {
      return Scaffold(
        appBar: AppBar(),
        body: FormViewport(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: preview(logo)),
                const SizedBox(height: 12),
                Text(
                  fields['name']!.text,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                Text(
                  l.bizAlmost,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(l.bizSubmitted, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Text(
                  l.bizPending,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 16),
                const VerificationEmailNotice(),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l.bizGo),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final labels = {
      'name': l.bizName,
      'category': l.bizCategory,
      'description': l.bizDescription,
      'email': l.bizEmail,
      'phone': l.bizPhone,
      'applicant': l.bizApplicant,
      'address': l.bizAddress,
      'location': l.bizLocation,
      'evidence': l.bizEvidence,
      'hours': l.bizHours,
    };
    return Scaffold(
      appBar: AppBar(title: Text(review ? l.bizReview : l.bizSetup)),
      body: FormViewport(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              for (final e in fields.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: TextFormField(
                    controller: e.value,
                    readOnly: review || busy,
                    maxLines:
                        ['description', 'evidence', 'hours'].contains(e.key)
                        ? 3
                        : 1,
                    decoration: InputDecoration(labelText: labels[e.key]),
                    keyboardType: e.key == 'email'
                        ? TextInputType.emailAddress
                        : e.key == 'phone'
                        ? TextInputType.phone
                        : TextInputType.multiline,
                    textInputAction:
                        ['description', 'evidence', 'hours'].contains(e.key)
                        ? TextInputAction.newline
                        : TextInputAction.next,
                    validator: (raw) {
                      if (e.key == 'hours') return null;
                      final value = (raw ?? '').trim();
                      if (value.isEmpty) return l.bizRequired;
                      if (e.key == 'email' &&
                          !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                              .hasMatch(value)) {
                        return l.bizValidEmail;
                      }
                      if (e.key == 'phone' &&
                          RegExp(r'\d').allMatches(value).length < 6) {
                        return l.bizValidPhone;
                      }
                      final min =
                          {
                            'name': 2,
                            'applicant': 2,
                            'address': 5,
                            'description': 10,
                            'evidence': 20,
                          }[e.key] ??
                          1;
                      return value.length < min ? l.bizMoreDetails : null;
                    },
                  ),
                ),
              if (logo.isNotEmpty || cover.isNotEmpty || menus.isNotEmpty) ...[
                Wrap(
                  runSpacing: 10,
                  spacing: 10,
                  children: [
                    if (logo.isNotEmpty) preview(logo),
                    if (cover.isNotEmpty) preview(cover),
                    for (final m in menus) preview(m),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (!review) ...[
                OutlinedButton(
                  onPressed: busy ? null : () => pick('logo'),
                  child: Text(l.bizLogo),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: busy ? null : () => pick('cover'),
                  child: Text(l.bizCover),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: busy ? null : () => pick('menu'),
                  child: Text(l.bizMenus),
                ),
                const SizedBox(height: 8),
              ],
              if (failure != null)
                Text(
                  failure!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (busy) const InlineLoading(),
              FilledButton(
                onPressed: busy
                    ? null
                    : review
                    ? () => save(true)
                    : () {
                        if (form.currentState!.validate()) {
                          setState(() => review = true);
                        }
                      },
                child: Text(review ? l.bizSubmit : l.bizReview),
              ),
              if (review)
                TextButton(
                  onPressed: busy ? null : () => setState(() => review = false),
                  child: Text(l.bizEdit),
                ),
              TextButton(
                onPressed: busy ? null : () => save(false),
                child: Text(l.bizDraft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RestaurantBusinessProfile extends StatelessWidget {
  const RestaurantBusinessProfile({
    super.key,
    required this.id,
    this.repository,
    this.actions,
    this.dashboardAction,
    this.initialIntent,
  });
  final String id;
  final RestaurantProfileRepository? repository;
  final List<Widget>? actions;
  final VoidCallback? dashboardAction;
  final RestaurantProfileIntent? initialIntent;
  @override
  Widget build(BuildContext context) => RestaurantProfileScreen(
    id: id,
    repository: repository,
    actions: actions,
    initialIntent: initialIntent,
    onEdit: (r) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => EditRestaurantScreen(id: r.id, data: r.values),
      ),
    ),
    onDashboard: (r) async {
      if (dashboardAction case final showDashboard?) {
        showDashboard();
        return;
      }
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: Text(AppLocalizations.of(context).bizDashboard),
            ),
            body: BusinessDashboard(restaurantId: r.id),
          ),
        ),
      );
    },
    onManageMedia: (r) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BusinessMediaEditor(id: r.id, data: r.values),
      ),
    ),
    onReview: (r) async {
      final store = SocialScope.read(context);
      final identity = store.authorContext;
      final uid = identity.uid;
      if (uid == null ||
          identity.business ||
          store.managedBusiness(r.id) != null) {
        return;
      }
      ProductTelemetry.instance.log(ProductEvent.reviewOpened);
      final db = store.remotePosts?.db;
      RestaurantFeedback? initial;
      if (db != null) {
        try {
          final doc = await db
              .doc('restaurants/${r.id}/reviews/$uid')
              .get(const GetOptions(source: Source.server));
          if (doc.exists) initial = RestaurantFeedback(uid, doc.data()!);
        } catch (_) {
          if (context.mounted) {
            notice(context, AppLocalizations.of(context).bizLoadError);
          }
          return;
        }
      }
      if (!context.mounted || identity != store.authorContext) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => BusinessReviewEditor(id: r.id, initial: initial),
        ),
      );
    },
    onFollowers: (r) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ConnectionsScreen(uid: r.id, following: false, restaurant: true),
      ),
    ),
  );
}

class EditRestaurantScreen extends StatefulWidget {
  const EditRestaurantScreen({super.key, required this.id, required this.data});
  final String id;
  final Map<String, dynamic> data;
  @override
  State<EditRestaurantScreen> createState() => _EditRestaurantState();
}

class _EditRestaurantState extends State<EditRestaurantScreen> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: original.name);
  late final description = TextEditingController(text: original.description);
  late final hours = TextEditingController(text: original.hours);
  late final publicEmail = TextEditingController(text: original.publicEmail);
  late final publicPhone = TextEditingController(text: original.publicPhone);
  late final original = RestaurantProfileData(widget.id, widget.data);
  bool busy = false;

  String get _path =>
      '/v1/business/restaurants/${Uri.encodeComponent(widget.id)}';

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    hours.dispose();
    publicEmail.dispose();
    publicPhone.dispose();
    super.dispose();
  }

  Future<void> _saveDetails(String uid) async {
    if (!form.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    final phone = asciiPhoneDigits(publicPhone.text).trim();
    final changes = {
      if (name.text.trim() != original.name) 'name': name.text.trim(),
      if (description.text.trim() != original.description)
        'description': description.text.trim(),
      if (hours.text.trim() != original.hours) 'hours': hours.text.trim(),
      if (publicEmail.text.trim() != original.publicEmail)
        'publicEmail': publicEmail.text.trim(),
      if (phone != original.publicPhone) 'publicPhone': phone,
    };
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }

    setState(() => busy = true);
    try {
      final response = await LocalMediaClient.shared.socialRequest(
        _path,
        changes,
        method: 'PATCH',
        expectedUid: uid,
      );
      if (mounted && response['renamePending'] == true) {
        notice(context, l.renamePending);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) notice(context, l.bizSaveError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _changeLogo(String uid) async {
    final l = AppLocalizations.of(context);
    final media = LocalMediaClient.shared;
    setState(() => busy = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (image == null || !mounted) return;
      final store = SocialScope.of(context);
      if (store.profileUserId != uid ||
          media.userId != uid ||
          !store.managedBusinesses.any((r) => r.id == widget.id)) {
        notice(context, l.bdRestricted);
        return;
      }
      final upload = await media.upload(
        image.path,
        'business-${DateTime.now().microsecondsSinceEpoch}',
        0,
        onProgress: (_) {},
      );
      await media.socialRequest(
        '$_path/media',
        {'logoId': upload['mediaId']},
        method: 'PUT',
        expectedUid: uid,
      );
      if (mounted) notice(context, l.ownerLogoSaved);
    } catch (_) {
      if (mounted) notice(context, l.bizSaveError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.of(context);
    final uid = store.profileUserId;
    final business = store.managedBusinesses
        .where((r) => r.id == widget.id)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(l.bizEdit)),
      body: store.businessContextLoading
          ? const Center(child: CircularProgressIndicator())
          : uid == null || business == null
          ? Center(child: Text(l.bdRestricted))
          : Form(
              key: form,
              child: FormViewport(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (busy) const InlineLoading(),
                    Center(
                      child: RestaurantLogo(
                        business,
                        size: 78,
                        radius: 16,
                        decodeWidth: 234,
                      ),
                    ),
                    Center(
                      child: TextButton.icon(
                        onPressed: busy ? null : () => _changeLogo(uid),
                        icon: const BrandIcon(Icons.photo_outlined),
                        label: Text(l.bizLogo),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: name,
                      maxLength: 120,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(labelText: l.bizName),
                      validator: (value) =>
                          (value?.trim().length ?? 0) < 2 ? l.option60 : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: description,
                      maxLength: 2000,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: l.bizDescription),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: hours,
                      maxLength: 1000,
                      maxLines: 5,
                      decoration: InputDecoration(labelText: l.bizHours),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: publicEmail,
                      maxLength: 200,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: l.ownerPublicEmail,
                      ),
                      validator: (input) {
                        final value = input?.trim() ?? '';
                        return value.isEmpty ||
                                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(value)
                            ? null
                            : l.ownerPublicContactInvalid;
                      },
                    ),
                    TextFormField(
                      controller: publicPhone,
                      maxLength: 32,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: l.ownerPublicPhone,
                      ),
                      validator: (input) {
                        final value = asciiPhoneDigits(input ?? '').trim();
                        return value.isEmpty ||
                                (RegExp(r'^\+?[0-9(). -]{6,31}$')
                                        .hasMatch(value) &&
                                    value
                                            .replaceAll(RegExp(r'\D'), '')
                                            .length >=
                                        6)
                            ? null
                            : l.ownerPublicContactInvalid;
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : () => _saveDetails(uid),
                      child: Text(l.saveChanges),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _RenameQueue extends StatelessWidget {
  const _RenameQueue();

  Future<void> decide(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> row,
    String status,
    String action,
  ) async {
    final l = AppLocalizations.of(context);
    final client = LocalMediaClient.shared;
    final uid = client.userId;
    if (uid == null) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action),
        content: Text('${row.get("currentName")} → ${row.get("proposedName")}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return;
    try {
      await client.socialRequest(
        '/v1/business/restaurants/${row.id}/rename-decision',
        {'revision': row.get('revision'), 'status': status},
        expectedUid: uid,
      );
    } catch (_) {
      if (context.mounted) notice(context, l.bizSaveError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.renameRequests)),
      body: SafeArea(
        child: StreamBuilder(
          stream: FirebaseFirestore.instance
              .collection('restaurantRenameRequests')
              .where('status', isEqualTo: 'pending')
              .limit(30)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
            if (!snapshot.hasData) return const Center(child: InlineLoading());
            final rows = snapshot.data!.docs;
            if (rows.isEmpty) return Center(child: Text(l.bizNoData));
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(height: 32),
              itemBuilder: (context, index) {
                final row = rows[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.get('currentName'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(l.proposedName(row.get('proposedName'))),
                    Text(row.id, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () =>
                              decide(context, row, 'approved', l.bizApprove),
                          child: Text(l.bizApprove),
                        ),
                        OutlinedButton(
                          onPressed: () =>
                              decide(context, row, 'rejected', l.bizReject),
                          child: Text(l.bizReject),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class BusinessAdminScreen extends StatelessWidget {
  const BusinessAdminScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.bizAdmin),
        actions: [
          IconButton(
            tooltip: l.renameRequests,
            icon: const BrandIcon(Icons.drive_file_rename_outline),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _RenameQueue()),
            ),
          ),
          IconButton(
            tooltip: l.emailDelivery,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const EmailDeliveryScreen()),
            ),
            icon: const BrandIcon(Icons.mark_email_read_outlined),
          ),
        ],
      ),
      body: FutureBuilder<IdTokenResult>(
        future: FirebaseAuth.instance.currentUser?.getIdTokenResult(),
        builder: (context, auth) {
          if (auth.data?.claims?['admin'] != true) {
            return Center(child: Text(l.bizLoadError));
          }
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('businessApplications')
                .where('status', isEqualTo: 'pending')
                .limit(30)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(l.bizLoadError);
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.docs.isEmpty) {
                return Center(child: Text(l.bizNoData));
              }
              return ListView(
                children: [
                  for (final d in snapshot.data!.docs)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (d.data()['claimRestaurantId'] != null)
                              Text(l.bizClaimReview),
                            Text(d.data()['name']),
                            Text(d.data()['applicant']),
                            Text(d.data()['address']),
                            if (d.data()['email'] case final String email)
                              Text(email),
                            Text(d.data()['evidence']),
                            Wrap(
                              children: [
                                for (final decision in {
                                  'approved': l.bizApprove,
                                  'rejected': l.bizReject,
                                  'changes_requested': l.bizRequestChanges,
                                }.entries)
                                  TextButton(
                                    onPressed: () async {
                                      final note = TextEditingController();
                                      final internal = TextEditingController();
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: Text(decision.value),
                                          content: SingleChildScrollView(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                TextField(
                                                  controller: note,
                                                  maxLength: 2000,
                                                  maxLines: 3,
                                                  decoration: InputDecoration(
                                                    labelText:
                                                        l.emailPublicReason,
                                                  ),
                                                ),
                                                const SizedBox(height: 12),
                                                TextField(
                                                  controller: internal,
                                                  maxLength: 2000,
                                                  maxLines: 3,
                                                  decoration: InputDecoration(
                                                    labelText:
                                                        l.emailPrivateNotes,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: Text(l.bizCancel),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: Text(l.bizSave),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirmed == true) {
                                        try {
                                          await LocalMediaClient.shared
                                              .socialRequest(
                                                '/v1/business/applications/${d.id}/decision',
                                                {
                                                  'status': decision.key,
                                                  'publicReason': note.text,
                                                  'internalNotes':
                                                      internal.text,
                                                  'expectedRevision': d
                                                      .data()['revision'],
                                                },
                                              );
                                        } catch (_) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(l.bizSaveError),
                                              ),
                                            );
                                          }
                                        }
                                      }
                                      note.dispose();
                                      internal.dispose();
                                    },
                                    child: Text(decision.value),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class BusinessReviewEditor extends StatefulWidget {
  const BusinessReviewEditor({
    super.key,
    required this.id,
    this.media,
    this.initial,
  });
  final RestaurantFeedback? initial;
  final String id;
  final LocalMediaClient? media;
  @override
  State<BusinessReviewEditor> createState() => _BusinessReviewEditorState();
}

class _BusinessReviewEditorState extends State<BusinessReviewEditor> {
  final text = TextEditingController();
  final scores = <String, int>{};
  int? rating;
  bool? recommended;
  bool busy = false;
  late final principal = SocialScope.of(context).authorContext;
  @override
  void initState() {
    super.initState();
    final existing = widget.initial;
    if (existing == null) return;
    text.text = existing.text;
    final value = existing.rating;
    if (value != null && value >= 1 && value <= 5 && value == value.toInt()) {
      rating = value.toInt();
    }
    scores.addAll(existing.aspectRatings);
    recommended = existing.recommended;
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    final identity = principal;
    if (identity.uid == null ||
        (widget.initial != null && widget.initial!.uid != identity.uid) ||
        identity.business ||
        SocialScope.of(context).authorContext != identity) {
      return Scaffold(
        appBar: AppBar(title: Text(l.writeRestaurantReview)),
        body: Center(child: Text(l.storyReviewPersonalOnly)),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initial == null
              ? l.writeRestaurantReview
              : l.editRestaurantReview,
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.paddingOf(context).bottom.clamp(16.0, double.infinity),
        ),
        children: [
          Text(l.reviewOverall, style: Theme.of(context).textTheme.titleMedium),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ReviewStars(
              value: rating,
              onChanged: busy ? null : (n) => setState(() => rating = n),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l.reviewTextLabel,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Semantics(
            label: l.reviewTextLabel,
            child: TextField(
              controller: text,
              enabled: !busy,
              minLines: 3,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: l.restaurantReviewPrompt,
                hintMaxLines: 3,
              ),
            ),
          ),
          ExpansionTile(
            iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
            collapsedIconColor: Theme.of(context).colorScheme.onSurfaceVariant,
            textColor: Theme.of(context).colorScheme.onSurface,
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            childrenPadding: const EdgeInsets.only(top: 4),
            title: Text(l.reviewOptionalDetails),
            children: [
              ReviewFields(
                scores: scores,
                recommended: recommended,
                onScore: busy
                    ? null
                    : (key, value) => setState(() {
                        if (value == null) {
                          scores.remove(key);
                        } else {
                          scores[key] = value;
                        }
                      }),
                onRecommend: busy
                    ? null
                    : (value) => setState(() => recommended = value),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder(
            valueListenable: text,
            builder: (context, value, _) => FilledButton(
              onPressed: busy || rating == null || value.text.trim().isEmpty
                  ? null
                  : () async {
                      if (busy || text.text.trim().isEmpty) return;
                      if (SocialScope.of(context).authorContext != identity ||
                          identity.business) {
                        notice(context, l.storyReviewPersonalOnly);
                        return;
                      }
                      setState(() => busy = true);
                      try {
                        await (widget.media ?? LocalMediaClient.shared)
                            .socialRequest(
                              '/v1/business/restaurants/${widget.id}/reviews',
                              {
                                'rating': rating,
                                'text': text.text.trim(),
                                if (widget.initial != null ||
                                    scores.isNotEmpty ||
                                    recommended != null)
                                  'details': {
                                    ...scores,
                                    if (recommended != null)
                                      'recommended': recommended,
                                  },
                              },
                              expectedUid: identity.uid,
                            );
                        ProductTelemetry.instance.log(
                          ProductEvent.reviewPublished,
                        );
                        if (context.mounted) Navigator.pop(context);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.bizSaveError)),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              child: busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l.bizSave),
            ),
          ),
        ],
      ),
    );
  }
}

class BusinessMediaEditor extends StatefulWidget {
  const BusinessMediaEditor({super.key, required this.id, required this.data});
  final String id;
  final Map<String, dynamic> data;
  @override
  State<BusinessMediaEditor> createState() => _BusinessMediaEditorState();
}

class _BusinessMediaEditorState extends State<BusinessMediaEditor> {
  bool busy = false;
  Future<void> pick(bool menu) async {
    final l = AppLocalizations.of(context);
    final store = SocialScope.of(context);
    final uid = store.profileUserId;
    if (uid == null || !store.managedBusinesses.any((r) => r.id == widget.id)) {
      return;
    }
    final files = await ImagePicker().pickMultiImage(
      limit: 6,
      imageQuality: 85,
    );
    if (files.isEmpty || !mounted) return;
    if (LocalMediaClient.shared.userId != uid) return;
    setState(() => busy = true);
    try {
      final ids = <String>[];
      for (final f in files) {
        final response = await LocalMediaClient.shared.upload(
          f.path,
          'business-${DateTime.now().microsecondsSinceEpoch}',
          0,
          onProgress: (_) {},
        );
        ids.add(response['mediaId']);
      }
      await LocalMediaClient.shared.socialRequest(
        '/v1/business/restaurants/${Uri.encodeComponent(widget.id)}/media',
        {(menu ? 'menuIds' : 'photoIds'): ids},
        method: 'PUT',
        expectedUid: uid,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.bizSaveError)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.of(context);
    if (!store.managedBusinesses.any((r) => r.id == widget.id)) {
      return Scaffold(
        appBar: AppBar(title: Text(l.rpManageMedia)),
        body: Center(
          child: store.businessContextLoading
              ? const CircularProgressIndicator()
              : Text(l.bdRestricted),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.rpManageMedia)),
      body: FormViewport(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (busy) const InlineLoading(),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            MenuScannerScreen(restaurantId: widget.id),
                      ),
                    ),
              icon: const Icon(Icons.auto_awesome),
              label: Text(l.completion36),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MenuScannerScreen(
                          restaurantId: widget.id,
                          manage: true,
                        ),
                      ),
                    ),
              icon: const DishPlateIcon(size: 20),
              label: Text(l.msManage),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: busy ? null : () => pick(true),
              child: Text(l.bizMenus),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : () => pick(false),
              child: Text(l.bizPhotos),
            ),
            for (final id in [
              ...?widget.data['menuIds'],
              ...?widget.data['photoIds'],
            ])
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(height: 200, child: RemoteMediaImage(id)),
              ),
          ],
        ),
      ),
    );
  }
}

class SavedBusinessPlaces extends StatelessWidget {
  const SavedBusinessPlaces({super.key});
  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final uid = store.profileUserId;
    if (uid == null) return const SizedBox.shrink();
    return _SavedRestaurantBookmarks(
      key: ValueKey(uid),
      uid: uid,
      db: store.remotePosts?.db ?? FirebaseFirestore.instance,
    );
  }
}

class _SavedRestaurantBookmarks extends StatefulWidget {
  const _SavedRestaurantBookmarks({
    super.key,
    required this.uid,
    required this.db,
  });
  final String uid;
  final FirebaseFirestore db;

  @override
  State<_SavedRestaurantBookmarks> createState() =>
      _SavedRestaurantBookmarksState();
}

class _SavedRestaurantBookmarksState extends State<_SavedRestaurantBookmarks> {
  static const _page = 30;
  int limit = _page;
  late var stream = _watch();

  Stream<QuerySnapshot<Map<String, dynamic>>> _watch() => widget.db
      .collection('users')
      .doc(widget.uid)
      .collection('savedRestaurants')
      .orderBy('createdAt', descending: true)
      .limit(limit + 1)
      .snapshots();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.collectionsAllSaved,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => openRestaurantCollections(context),
                  icon: const Icon(Icons.folder_outlined),
                  label: Text(l.collectionsTitle),
                ),
              ],
            ),
          ),
          if (snapshot.connectionState == ConnectionState.waiting)
            const InlineLoading(),
          if (snapshot.hasError) ...[
            EmptyState(l.collectionsError, l.collectionsRetryBody),
            TextButton(
              onPressed: () => setState(() => stream = _watch()),
              child: Text(l.retry),
            ),
          ],
          if (snapshot.hasData && snapshot.data!.docs.isEmpty)
            EmptyState(
              l.collectionsNoSaved,
              l.collectionsNoSavedBody,
              icon: Icons.bookmark_outline,
            ),
          for (final d
              in (snapshot.data?.docs ??
                      <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                  .take(limit))
            RestaurantConnectionRow(key: ValueKey(d.id), id: d.id),
          if ((snapshot.data?.docs.length ?? 0) > limit &&
              snapshot.connectionState != ConnectionState.waiting)
            TextButton(
              onPressed: () => setState(() {
                limit += _page;
                stream = _watch();
              }),
              child: Text(l.placesMore),
            ),
        ],
      ),
    );
  }
}

class BusinessDraftDashboard extends StatelessWidget {
  const BusinessDraftDashboard({super.key, required this.uid, this.data});

  final String uid;
  final Map<String, dynamic>? data;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final store = SocialScope.of(context);
    final isClaim = data?['claimRestaurantId'] is String;
    final status = data?['status'] as String?;
    final pending = status == 'pending';
    if (status == 'approved') {
      return Center(child: Text(l.bdRestricted));
    }
    final completion = data == null
        ? 0
        : [
            data?['logoId'] != null,
            data?['coverId'] != null,
            (data?['description']?.toString().trim().length ?? 0) >= 10,
            (data?['address']?.toString().trim().length ?? 0) >= 5,
            (data?['hours']?.toString().trim().isNotEmpty ?? false),
            (data?['menuIds'] as List? ?? []).isNotEmpty,
            (data?['email']?.toString().contains('@') ?? false) &&
                (data?['phone']?.toString().length ?? 0) >= 6,
          ].where((v) => v).length;
    final note = data?['note']?.toString().trim() ?? '';
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 12),
        Text(l.bizDashboard, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 24),
        if (!isClaim && data?['logoId'] != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox.square(
              dimension: 80,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: RemoteMediaImage(data!['logoId']),
              ),
            ),
          ),
        Text(
          data?['name']?.toString() ?? l.bizSetup,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          status == null || status == 'draft'
              ? l.bizDraftStatus
              : businessStatus(context, status),
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 24),
        if (pending) ...[
          Text(isClaim ? l.bizClaimSent : l.bizPendingDescription),
          const VerificationEmailNotice(),
        ],
        if (note.isNotEmpty) Text(note),
        if (!isClaim && !pending) ...[
          Text('${l.bizCompletion} — ${(completion / 7 * 100).round()}%'),
          const SizedBox(height: 10),
          LinearProgressIndicator(value: completion / 7),
          const SizedBox(height: 24),
          Text(l.bizDraftHint),
        ],
        if (!pending &&
            store.accountKind == 'business' &&
            store.profileUserId == uid) ...[
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => const BusinessApplicationScreen(),
              ),
            ),
            icon: const BrandIcon.foreground(Icons.storefront_outlined),
            label: Text(l.bizSetup),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openRestaurantClaim(
              context,
              uid: uid,
              name: store.draft.displayName,
              prior: isClaim ? data : null,
            ),
            icon: const BrandIcon(Icons.add_business_outlined),
            label: Text(l.bizClaimExisting),
          ),
        ],
      ],
    );
  }
}
