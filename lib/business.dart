import 'post_engagement.dart';
import 'verification_email_ui.dart';
import 'app_preferences.dart';
import 'social_connections.dart';
import 'widgets.dart';
import 'public_profile.dart';
import 'relative_time.dart';
import 'social_models.dart';
import 'post_widgets.dart';

import 'package:url_launcher/url_launcher.dart';

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'brand_icons.dart';
import 'social_store.dart';
import 'local_media_client.dart';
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
  const BusinessDashboard({super.key});
  @override
  State<BusinessDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<BusinessDashboard> {
  int days = 7;
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context),
        l = AppLocalizations.of(context),
        uid = s.profileUserId;
    if (uid == null || s.cloudSocial == null) {
      return Center(child: Text(l.bizSetup));
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('restaurants')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(l.bizLoadError));
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final r = snap.data!.data();
        if (r == null) return BusinessDraftDashboard(uid: uid);
        final completion =
            [
              r['logoId'],
              r['coverId'],
              r['description'],
              r['address'],
              r['hours'],
              (r['menuIds'] as List?)?.join(','),
              r['contactComplete'] == true ? 'complete' : '',
            ].where((v) => v != null && v.toString().isNotEmpty).length /
            7;
        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const VerificationEmailNotice(),
            Row(
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: RemoteMediaImage(r['logoId']),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r['name'],
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(businessStatus(context, r['verificationStatus'])),
                      Text(r['location'] ?? ''),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(l.bizGreeting),
            const SizedBox(height: 10),
            Text('${l.bizCompletion} — ${(completion * 100).round()}%'),
            LinearProgressIndicator(value: completion),
            if ([
              'changes_requested',
              'rejected',
              'draft',
            ].contains(r['verificationStatus']))
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BusinessApplicationScreen(),
                  ),
                ),
                child: Text(l.bizReview),
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final d in [7, 30, 90])
                  ChoiceChip(
                    label: Text('$d ${l.bizDays}'),
                    selected: d == days,
                    onSelected: (_) => setState(() => days = d),
                  ),
              ],
            ),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('restaurants')
                  .doc(uid)
                  .collection('dailyMetrics')
                  .where(
                    'day',
                    isGreaterThanOrEqualTo: DateTime.now()
                        .subtract(Duration(days: days - 1))
                        .toUtc()
                        .toIso8601String()
                        .substring(0, 10),
                  )
                  .limit(90)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return Text(l.bizLoadError);
                if (!snapshot.hasData) return const LinearProgressIndicator();
                int total(String key) => snapshot.data!.docs.fold(
                  0,
                  (total, d) => total + ((d.data()[key] as num?)?.toInt() ?? 0),
                );
                final labels = {
                  l.bizViews: total('views'),
                  l.bizSaves: total('saves'),
                  l.bizDirections: total('directions'),
                };
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final e in labels.entries)
                      SizedBox(
                        width: 145,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Text(
                                  '${e.value}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium,
                                ),
                                Text(e.key),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            FutureBuilder<AggregateQuerySnapshot>(
              future: FirebaseFirestore.instance
                  .collection('posts')
                  .where('businessRestaurantId', isEqualTo: uid)
                  .where(
                    'createdAt',
                    isGreaterThanOrEqualTo: Timestamp.fromDate(
                      DateTime.now().subtract(Duration(days: days)),
                    ),
                  )
                  .count()
                  .get(),
              builder: (context, snapshot) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        snapshot.hasError
                            ? '—'
                            : snapshot.data?.count?.toString() ?? '…',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      Text(l.bizTagged),
                    ],
                  ),
                ),
              ),
            ),
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('businessApplications')
                  .doc(uid)
                  .snapshots(),
              builder: (context, snapshot) =>
                  Text(snapshot.data?.data()?['note'] ?? ''),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ConnectionsScreen(
                    uid: uid,
                    following: false,
                    restaurant: true,
                  ),
                ),
              ),
              child: Text('${l.bizFollowers}: ${r['followerCount'] ?? 0}'),
            ),
            ListTile(
              leading: const BrandIcon(Icons.storefront_outlined),
              title: Text(l.bizProfile),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RestaurantBusinessProfile(id: uid),
                ),
              ),
            ),
            ListTile(
              leading: const BrandIcon(Icons.edit_outlined),
              title: Text(l.bizEdit),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditRestaurantScreen(id: uid, data: r),
                ),
              ),
            ),
            Text(l.bizMentions, style: Theme.of(context).textTheme.titleLarge),
            BusinessMentions(id: uid, days: days),
            Text(l.bizTop, style: Theme.of(context).textTheme.titleLarge),
            BusinessMentions(id: uid, days: days, top: true),
            Text(l.bizFeedback, style: Theme.of(context).textTheme.titleLarge),
            BusinessReviews(id: uid),
            ListTile(
              leading: const BrandIcon(Icons.photo_library_outlined),
              title: Text(l.bizPhotos),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BusinessMediaEditor(id: uid, data: r),
                ),
              ),
            ),
          ],
        );
      },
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
      if (saved != null && mounted) {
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
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                preview(logo),
                Text(fields['name']!.text),
                Text(
                  l.bizAlmost,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text(l.bizSubmitted),
                Text(l.bizPending),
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
      body: Form(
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
                  maxLines: ['description', 'evidence', 'hours'].contains(e.key)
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
            Wrap(
              spacing: 10,
              children: [
                if (logo.isNotEmpty) preview(logo),
                if (cover.isNotEmpty) preview(cover),
                for (final m in menus) preview(m),
              ],
            ),
            if (!review) ...[
              OutlinedButton(
                onPressed: busy ? null : () => pick('logo'),
                child: Text(l.bizLogo),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => pick('cover'),
                child: Text(l.bizCover),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => pick('menu'),
                child: Text(l.bizMenus),
              ),
            ],
            if (failure != null)
              Text(
                failure!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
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
            SizedBox(height: MediaQuery.viewInsetsOf(context).bottom + 20),
          ],
        ),
      ),
    );
  }
}

class RestaurantBusinessProfile extends StatefulWidget {
  const RestaurantBusinessProfile({super.key, required this.id});
  final String id;
  @override
  State<RestaurantBusinessProfile> createState() => _RestaurantProfileState();
}

class _RestaurantProfileState extends State<RestaurantBusinessProfile> {
  @override
  void initState() {
    super.initState();
    LocalMediaClient.shared
        .socialRequest('/v1/business/restaurants/${widget.id}/metrics', {
          'kind': 'views',
        })
        .catchError((_) => <String, dynamic>{});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), s = SocialScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.bizProfile)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('restaurants')
            .doc(widget.id)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final r = snapshot.data!.data();
          if (r == null) return Center(child: Text(l.bizNoData));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SizedBox(height: 190, child: RemoteMediaImage(r['coverId'])),
              ListTile(
                leading: SizedBox(
                  width: 48,
                  height: 48,
                  child: RemoteMediaImage(r['logoId']),
                ),
                title: Text(r['name']),
                trailing: r['verificationStatus'] == 'approved'
                    ? const BrandIcon(Icons.verified)
                    : null,
              ),
              Text(r['description']),
              Text(r['category']),
              Text(r['address']),
              Text(r['hours'] ?? ''),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ConnectionsScreen(
                      uid: widget.id,
                      following: false,
                      restaurant: true,
                    ),
                  ),
                ),
                child: Text('${l.bizFollowers}: ${r['followerCount'] ?? 0}'),
              ),
              if (!(r['managerUids'] as List).contains(s.profileUserId))
                OutlinedButton(
                  onPressed: () => s.followCloud(widget.id, restaurant: true),
                  child: Text(
                    s.followedRestaurants.contains(widget.id)
                        ? l.bizUnfollow
                        : l.bizFollow,
                  ),
                ),
              Wrap(
                spacing: 10,
                children: [
                  StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: FirebaseFirestore.instance
                        .collection('users')
                        .doc(s.profileUserId)
                        .collection('savedRestaurants')
                        .doc(widget.id)
                        .snapshots(),
                    builder: (context, snapshot) => OutlinedButton(
                      onPressed: () async {
                        try {
                          await LocalMediaClient.shared.socialRequest(
                            '/v1/business/restaurants/${widget.id}/save',
                            {'selected': snapshot.data?.exists != true},
                            method: 'PUT',
                          );
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l.bizSaveError)),
                            );
                          }
                        }
                      },
                      child: Text(
                        snapshot.data?.exists == true ? l.saved : l.bizSave,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        await LocalMediaClient.shared.socialRequest(
                          '/v1/business/restaurants/${widget.id}/metrics',
                          {'kind': 'directions'},
                        );
                        await launchUrl(
                          Uri.https('maps.apple.com', '/', {'q': r['address']}),
                          mode: LaunchMode.externalApplication,
                        );
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l.bizSaveError)),
                          );
                        }
                      }
                    },
                    child: Text(l.bizDirections),
                  ),
                ],
              ),
              Text(l.bizFeedback),
              BusinessReviews(id: widget.id),
              if (!(r['managerUids'] as List).contains(s.profileUserId))
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => BusinessReviewEditor(id: widget.id),
                    ),
                  ),
                  child: Text(l.bizFeedback),
                ),
              Text(l.bizMentions),
              BusinessMentions(id: widget.id, days: 90),
              Text(l.bizPhotos),
              for (final id in r['photoIds'] ?? [])
                SizedBox(height: 220, child: RemoteMediaImage(id)),
              Text(l.bizMenu),
              for (final id in r['menuIds'] ?? [])
                SizedBox(height: 400, child: RemoteMediaImage(id)),
            ],
          );
        },
      ),
    );
  }
}

class EditRestaurantScreen extends StatefulWidget {
  const EditRestaurantScreen({super.key, required this.id, required this.data});
  final String id;
  final Map<String, dynamic> data;
  @override
  State<EditRestaurantScreen> createState() => _EditRestaurantState();
}

class _EditRestaurantState extends State<EditRestaurantScreen> {
  late final description = TextEditingController(
    text: widget.data['description'],
  );
  late final hours = TextEditingController(text: widget.data['hours']);
  bool busy = false;
  @override
  void dispose() {
    description.dispose();
    hours.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.bizEdit)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(widget.data['name']),
          TextField(
            controller: description,
            maxLines: 5,
            decoration: InputDecoration(labelText: l.bizDescription),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: hours,
            maxLines: 5,
            decoration: InputDecoration(labelText: l.bizHours),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await LocalMediaClient.shared.socialRequest(
                        '/v1/business/restaurants/${widget.id}',
                        {
                          'name': widget.data['name'],
                          'description': description.text,
                          'hours': hours.text,
                        },
                        method: 'PATCH',
                      );
                      if (context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(l.bizSaveError)));
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: Text(l.bizSave),
          ),
        ],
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
                            Text(d.data()['name']),
                            Text(d.data()['applicant']),
                            Text(d.data()['address']),
                            Text(d.data()['email']),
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

class BusinessDirectory extends StatelessWidget {
  const BusinessDirectory({super.key, this.query = ''});
  final String query;
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('restaurants')
            .orderBy('name')
            .limit(30)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(AppLocalizations.of(context).bizLoadError);
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final rows = snapshot.data!.docs.where(
            (d) => d.data()['name'].toString().toLowerCase().contains(
              query.toLowerCase(),
            ),
          );
          return Column(
            children: [
              for (final d in rows)
                ListTile(
                  leading: SizedBox(
                    width: 44,
                    height: 44,
                    child: RemoteMediaImage(d.data()['logoId']),
                  ),
                  title: Text(d.data()['name']),
                  subtitle: Text(d.data()['location']),
                  trailing: d.data()['verificationStatus'] == 'approved'
                      ? const BrandIcon(Icons.verified)
                      : null,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RestaurantBusinessProfile(id: d.id),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class BusinessReviews extends StatelessWidget {
  const BusinessReviews({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('restaurants')
          .doc(id)
          .collection('reviews')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Text(l.bizLoadError);
        if (!snapshot.hasData) return const LinearProgressIndicator();
        if (snapshot.data!.docs.isEmpty) return Text(l.bizNoData);
        return Column(
          children: [
            for (final row in snapshot.data!.docs)
              ListTile(
                leading: UserAvatar(
                  row.id,
                  row.data()['name'],
                  onTap: () => openUserProfile(context, row.id),
                ),
                title: Text(
                  '${row.data()['name']} · ${row.data()['rating']}/5',
                ),
                subtitle: Text(row.data()['text']),
                onTap: () => openUserProfile(context, row.id),
              ),
          ],
        );
      },
    );
  }
}

class BusinessReviewEditor extends StatefulWidget {
  const BusinessReviewEditor({super.key, required this.id});
  final String id;
  @override
  State<BusinessReviewEditor> createState() => _BusinessReviewEditorState();
}

class _BusinessReviewEditorState extends State<BusinessReviewEditor> {
  final text = TextEditingController();
  int rating = 5;
  bool busy = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.bizFeedback)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            children: [
              for (var n = 1; n <= 5; n++)
                IconButton(
                  onPressed: () => setState(() => rating = n),
                  icon: BrandIcon(n <= rating ? Icons.star : Icons.star_border),
                ),
            ],
          ),
          TextField(
            controller: text,
            maxLines: 5,
            maxLength: 2000,
            decoration: InputDecoration(labelText: l.bizFeedback),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (text.text.trim().isEmpty) return;
                    setState(() => busy = true);
                    try {
                      await LocalMediaClient.shared.socialRequest(
                        '/v1/business/restaurants/${widget.id}/reviews',
                        {'rating': rating, 'text': text.text.trim()},
                      );
                      if (context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(l.bizSaveError)));
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: Text(l.bizSave),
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
    final files = await ImagePicker().pickMultiImage(
      limit: 6,
      imageQuality: 85,
    );
    if (files.isEmpty || !mounted) return;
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
        '/v1/business/restaurants/${widget.id}/media',
        {
          'logoId': widget.data['logoId'],
          'coverId': widget.data['coverId'],
          'menuIds': menu ? ids : widget.data['menuIds'] ?? [],
          'photoIds': menu ? widget.data['photoIds'] ?? [] : ids,
        },
        method: 'PUT',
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
    return Scaffold(
      appBar: AppBar(title: Text(l.bizPhotos)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (busy) const LinearProgressIndicator(),
          OutlinedButton(
            onPressed: busy ? null : () => pick(true),
            child: Text(l.bizMenus),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => pick(false),
            child: Text(l.bizPhotos),
          ),
          for (final id in [
            ...?widget.data['menuIds'],
            ...?widget.data['photoIds'],
          ])
            SizedBox(height: 200, child: RemoteMediaImage(id)),
        ],
      ),
    );
  }
}

class BusinessMentions extends StatefulWidget {
  const BusinessMentions({
    super.key,
    required this.id,
    required this.days,
    this.top = false,
  });
  final String id;
  final int days;
  final bool top;
  @override
  State<BusinessMentions> createState() => _BusinessMentionsState();
}

class _BusinessMentionsState extends State<BusinessMentions> {
  String rankingKey = '';
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? ranking;
  @override
  Widget build(BuildContext context) {
    final id = widget.id, days = widget.days, top = widget.top;
    final l = AppLocalizations.of(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('posts')
          .where('businessRestaurantId', isEqualTo: id)
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Text(l.bizLoadError);
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final rows = snapshot.data!.docs
            .where(
              (d) =>
                  (d.data()['createdAt'] as Timestamp?)?.toDate().isAfter(
                    DateTime.now().subtract(Duration(days: days)),
                  ) ??
                  false,
            )
            .toList();
        if (rows.isEmpty) return Text(l.bizNoData);
        Widget content(
          List<QueryDocumentSnapshot<Map<String, dynamic>>> ordered,
        ) => Column(
          children: [
            for (final d in ordered.take(top ? 5 : 20))
              Builder(
                builder: (context) {
                  final p = d.data(), media = p['media'] as List;
                  final post = FoodPost(
                    id: d.id,
                    author: p['authorUid'],
                    authorName: p['authorName'] ?? '',
                    authorHandle: p['authorHandle'] ?? '',
                    caption: p['caption'],
                    category: p['category'],
                    businessRestaurantId: id,
                    restaurantId: p['restaurantId'],
                    createdAt: (p['createdAt'] as Timestamp?)?.toDate(),
                    attachments: media
                        .map(
                          (m) => PostMedia(
                            'local-media:${m['mediaId']}',
                            video: m['mediaType'] == 'video',
                          ),
                        )
                        .toList(),
                  );
                  return ListTile(
                    leading: UserAvatar(
                      post.author,
                      post.authorName,
                      onTap: () => openUserProfile(context, post.author),
                    ),
                    title: Text(post.authorName),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (post.createdAt != null)
                          RelativeTime(post.createdAt!),
                        PostEngagementLine(id: post.id),
                      ],
                    ),
                    trailing: SizedBox(
                      width: 55,
                      height: 55,
                      child: RemoteMediaImage(
                        media.first['mediaId'],
                        thumbnail: true,
                      ),
                    ),
                    onTap: () => openPost(context, post),
                  );
                },
              ),
          ],
        );
        if (!top) return content(rows);
        final key =
            '${rows.map((r) => r.id).join(',')}:$days:${DateTime.now().millisecondsSinceEpoch ~/ 60000}';
        if (key != rankingKey) {
          rankingKey = key;
          ranking = rankMentions(rows);
        }
        return FutureBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
          future: ranking,
          builder: (context, ranked) {
            if (ranked.hasError) return Text(l.bizLoadError);
            if (!ranked.hasData) return const LinearProgressIndicator();
            return content(ranked.data!);
          },
        );
      },
    );
  }
}

class SavedBusinessPlaces extends StatelessWidget {
  const SavedBusinessPlaces({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = SocialScope.of(context).profileUserId;
    if (uid == null) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('savedRestaurants')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots(),
      builder: (context, snapshot) => Column(
        children: [
          for (final d
              in snapshot.data?.docs ??
                  <QueryDocumentSnapshot<Map<String, dynamic>>>[])
            FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance
                  .collection('restaurants')
                  .doc(d.id)
                  .get(),
              builder: (context, r) {
                final data = r.data?.data();
                if (data == null) return const SizedBox.shrink();
                return ListTile(
                  title: Text(data['name']),
                  leading: SizedBox(
                    width: 44,
                    height: 44,
                    child: RemoteMediaImage(data['logoId']),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RestaurantBusinessProfile(id: d.id),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class BusinessDraftDashboard extends StatelessWidget {
  const BusinessDraftDashboard({super.key, required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('businessApplications')
          .doc(uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text(l.bizLoadError));
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data!.data();
        final completion = data == null
            ? 0
            : [
                data['logoId'] != null,
                data['coverId'] != null,
                (data['description']?.toString().trim().length ?? 0) >= 10,
                (data['address']?.toString().trim().length ?? 0) >= 5,
                (data['hours']?.toString().trim().isNotEmpty ?? false),
                (data['menuIds'] as List? ?? []).isNotEmpty,
                (data['email']?.toString().contains('@') ?? false) &&
                    (data['phone']?.toString().length ?? 0) >= 6,
              ].where((v) => v).length;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 12),
            Text(
              l.bizDashboard,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            if (data?['logoId'] != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: RemoteMediaImage(data!['logoId']),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              data?['name']?.toString() ?? l.bizSetup,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              l.bizDraftStatus,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 24),
            Text('${l.bizCompletion} — ${(completion / 7 * 100).round()}%'),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: completion / 7),
            const SizedBox(height: 24),
            Text(l.bizDraftHint),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const BusinessApplicationScreen(),
                ),
              ),
              icon: const BrandIcon(Icons.storefront_outlined),
              label: Text(l.bizSetup),
            ),
          ],
        );
      },
    );
  }
}
