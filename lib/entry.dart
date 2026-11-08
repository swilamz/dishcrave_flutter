import 'package:flutter/material.dart';

import 'data.dart';
import 'widgets.dart';
import 'social_store.dart';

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
    backgroundColor: cream,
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
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final controller = PageController();
  int page = 0;
  bool busy = false;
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

  Future<void> finish() async {
    setState(() => busy = true);
    await SocialScope.of(context).finishOnboarding();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
            child: Row(
              children: [
                const BrandLogo(width: 136),
                const Spacer(),
                TextButton(
                  onPressed: busy ? null : finish,
                  child: const Text('Skip'),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: controller,
              itemCount: pages.length,
              onPageChanged: (i) => setState(() => page = i),
              itemBuilder: (context, i) {
                final item = pages[i];
                return LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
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
                                            Colors.black.withValues(alpha: .3),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 18,
                                    bottom: 18,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cream,
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            [
                                              Icons.explore_outlined,
                                              Icons.camera_alt_outlined,
                                              Icons.people_outline,
                                              Icons.bookmark_border,
                                            ][i],
                                            size: 18,
                                            color: teal,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            [
                                              'Discover something delicious',
                                              'Share a little joy',
                                              'Good food brings us together',
                                              'Your next favorite awaits',
                                            ][i],
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: teal,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(26, 24, 26, 12),
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 350),
                            opacity: page == i ? 1 : .4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.$2,
                                  style: TextStyle(
                                    fontFamily: 'Georgia',
                                    fontSize: box.maxHeight < 580 ? 34 : 43,
                                    height: 1.08,
                                    letterSpacing: -1.5,
                                    color: teal,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  item.$3,
                                  style: const TextStyle(
                                    color: muted,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 12, 26, 20),
            child: Row(
              children: [
                ...List.generate(
                  4,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(right: 6),
                    width: i == page ? 28 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == page ? teal : teal.withValues(alpha: .18),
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
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 380),
                                  curve: Curves.easeInOutCubic,
                                ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(page == 3 ? 'Find my table' : 'Continue'),
                          const SizedBox(width: 14),
                          const Icon(Icons.arrow_forward, size: 18),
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
  );
}
