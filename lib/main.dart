import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth.dart';
import 'data.dart';
import 'entry.dart';
import 'firebase_auth_repository.dart';
import 'firebase_options.dart';
import 'permissions_intro.dart';
import 'profile_remote.dart';
import 'profile_setup.dart';
import 'social_store.dart';
import 'social_screens.dart';
import 'sql_profile_directory.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    DishcraveApp(
      auth: FirebaseAuthRepository(),
      directory: SqlProfileDirectory(
        baseUrl: dishcraveApiBase(),
      ),
    ),
  );
}

class DishcraveApp extends StatefulWidget {
  const DishcraveApp({super.key, this.store, this.auth, this.directory});
  final SocialStore? store;
  final AuthRepository? auth;
  final ProfileDirectory? directory;
  @override
  State<DishcraveApp> createState() => _DishcraveAppState();
}

class _DishcraveAppState extends State<DishcraveApp> {
  late final store =
      widget.store ?? SocialStore(directory: widget.directory);
  late final auth = widget.auth ?? UnconfiguredAuthRepository();
  bool splash = true, authLoaded = false;
  AuthSession? session;
  String? authError;
  int shellTab = 0;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> enterFromSetup(int tab) async {
    setState(() => shellTab = tab);
    await store.finishProfile();
    if (mounted) setState(() {});
  }

  Future<void> restore() async {
    try {
      if (!store.loaded) await store.load();
      session = await auth.restore();
      if (session != null) {
        await store.beginProfile(
          userId: session!.userId,
          suggestedName: session!.name,
          email: session!.email,
          provider: session!.provider,
        );
      }
    } catch (_) {
      authError = 'Your session could not be restored. Please log in again.';
    }
    if (mounted) setState(() => authLoaded = true);
  }

  @override
  void dispose() {
    if (widget.store == null) store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SocialScope(
    store: store,
    child: MaterialApp(
      title: 'Dishcrave',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: teal,
          primary: teal,
          onPrimary: cream,
          surface: cream,
          onSurface: ink,
        ),
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: ink,
          displayColor: ink,
        ),
        dividerColor: teal.withValues(alpha: .12),
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 17),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            side: BorderSide(color: teal.withValues(alpha: .3)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: soft,
          hintStyle: const TextStyle(color: teal),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.all(18),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: teal,
          contentTextStyle: TextStyle(color: cream),
        ),
      ),
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          Widget destination() {
            if (splash) {
              return BrandSplash(
                onComplete: () {
                  if (mounted) setState(() => splash = false);
                },
              );
            }
            if (!store.loaded || !authLoaded) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (store.replayIntro) return const OnboardingScreen();
            if (session != null) {
              if (store.profilePending && !store.profileComplete) {
                return ProfileSetupFlow(
                  key: const ValueKey('profile-setup'),
                  onEnterApp: enterFromSetup,
                  onLeave: () async {
                    await auth.signOut();
                    session = null;
                    await store.signOut();
                    if (mounted) setState(() {});
                  },
                );
              }
              return SocialShell(
                initialTab: shellTab,
                onSignOut: () async {
                  await auth.signOut();
                  if (mounted) setState(() => session = null);
                  await store.signOut();
                },
              );
            }
            if (!store.permissionsIntroSeen) {
              return PermissionsIntro(
                key: const ValueKey('permissions-intro'),
                onFinished: store.completePermissionsIntro,
              );
            }
            if (!store.onboardingDone) return const OnboardingScreen();
            return Column(
              children: [
                if (authError != null)
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(authError!),
                    ),
                  ),
                Expanded(
                  child: AuthScreen(
                    key: const ValueKey('auth'),
                    repository: auth,
                    onAuthenticated: (value) async {
                      session = value;
                      await store.beginProfile(
                        userId: value.userId,
                        suggestedName: value.name,
                        email: value.email,
                        provider: value.provider,
                      );
                      if (mounted) setState(() {});
                    },
                  ),
                ),
              ],
            );
          }

          return AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 500),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeIn,
            child: destination(),
          );
        },
      ),
    ),
  );
}
