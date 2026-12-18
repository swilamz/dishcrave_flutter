import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'widgets.dart';
import 'social_store.dart';
import 'product_telemetry.dart';
import 'telemetry_settings.dart';

class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.onComplete});
  final VoidCallback onComplete;
  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final Animation<double> opacity = CurvedAnimation(
    parent: controller,
    curve: const Interval(0, .7, curve: Curves.easeInOut),
  );
  late final Animation<double> scale = Tween<double>(begin: .94, end: 1)
      .animate(
        CurvedAnimation(
          parent: controller,
          curve: const Interval(0, .85, curve: Curves.easeOutCubic),
        ),
      );
  bool started = false;
  @override
  void initState() {
    super.initState();
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onComplete();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      precacheImage(const AssetImage('assets/dishcrave-logo.png'), context);
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.duration = const Duration(milliseconds: 100);
      }
      controller.forward();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surface,
    body: SafeArea(
      child: Center(
        child: FadeTransition(
          opacity: opacity,
          child: ScaleTransition(
            scale: scale,
            child: BrandLogo(
              width: (MediaQuery.sizeOf(context).width * .76).clamp(
                220.0,
                380.0,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onBrowse});
  final VoidCallback? onBrowse;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late PageController controller;
  bool initialized = false;
  bool trackedOnboarding = false;
  int page = 0;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    trackOnboarding();
    page = SocialScope.of(context).introductionPage;
    controller = PageController(initialPage: page);
  }

  bool busy = false;
  void trackOnboarding() {
    if (trackedOnboarding || !ProductTelemetry.instance.usage) return;
    trackedOnboarding = true;
    ProductTelemetry.instance.log(ProductEvent.onboardingStarted);
  }

  final pages = const [
    (
      'onboard_discover',
      'A world worth\ntasting.',
      'Discover extraordinary food, little neighborhood gems, and the stories behind every plate.',
    ),
    (
      'onboard_share',
      'Every plate\nhas a story.',
      'Capture the first bite. Share your photos, videos, and the places you can\u2019t stop talking about.',
    ),
    (
      'onboard_community',
      'Find your\nkind of people.',
      'Follow curious eaters and passionate creators. There\u2019s always room for one more at this table.',
    ),
    (
      'onboard_cravings',
      'Follow your\ncravings.',
      'Save the dishes you love. Explore new cuisines. Let a little curiosity lead you somewhere delicious.',
    ),
  ];
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> finish({bool skipped = false}) async {
    setState(() => busy = true);
    try {
      await SocialScope.of(context).finishOnboarding();
      ProductTelemetry.instance.log(
        skipped
            ? ProductEvent.onboardingSkipped
            : ProductEvent.onboardingCompleted,
      );
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).permFailure);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: BrandLogo(width: 136),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => finish(skipped: true),
                      child: Text(AppLocalizations.of(context).skip),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: controller,
                  itemCount: pages.length,
                  onPageChanged: (i) {
                    setState(() => page = i);
                    SocialScope.of(context).saveIntroductionPage(i);
                  },
                  itemBuilder: (context, i) {
                    final item = pages[i];
                    return LayoutBuilder(
                      builder: (context, box) => SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: SizedBox(
                                  height: (box.maxHeight * .56).clamp(160, 430),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      FoodImage('assets/food/${item.$1}.jpg'),
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        height: 100,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.transparent,
                                                Colors.black.withValues(
                                                  alpha: .3,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      PositionedDirectional(
                                        start: 14,
                                        end: 14,
                                        bottom: 14,
                                        child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onPrimary,
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                BrandIcon(
                                                  [
                                                    Icons.explore_outlined,
                                                    Icons.camera_alt_outlined,
                                                    Icons.people_outline,
                                                    Icons.bookmark_border,
                                                  ][i],
                                                  size: 18,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .primary,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    [
                                                      AppLocalizations.of(
                                                        context,
                                                      ).discoverBadge,
                                                      AppLocalizations.of(
                                                        context,
                                                      ).shareBadge,
                                                      AppLocalizations.of(
                                                        context,
                                                      ).connectBadge,
                                                      AppLocalizations.of(
                                                        context,
                                                      ).exploreBadge,
                                                    ][i],
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                18,
                                22,
                                12,
                              ),
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 350),
                                opacity: page == i ? 1 : .4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      [
                                        AppLocalizations.of(context)
                                            .onboardDiscoverTitle,
                                        AppLocalizations.of(context)
                                            .onboardShareTitle,
                                        AppLocalizations.of(context)
                                            .onboardConnectTitle,
                                        AppLocalizations.of(context)
                                            .onboardExploreTitle,
                                      ][i],
                                      style: TextStyle(
                                        fontFamily: 'Georgia',
                                        fontSize: box.maxHeight < 580 ? 34 : 43,
                                        height: 1.08,
                                        letterSpacing: -1.5,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      [
                                        AppLocalizations.of(context)
                                            .onboardDiscoverBody,
                                        AppLocalizations.of(context)
                                            .onboardShareBody,
                                        AppLocalizations.of(context)
                                            .onboardConnectBody,
                                        AppLocalizations.of(context)
                                            .onboardExploreBody,
                                      ][i],
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontSize: 15,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (widget.onBrowse != null)
                TextButton(
                  onPressed: busy ? null : widget.onBrowse,
                  child: Text(AppLocalizations.of(context).guestBrowse),
                ),
              TelemetrySettingsLink(compact: true, onReturn: trackOnboarding),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
                child: Row(
                  children: [
                    ...List.generate(
                      4,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        width: i == page ? 28 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == page
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.primary
                                    .withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                        ),
                        onPressed: busy
                            ? null
                            : () => page == 3
                                  ? finish()
                                  : controller.nextPage(
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : const Duration(milliseconds: 380),
                                      curve: Curves.easeInOutCubic,
                                    ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                page == 3
                                    ? AppLocalizations.of(context).findMyTable
                                    : AppLocalizations.of(context)
                                          .continueButton,
                              ),
                              const SizedBox(width: 14),
                              const BrandIcon.foreground(
                                Icons.arrow_forward,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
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
