import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'option_labels.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'composer.dart';
import 'data.dart';
import 'profile_draft.dart';
import 'permissions_intro.dart';
import 'social_store.dart';
import 'widgets.dart';

const _display = TextStyle(
  fontFamily: 'Georgia',
  fontSize: 34,
  height: 1.08,
  letterSpacing: -1.2,
  color: teal,
);

class ProfileSetupFlow extends StatefulWidget {
  const ProfileSetupFlow({
    super.key,
    required this.onEnterApp,
    required this.onLeave,
  });
  final Future<bool> Function(int tab) onEnterApp;
  final Future<void> Function() onLeave;
  @override
  State<ProfileSetupFlow> createState() => _ProfileSetupFlowState();
}

class _ProfileSetupFlowState extends State<ProfileSetupFlow>
    with WidgetsBindingObserver {
  final extra = <TextEditingController>[];
  late final TextEditingController displayName,
      handle,
      email,
      bio,
      dietNote,
      city,
      neighborhoods,
      nextSpot,
      website,
      socialLink,
      publicEmail,
      businessName,
      businessHandle,
      businessBio,
      businessTypeDetail,
      cuisineType,
      signatureDish,
      street,
      area,
      businessCity,
      highlights,
      ownerNote,
      reservationLink,
      businessWebsite,
      phone,
      businessEmail,
      eventsContact,
      businessSocial;
  late final Map<String, TextEditingController> hours;
  late ProfileDraft draft;
  int step = 0;
  String pendingKind = '';
  String? formError, handleNote, businessHandleNote;
  bool busy = false, handleFree = false, businessHandleFree = false;
  Timer? handleTimer;

  TextEditingController field(String value) {
    final controller = TextEditingController(text: value);
    extra.add(controller);
    return controller;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  bool ready = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    draft = SocialScope.of(context).draft;
    displayName = field(draft.displayName);
    handle = field(draft.handle);
    email = field(draft.email);
    bio = field(draft.bio);
    dietNote = field(draft.dietNote);
    city = field(draft.city);
    neighborhoods = field(draft.neighborhoods);
    nextSpot = field(draft.nextSpot);
    website = field(draft.website);
    socialLink = field(draft.socialLink);
    publicEmail = field(draft.publicEmail);
    businessName = field(draft.businessName);
    businessHandle = field(draft.businessHandle);
    businessBio = field(draft.businessBio);
    businessTypeDetail = field(draft.businessTypeDetail);
    cuisineType = field(draft.cuisineType);
    signatureDish = field(draft.signatureDish);
    street = field(draft.street);
    area = field(draft.area);
    businessCity = field(draft.businessCity);
    highlights = field(draft.highlights);
    ownerNote = field(draft.ownerNote);
    reservationLink = field(draft.reservationLink);
    businessWebsite = field(draft.businessWebsite);
    phone = field(draft.phone);
    businessEmail = field(draft.businessEmail);
    eventsContact = field(draft.eventsContact);
    businessSocial = field(draft.businessSocial);
    hours = {for (final day in weekDays) day: field(draft.hours[day] ?? '')};
    pendingKind = draft.kind;
    final oldSteps = [
      'basics',
      'flavor',
      if (draft.kind == 'business') ...[
        'spot',
        'cooking',
        'find',
        'story',
        'door',
      ] else ...[
        'identity',
        'taste',
        'critic',
        'map',
        'connected',
      ],
      'welcome',
    ];
    var restored = draft.flowVersion < 2
        ? oldSteps[draft.step.clamp(0, oldSteps.length - 1)]
        : draft.stage;
    if (restored == 'identity') restored = 'taste';
    if (restored == 'welcome' && !draft.permissionsReviewed) {
      restored = 'permissions';
    }
    draft.flowVersion = 2;
    step = steps.indexOf(restored).clamp(0, steps.length - 1);
    if (pendingKind.isEmpty && step > 1) step = 1;
    ready = true;
    if (handle.text.isNotEmpty) checkHandle(handle.text);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    handleTimer?.cancel();
    for (final controller in extra) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted) {
      flush();
      SocialScope.of(context).saveDraft();
    }
  }

  List<String> get steps {
    final kind = step >= 2 ? draft.kind : pendingKind;
    final rest = kind == 'business'
        ? ['spot', 'cooking', 'find', 'story', 'door']
        : ['taste', 'critic', 'map', 'connected'];
    return ['basics', 'flavor', ...rest, 'permissions', 'welcome'];
  }

  String get stepId => steps[step.clamp(0, steps.length - 1)];
  bool get canSkip =>
      stepId != 'basics' &&
      stepId != 'flavor' &&
      stepId != 'spot' &&
      stepId != 'permissions' &&
      stepId != 'welcome';

  void flush() {
    draft
      ..displayName = displayName.text.trim()
      ..handle = handle.text.trim()
      ..email = draft.provider == 'google' || draft.provider == 'apple'
          ? draft.email
          : email.text.trim()
      ..bio = bio.text.trim()
      ..dietNote = dietNote.text.trim()
      ..city = city.text.trim()
      ..neighborhoods = neighborhoods.text.trim()
      ..nextSpot = nextSpot.text.trim()
      ..website = website.text.trim()
      ..socialLink = socialLink.text.trim()
      ..publicEmail = publicEmail.text.trim()
      ..businessName = businessName.text.trim()
      ..businessHandle = businessHandle.text.trim()
      ..businessBio = businessBio.text.trim()
      ..businessTypeDetail = businessTypeDetail.text.trim()
      ..cuisineType = cuisineType.text.trim()
      ..signatureDish = signatureDish.text.trim()
      ..street = street.text.trim()
      ..area = area.text.trim()
      ..businessCity = businessCity.text.trim()
      ..highlights = highlights.text.trim()
      ..ownerNote = ownerNote.text.trim()
      ..reservationLink = reservationLink.text.trim()
      ..businessWebsite = businessWebsite.text.trim()
      ..phone = phone.text.trim()
      ..businessEmail = businessEmail.text.trim()
      ..eventsContact = eventsContact.text.trim()
      ..businessSocial = businessSocial.text.trim()
      ..step = step
      ..stage = stepId
      ..flowVersion = 2;
    draft.hours = {
      for (final entry in hours.entries)
        if (entry.value.text.trim().isNotEmpty)
          entry.key: entry.value.text.trim(),
    };
  }

  void checkHandle(String value, {bool business = false}) {
    handleTimer?.cancel();
    final trimmed = value.trim();
    void apply({required bool free, String? note}) {
      if (!mounted) return;
      setState(() {
        if (business) {
          businessHandleFree = free;
          businessHandleNote = note;
        } else {
          handleFree = free;
          handleNote = note;
        }
      });
    }

    if (trimmed.isEmpty) {
      apply(free: false, note: null);
      return;
    }
    handleTimer = Timer(const Duration(milliseconds: 280), () async {
      if (!mounted) return;
      if (!handlePattern.hasMatch(trimmed)) {
        apply(free: false, note: AppLocalizations.of(context).setupHandleHint);
        return;
      }
      final other = (business ? handle : businessHandle).text.trim();
      final clashes =
          other.isNotEmpty && other.toLowerCase() == trimmed.toLowerCase();
      final store = SocialScope.of(context);
      var taken = clashes || store.handleTaken(trimmed);
      final directory = store.directory;
      if (!taken && directory != null) {
        try {
          taken = !await directory.isHandleAvailable(trimmed);
        } catch (_) {
          taken = store.handleTaken(trimmed);
        }
      }
      if (!mounted) return;
      apply(
        free: !taken,
        note: taken
            ? clashes
                  ? AppLocalizations.of(context).setupHandleClash
                  : AppLocalizations.of(context).setupHandleTaken(trimmed)
            : AppLocalizations.of(context).setupHandleFree(trimmed),
      );
    });
  }

  String? usernameClash(String username, String other) {
    if (other.isEmpty) return null;
    if (username.toLowerCase() != other.toLowerCase()) return null;
    return AppLocalizations.of(context).setupHandleClash;
  }

  String? validate() {
    switch (stepId) {
      case 'basics':
        if (displayName.text.trim().length < 2) {
          return AppLocalizations.of(context).option56;
        }
        final username = handle.text.trim();
        if (!handlePattern.hasMatch(username)) {
          return AppLocalizations.of(context).option57;
        }
        if (SocialScope.of(context).handleTaken(username)) {
          return AppLocalizations.of(context).setupHandleTakenIdeas(username);
        }
        final clash = usernameClash(username, businessHandle.text.trim());
        if (clash != null) return clash;
        if (draft.provider == 'phone' &&
            email.text.trim().isNotEmpty &&
            !_emailOk(email.text)) {
          return AppLocalizations.of(context).option58;
        }
        return null;
      case 'flavor':
        if (pendingKind != 'reviewer' && pendingKind != 'business') {
          return AppLocalizations.of(context).option59;
        }
        return null;
      case 'spot':
        if (businessName.text.trim().length < 2) {
          return AppLocalizations.of(context).option60;
        }
        final username = businessHandle.text.trim().isEmpty
            ? (suggestHandles(
                    businessName.text,
                    taken: (value) {
                      return SocialScope.of(context).handleTaken(value);
                    },
                  ).firstOrNull ??
                  '')
            : businessHandle.text.trim();
        if (businessHandle.text.trim().isEmpty && username.isNotEmpty) {
          businessHandle.text = username;
        }
        if (!handlePattern.hasMatch(businessHandle.text.trim())) {
          return AppLocalizations.of(context).option61;
        }
        if (SocialScope.of(context).handleTaken(businessHandle.text.trim())) {
          return AppLocalizations.of(context)
              .setupHandleTaken(businessHandle.text.trim());
        }
        final clash = usernameClash(
          businessHandle.text.trim(),
          handle.text.trim(),
        );
        if (clash != null) return clash;
        return null;
      default:
        return null;
    }
  }

  Future<void> persistStep() async {
    flush();
    await SocialScope.of(context).saveDraft();
  }

  Future<void> next() async {
    if (busy) return;
    final error = validate();
    if (error != null) {
      setState(() => formError = error);
      return;
    }
    if (stepId == 'flavor') draft.kind = pendingKind;
    if (stepId == 'permissions') return;
    if (stepId == 'welcome') {
      if (!draft.permissionsReviewed) return;
      setState(() {
        busy = true;
        formError = null;
      });
      flush();
      final tab = draft.kind == 'business' ? 1 : 0;
      final saved = await widget.onEnterApp(tab);
      if (!mounted) return;
      final store = SocialScope.of(context);
      setState(() {
        busy = false;
        formError = saved
            ? null
            : (store.error ?? AppLocalizations.of(context).setupSaveFailure);
      });
      return;
    }
    setState(() {
      formError = null;
      step += 1;
    });
    await persistStep();
  }

  Future<void> completePermissions() async {
    if (busy) return;
    setState(() => busy = true);
    final store = SocialScope.of(context);
    draft.permissionsReviewed = true;
    step += 1;
    flush();
    final saved = await store.saveDraft();
    if (!mounted) return;
    if (!saved) {
      step -= 1;
      draft.permissionsReviewed = false;
      flush();
      await store.persist();
    }
    setState(() => busy = false);
    if (!saved) throw StateError('permissions progress not saved');
  }

  Future<void> skip() async {
    if (!canSkip || busy) return;
    setState(() {
      formError = null;
      step += 1;
    });
    await persistStep();
  }

  Future<void> back() async {
    flush();
    if (step == 0) {
      await persistStep();
      await widget.onLeave();
      return;
    }
    setState(() {
      formError = null;
      step -= 1;
    });
    await persistStep();
  }

  Future<void> pickPhoto(void Function(String path) apply) async {
    setState(() => busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (file != null) {
        final path = await keepMedia(file);
        if (mounted) apply(path);
      }
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).completion17);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickGallery() async {
    setState(() => busy = true);
    try {
      final files = await ImagePicker().pickMultiImage(
        maxWidth: 1400,
        imageQuality: 85,
      );
      if (files.isEmpty || !mounted) return;
      final paths = <String>[];
      for (final file in files.take(4 - draft.photos.length)) {
        paths.add(await keepMedia(file));
      }
      if (mounted) {
        setState(
          () => draft.photos = [...draft.photos, ...paths].take(4).toList(),
        );
      }
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).completion17);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Scaffold(body: SizedBox.expand());
    final store = SocialScope.of(context);
    final welcome = stepId == 'welcome';
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        key: const ValueKey('setup-back'),
                        tooltip: step == 0
                            ? MaterialLocalizations.of(context)
                                  .closeButtonTooltip
                            : MaterialLocalizations.of(context)
                                  .backButtonTooltip,
                        onPressed: busy ? null : back,
                        icon: BrandIcon(
                          step == 0 ? Icons.close : Icons.arrow_back,
                        ),
                      ),
                      Expanded(
                        child: welcome
                            ? const SizedBox.shrink()
                            : stepId == 'permissions'
                            ? const Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: BrandLogo(width: 132),
                              )
                            : _Progress(index: step, count: steps.length),
                      ),
                      if (canSkip)
                        TextButton(
                          key: const ValueKey('setup-skip'),
                          onPressed: busy ? null : skip,
                          child: Text(AppLocalizations.of(context).skip),
                        )
                      else
                        const SizedBox(width: 64),
                    ],
                  ),
                ),
                if (store.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 0, 26, 8),
                    child: Text(
                      store.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.tertiary,
                        height: 1.4,
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    key: ValueKey(stepId),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.manual,
                    padding: const EdgeInsets.fromLTRB(26, 8, 26, 16),
                    children: [_page()],
                  ),
                ),
                if (stepId != 'permissions')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 4, 26, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (formError != null) ...[
                          Text(
                            formError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.tertiary,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        FilledButton(
                          key: const ValueKey('setup-next'),
                          onPressed: busy ? null : next,
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(switch (stepId) {
                                        'basics' => AppLocalizations.of(
                                          context,
                                        ).completion83,
                                        'welcome'
                                            when draft.kind == 'business' =>
                                          AppLocalizations.of(context)
                                              .completion84,
                                        'welcome' => AppLocalizations.of(
                                          context,
                                        ).completion85,
                                        _ => AppLocalizations.of(
                                          context,
                                        ).continueButton,
                                      }, overflow: TextOverflow.ellipsis),
                                    ),
                                    const SizedBox(width: 10),
                                    const BrandIcon(
                                      Icons.arrow_forward,
                                      size: 18,
                                    ),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _page() {
    return switch (stepId) {
      'basics' => _basics(),
      'flavor' => _flavor(),
      'taste' => _taste(),
      'critic' => _critic(),
      'map' => _map(),
      'connected' => _connected(),
      'spot' => _spot(),
      'cooking' => _cooking(),
      'find' => _find(),
      'story' => _story(),
      'door' => _door(),
      'permissions' => PermissionsIntro(
        embedded: true,
        onFinished: completePermissions,
      ),
      _ => _welcome(),
    };
  }

  Widget _basics() {
    final ideas = suggestHandles(
      displayName.text,
      taken: (value) {
        return SocialScope.of(context).handleTaken(value);
      },
    ).where((item) => item != handle.text.trim()).take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion50,
          AppLocalizations.of(context).completion51,
        ),
        const SizedBox(height: 22),
        _Plate(
          name: displayName.text,
          handle: handle.text,
          bio: bio.text,
          photo: _PhotoButton(
            label: AppLocalizations.of(context).setupProfilePhoto,
            name: displayName.text,
            photo: draft.avatar,
            onTap: busy
                ? null
                : () =>
                      pickPhoto((path) => setState(() => draft.avatar = path)),
          ),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: displayName,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          keyboardType: TextInputType.name,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui27,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: handle,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).username,
            prefixText: '@',
          ),
          onChanged: checkHandle,
        ),
        if (handleNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              handleNote!,
              style: TextStyle(
                color: handleFree
                    ? Theme.of(context).colorScheme.secondary
                    : Theme.of(context).colorScheme.tertiary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        if (ideas.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final idea in ideas)
                ActionChip(
                  label: Text('@$idea'),
                  onPressed: () {
                    handle.text = idea;
                    checkHandle(idea);
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        _EmailField(draft: draft, email: email),
        const SizedBox(height: 14),
        TextField(
          controller: bio,
          minLines: 2,
          maxLines: 4,
          maxLength: 160,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui72,
            hintText: AppLocalizations.of(context).static3,
          ),
        ),
      ],
    );
  }

  Widget _flavor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion52,
          AppLocalizations.of(context).completion53,
        ),
        const SizedBox(height: 18),
        FlavorCard(
          key: const ValueKey('kind-reviewer'),
          selected: pendingKind == 'reviewer',
          image: 'assets/food/burger.jpg',
          kicker: AppLocalizations.of(context).completion77,
          title: AppLocalizations.of(context).completion79,
          body: AppLocalizations.of(context).completion81,
          onTap: () => setState(() {
            pendingKind = 'reviewer';
            formError = null;
          }),
        ),
        const SizedBox(height: 12),
        FlavorCard(
          key: const ValueKey('kind-business'),
          selected: pendingKind == 'business',
          image: 'assets/food/restaurant_golden_crumb.jpg',
          kicker: AppLocalizations.of(context).completion78,
          title: AppLocalizations.of(context).completion80,
          body: AppLocalizations.of(context).completion82,
          onTap: () => setState(() {
            pendingKind = 'business';
            formError = null;
          }),
        ),
      ],
    );
  }

  Widget _taste() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion56,
          AppLocalizations.of(context).completion57,
        ),
        const SizedBox(height: 8),
        _Label(AppLocalizations.of(context).completion74),
        ChoiceChips(
          options: cuisineChoices,
          selected: draft.cuisines,
          onToggle: (value) =>
              setState(() => toggleChoice(draft.cuisines, value)),
        ),
        _Label(AppLocalizations.of(context).completion75),
        ChoiceChips(
          options: dietChoices,
          selected: draft.diets,
          onToggle: (value) => setState(
            () =>
                toggleChoice(draft.diets, value, exclusive: 'Everything Goes!'),
          ),
        ),
        if (draft.diets.contains('Other')) ...[
          const SizedBox(height: 10),
          TextField(
            controller: dietNote,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).ui85,
            ),
          ),
        ],
        _Label(AppLocalizations.of(context).completion76),
        PriceBands(
          selected: draft.priceBand,
          onSelect: (value) => setState(() => draft.priceBand = value),
        ),
      ],
    );
  }

  Widget _critic() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion58,
          AppLocalizations.of(context).completion59,
        ),
        _Label(AppLocalizations.of(context).setupRating),
        _SelectRow(
          selected: true,
          title: AppLocalizations.of(context).setupStars,
          body: AppLocalizations.of(context).setupStarsHint,
          onTap: () => setState(() => draft.ratingStyle = 'stars'),
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: .5,
          child: _SelectRow(
            selected: false,
            title: AppLocalizations.of(context).setupTen,
            body: AppLocalizations.of(context).setupTenHint,
            onTap: null,
          ),
        ),
        _Label(AppLocalizations.of(context).setupMatters),
        ChoiceChips(
          options: matterChoices,
          selected: draft.matters,
          onToggle: (value) =>
              setState(() => toggleChoice(draft.matters, value)),
        ),
        _Label(AppLocalizations.of(context).setupPersonality),
        for (final item in personalityChoices) ...[
          _SelectRow(
            selected: draft.personality == item.$1,
            title: item.$1,
            body: item.$2,
            onTap: () => setState(() => draft.personality = item.$1),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _map() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion60,
          AppLocalizations.of(context).completion61,
        ),
        _PlaceField(
          label: AppLocalizations.of(context).setupCity,
          controller: city,
          replace: true,
        ),
        const SizedBox(height: 12),
        _PlaceField(
          label: AppLocalizations.of(context).setupNeighborhoods,
          controller: neighborhoods,
          replace: false,
        ),
        const SizedBox(height: 12),
        _PlaceField(
          label: AppLocalizations.of(context).setupDestination,
          controller: nextSpot,
          replace: true,
        ),
      ],
    );
  }

  Widget _connected() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion62,
          AppLocalizations.of(context).completion63,
        ),
        TextField(
          controller: website,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui90,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: socialLink,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui36,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: publicEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui60,
            helperText: AppLocalizations.of(context).setupPublicEmailHint,
          ),
        ),
      ],
    );
  }

  Widget _spot() {
    final ideas = suggestHandles(
      businessName.text,
      taken: (value) => SocialScope.of(context).handleTaken(value),
    ).where((item) => item != businessHandle.text.trim()).take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion64,
          AppLocalizations.of(context).completion65,
        ),
        const SizedBox(height: 16),
        Center(
          child: _PhotoButton(
            label: AppLocalizations.of(context).setupBusinessLogo,
            name: businessName.text.isEmpty
                ? displayName.text
                : businessName.text,
            photo: draft.logo,
            onTap: busy
                ? null
                : () => pickPhoto((path) => setState(() => draft.logo = path)),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: businessName,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui50,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: businessHandle,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui8,
            prefixText: '@',
          ),
          onChanged: (value) => checkHandle(value, business: true),
        ),
        if (businessHandleNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              businessHandleNote!,
              style: TextStyle(
                color: businessHandleFree
                    ? Theme.of(context).colorScheme.secondary
                    : Theme.of(context).colorScheme.tertiary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        if (ideas.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final idea in ideas)
                ActionChip(
                  label: Text('@$idea'),
                  onPressed: () => setState(() => businessHandle.text = idea),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: businessBio,
          minLines: 2,
          maxLines: 3,
          maxLength: 160,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui80,
            hintText: AppLocalizations.of(context).static2,
          ),
        ),
        _Label(AppLocalizations.of(context).remaining5),
        ChoiceChips(
          options: businessTypes,
          selected: [draft.businessType],
          onToggle: (value) => setState(() => draft.businessType = value),
        ),
        if (draft.businessType == 'Other') ...[
          const SizedBox(height: 10),
          TextField(
            controller: businessTypeDetail,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).ui92,
            ),
          ),
        ],
        _Label(AppLocalizations.of(context).setupCuisine),
        ChoiceChips(
          options: cuisineChoices,
          selected: draft.cuisineType.isEmpty ? [] : [draft.cuisineType],
          onToggle: (value) => setState(() => draft.cuisineType = value),
        ),
      ],
    );
  }

  Widget _cooking() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion66,
          AppLocalizations.of(context).completion67,
        ),
        TextField(
          controller: signatureDish,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui75,
          ),
        ),
        _Label(AppLocalizations.of(context).setupDiet),
        ChoiceChips(
          options: dietChoices,
          selected: draft.dietaryOptions,
          onToggle: (value) => setState(
            () => toggleChoice(
              draft.dietaryOptions,
              value,
              exclusive: 'Everything Goes!',
            ),
          ),
        ),
        _Label(AppLocalizations.of(context).option19),
        ChoiceChips(
          options: vibeChoices,
          selected: draft.vibes,
          onToggle: (value) => setState(() => toggleChoice(draft.vibes, value)),
        ),
      ],
    );
  }

  Widget _find() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion68,
          AppLocalizations.of(context).completion69,
        ),
        TextField(
          controller: street,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui78,
          ),
        ),
        const SizedBox(height: 12),
        _PlaceField(
          label: AppLocalizations.of(context).setupNeighborhood,
          controller: area,
          replace: true,
        ),
        const SizedBox(height: 12),
        _PlaceField(label: 'City', controller: businessCity, replace: true),
        _Label(AppLocalizations.of(context).option75),
        for (final day in weekDays) ...[
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  day,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: hours[day],
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    hintText: AppLocalizations.of(context).static0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        _Label(AppLocalizations.of(context).setupService),
        ChoiceChips(
          options: serviceChoices,
          selected: draft.services,
          onToggle: (value) =>
              setState(() => toggleChoice(draft.services, value)),
        ),
      ],
    );
  }

  Widget _story() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion70,
          AppLocalizations.of(context).completion71,
        ),
        TextField(
          controller: highlights,
          minLines: 2,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui35,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: ownerNote,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui55,
          ),
        ),
        const SizedBox(height: 16),
        _CoverPhoto(
          photo: draft.coverPhoto,
          onTap: busy
              ? null
              : () => pickPhoto(
                  (path) => setState(() => draft.coverPhoto = path),
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 72,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final photo in draft.photos)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: FoodImage(photo),
                    ),
                  ),
                ),
              if (draft.photos.length < 4)
                OutlinedButton(
                  onPressed: busy ? null : pickGallery,
                  child: Text(AppLocalizations.of(context).ui3),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _door() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(
          AppLocalizations.of(context).completion72,
          AppLocalizations.of(context).completion73,
        ),
        TextField(
          controller: reservationLink,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui62,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: businessWebsite,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui51,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui7,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: businessEmail,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui59,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: eventsContact,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui12,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: businessSocial,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).ui76,
          ),
        ),
      ],
    );
  }

  Widget _welcome() {
    final business = draft.kind == 'business';
    return Column(
      children: [
        const SizedBox(height: 12),
        _WelcomeMark(
          image: business
              ? 'assets/food/restaurant_pasta_lab.jpg'
              : 'assets/food/dessert.jpg',
        ),
        const SizedBox(height: 28),
        Text(
          AppLocalizations.of(context).onboardingAllSet,
          textAlign: TextAlign.center,
          style: _display.copyWith(
            fontSize: 32,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          business
              ? AppLocalizations.of(context).setupOwnerWelcome
              : AppLocalizations.of(context).setupReviewerWelcome,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 16,
            height: 1.45,
          ),
        ),
        if (business) ...[
          const SizedBox(height: 18),
          Text(
            AppLocalizations.of(context).completion47,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.subtitle);
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        key: const ValueKey('setup-title'),
        style: _display.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
      const SizedBox(height: 10),
      Text(
        subtitle,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 15,
          height: 1.45,
        ),
      ),
    ],
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
    ),
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.index, required this.count});
  final int index, count;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Step ${index + 1} of $count',
      child: Row(
        children: [
          for (var i = 0; i < count; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: AnimatedContainer(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= index
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.primary
                              .withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Plate extends StatelessWidget {
  const _Plate({
    required this.name,
    required this.handle,
    required this.bio,
    required this.photo,
  });
  final String name, handle, bio;
  final Widget photo;
  @override
  Widget build(BuildContext context) {
    final shownName = name.trim().isEmpty ? 'Your name' : name.trim();
    final shownHandle = handle.trim().isEmpty
        ? '@username'
        : '@${handle.trim()}';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
        child: Row(
          children: [
            photo,
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shownName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 22,
                      height: 1.1,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    shownHandle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.tertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (bio.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      bio.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.3,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({
    required this.label,
    required this.name,
    required this.photo,
    required this.onTap,
  });
  final String label, name, photo;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 112,
        height: 112,
        child: Stack(
          alignment: Alignment.center,
          children: [
            name.trim().isEmpty && photo.isEmpty
                ? Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.primary,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.onPrimary,
                        width: 3,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Text('🍽️', style: TextStyle(fontSize: 36)),
                  )
                : Avatar(
                    name.trim().isEmpty ? 'Foodie' : name,
                    photo: photo,
                    size: 104,
                  ),
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.onPrimary,
                    width: 2,
                  ),
                ),
                child: BrandIcon(
                  Icons.photo_camera_outlined,
                  color: Theme.of(context).colorScheme.onPrimary,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmailField extends StatelessWidget {
  const _EmailField({required this.draft, required this.email});
  final ProfileDraft draft;
  final TextEditingController email;
  @override
  Widget build(BuildContext context) {
    final provider = draft.provider;
    if (provider == 'google' || provider == 'apple') {
      final label = provider == 'apple' ? 'Apple' : 'Google';
      final shared = draft.email.trim();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                BrandIcon(
                  Icons.lock_outline,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    shared.isEmpty ? 'No email shared' : shared,
                    style: TextStyle(
                      color: shared.isEmpty
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            shared.isEmpty
                ? '$label didn\'t share an email. You can add a public contact later.'
                : 'Connected to your $label account 🔒',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      );
    }
    final locked = provider == 'email' && draft.email.isNotEmpty;
    return TextField(
      controller: email,
      readOnly: locked,
      keyboardType: TextInputType.emailAddress,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context).email,
        suffixIcon: locked ? const BrandIcon(Icons.lock_outline) : null,
        helperText: locked
            ? 'This email signs you in. Changing it needs verification, which isn\'t available yet.'
            : 'Optional, and never shown as your public contact.',
      ),
    );
  }
}

class FlavorCard extends StatefulWidget {
  const FlavorCard({
    super.key,
    required this.selected,
    required this.image,
    required this.kicker,
    required this.title,
    required this.body,
    required this.onTap,
  });
  final bool selected;
  final String image, kicker, title, body;
  final VoidCallback onTap;
  @override
  State<FlavorCard> createState() => _FlavorCardState();
}

class _FlavorCardState extends State<FlavorCard> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.title,
      child: GestureDetector(
        onTapDown: (_) => setState(() => pressed = true),
        onTapCancel: () => setState(() => pressed = false),
        onTapUp: (_) => setState(() => pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: pressed && !reduce ? .98 : 1,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: widget.selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.primary
                          .withValues(alpha: .1),
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: Stack(
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        width: 84,
                        height: 108,
                        child: FoodImage(widget.image),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 6, 28, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.kicker,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.tertiary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              optionLabel(context, widget.title),
                              style: TextStyle(
                                fontFamily: 'Georgia',
                                fontSize: 22,
                                height: 1.12,
                                letterSpacing: -.5,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              optionLabel(context, widget.body),
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                height: 1.35,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: AnimatedScale(
                    scale: widget.selected ? 1 : .6,
                    duration: reduce
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: AnimatedOpacity(
                      opacity: widget.selected ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: BrandIcon(
                        Icons.check_circle,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ChoiceChips extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onToggle,
  });
  final List<String> options, selected;
  final ValueChanged<String> onToggle;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          Semantics(
            button: true,
            selected: selected.contains(option),
            label: option,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => onToggle(option),
                child: AnimatedContainer(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected.contains(option)
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    optionLabel(context, option),
                    style: TextStyle(
                      color: selected.contains(option)
                          ? Theme.of(context).colorScheme.surface
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class PriceBands extends StatelessWidget {
  const PriceBands({super.key, required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > 420;
        final tiles = [
          for (final band in priceBands)
            Semantics(
              button: true,
              selected: selected == band.$1,
              label: '${band.$2} ${band.$3}',
              child: Material(
                color: selected == band.$1
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onSelect(band.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    child: Column(
                      children: [
                        Text(
                          band.$2,
                          style: TextStyle(
                            color: selected == band.$1
                                ? Theme.of(context).colorScheme.surface
                                : Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          optionLabel(context, band.$3),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected == band.$1
                                ? Theme.of(context).colorScheme.surface
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ];
        if (wide) {
          return Row(
            children: [
              for (final tile in tiles)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: tile,
                  ),
                ),
            ],
          );
        }
        return GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.1,
          children: tiles,
        );
      },
    );
  }
}

class _SelectRow extends StatelessWidget {
  const _SelectRow({
    required this.selected,
    required this.title,
    required this.body,
    required this.onTap,
  });
  final bool selected;
  final String title, body;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    selected: selected,
    label: title,
    child: Material(
      color: selected
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                BrandIcon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PlaceField extends StatefulWidget {
  const _PlaceField({
    required this.label,
    required this.controller,
    required this.replace,
  });
  final String label;
  final TextEditingController controller;
  final bool replace;
  @override
  State<_PlaceField> createState() => _PlaceFieldState();
}

class _PlaceFieldState extends State<_PlaceField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.controller.text.trim().toLowerCase();
    final matches = query.length < 2
        ? const <String>[]
        : placeSuggestions
              .where((place) => place.toLowerCase().contains(query))
              .take(4)
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.controller,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: optionLabel(context, widget.label),
          ),
        ),
        if (matches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final place in matches)
                  ActionChip(
                    label: Text(place),
                    onPressed: () {
                      if (widget.replace ||
                          widget.controller.text.trim().isEmpty) {
                        widget.controller.text = place;
                      } else if (!widget.controller.text.contains(place)) {
                        widget.controller.text =
                            '${widget.controller.text.trim()}, $place';
                      }
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CoverPhoto extends StatelessWidget {
  const _CoverPhoto({required this.photo, required this.onTap});
  final String photo;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Business cover photo',
    child: GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 150,
          width: double.infinity,
          child: photo.isEmpty
              ? ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BrandIcon(
                        Icons.landscape_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      SizedBox(height: 6),
                      Text(
                        AppLocalizations.of(context).completion4,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : FoodImage(photo),
        ),
      ),
    ),
  );
}

class _WelcomeMark extends StatelessWidget {
  const _WelcomeMark({required this.image});
  final String image;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : .9, end: 1),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: ((value - .9) / .1).clamp(0, 1),
        child: Transform.scale(scale: value, child: child),
      ),
      child: Container(
        width: 168,
        height: 168,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.tertiary,
            width: 3,
          ),
        ),
        child: ClipOval(child: FoodImage(image)),
      ),
    );
  }
}

bool _emailOk(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

class ProfilePreferencesScreen extends StatefulWidget {
  const ProfilePreferencesScreen({super.key});
  @override
  State<ProfilePreferencesScreen> createState() =>
      _ProfilePreferencesScreenState();
}

class _ProfilePreferencesScreenState extends State<ProfilePreferencesScreen> {
  bool ready = false, busy = false;
  late ProfileDraft draft;
  late final TextEditingController note = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    draft = SocialScope.of(context).draft;
    note.text = draft.dietNote;
    ready = true;
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    draft.dietNote = note.text.trim();
    await SocialScope.of(context).saveProfileDetails();
    if (!mounted) return;
    setState(() => busy = false);
    if (SocialScope.of(context).error != null) {
      notice(context, AppLocalizations.of(context).completion9);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final business = SocialScope.of(context).accountKind == 'business';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          business
              ? AppLocalizations.of(context).remaining0
              : AppLocalizations.of(context).remaining1,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          if (!business) ...[
            _Label(AppLocalizations.of(context).completion74),
            ChoiceChips(
              options: cuisineChoices,
              selected: draft.cuisines,
              onToggle: (value) =>
                  setState(() => toggleChoice(draft.cuisines, value)),
            ),
            _Label(AppLocalizations.of(context).completion75),
            ChoiceChips(
              options: dietChoices,
              selected: draft.diets,
              onToggle: (value) => setState(
                () => toggleChoice(
                  draft.diets,
                  value,
                  exclusive: 'Everything Goes!',
                ),
              ),
            ),
            if (draft.diets.contains('Other'))
              TextField(
                controller: note,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).ui54,
                ),
              ),
            _Label(AppLocalizations.of(context).remaining2),
            PriceBands(
              selected: draft.priceBand,
              onSelect: (value) => setState(() => draft.priceBand = value),
            ),
            _Label(AppLocalizations.of(context).remaining3),
            ChoiceChips(
              options: matterChoices,
              selected: draft.matters,
              onToggle: (value) =>
                  setState(() => toggleChoice(draft.matters, value)),
            ),
            _Label(AppLocalizations.of(context).remaining4),
            for (final item in personalityChoices) ...[
              _SelectRow(
                selected: draft.personality == item.$1,
                title: item.$1,
                body: item.$2,
                onTap: () => setState(() => draft.personality = item.$1),
              ),
              const SizedBox(height: 8),
            ],
          ] else ...[
            _Label(AppLocalizations.of(context).remaining5),
            ChoiceChips(
              options: businessTypes,
              selected: draft.businessType.isEmpty ? [] : [draft.businessType],
              onToggle: (value) => setState(() => draft.businessType = value),
            ),
            _Label(AppLocalizations.of(context).option19),
            ChoiceChips(
              options: vibeChoices,
              selected: draft.vibes,
              onToggle: (value) =>
                  setState(() => toggleChoice(draft.vibes, value)),
            ),
            _Label(AppLocalizations.of(context).option20),
            ChoiceChips(
              options: serviceChoices,
              selected: draft.services,
              onToggle: (value) =>
                  setState(() => toggleChoice(draft.services, value)),
            ),
            const SizedBox(height: 12),
            Text(
              draft.street.isEmpty
                  ? 'Address can be added during setup.'
                  : draft.street,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(AppLocalizations.of(context).saveChanges),
          ),
        ],
      ),
    );
  }
}
