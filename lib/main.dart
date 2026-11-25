import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account_closure.dart';
import 'account_closure_device.dart';
import 'account_closure_service.dart';
import 'auth.dart';
import 'entry.dart';
import 'firebase_auth_repository.dart';
import 'firebase_options.dart';
import 'profile_remote.dart';
import 'profile_setup.dart';
import 'social_store.dart';
import 'social_screens.dart';
import 'firestore_posts.dart';
import 'app_preferences.dart';
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPreferences.instance.load();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    DishcraveApp(
      auth: FirebaseAuthRepository(),
      store: SocialStore(
        directory: FirestoreProfileDirectory(),
        remotePosts: FirestorePosts(),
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
  late final store = widget.store ?? SocialStore(directory: widget.directory);
  late final auth = widget.auth ?? UnconfiguredAuthRepository();
  final closureService = AccountClosureService(LocalMediaClient.shared);
  bool splash = true, authLoaded = false;
  bool hasClosureReceipts = false;
  AuthSession? session;
  String? authError;
  int shellTab = 0;
  @override
  void initState() {
    super.initState();
    AppPreferences.instance.load();
    restore();
  }

  Future<bool> enterFromSetup(int tab) async {
    shellTab = tab;
    final saved = await store.finishProfile();
    if (mounted) setState(() {});
    return saved;
  }

  Future<void> restore() async {
    try {
      if (!store.loaded) await store.load();
      if (auth case final AccountClosureAuthentication authentication) {
        await restoreClosure(authentication);
      }
      session = await auth.restore();
      if (session != null) {
        await AppPreferences.instance.syncEmailLocale();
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

  Future<void> restoreClosure(
    AccountClosureAuthentication authentication,
  ) async {
    try {
      final receipts = await closureService.receipts();
      hasClosureReceipts = receipts.isNotEmpty;
      final uid = authentication.authenticatedClosureUid;
      for (final receipt in receipts) {
        // A submitted receipt is verified by the server before clearing a
        // signed-in identity. A locally saved attempt can still be unsubmitted.
        final owner = receipt.pendingUid;
        if (owner == null) continue;
        if (owner == uid) {
          if (await closureService.status(receipt) != null) {
            await finishAccountClosure(owner, receipt);
          }
        } else {
          unawaited(retryLocalClosure(authentication, owner, receipt));
        }
      }
    } catch (_) {
      // A saved receipt can be checked again once connectivity returns.
    }
  }

  Future<void> retryLocalClosure(
    AccountClosureAuthentication authentication,
    String uid,
    ClosureReceipt receipt,
  ) async {
    try {
      if (await closureService.status(receipt) == null ||
          authentication.authenticatedClosureUid == uid) {
        return;
      }
      final staleLocalProfile =
          authentication.authenticatedClosureUid == null &&
          store.profileUserId == uid;
      await clearClosureDrafts(
        uid,
        avatarPath: staleLocalProfile ? store.avatar : null,
      );
      if (staleLocalProfile &&
          authentication.authenticatedClosureUid == null &&
          store.profileUserId == uid) {
        await store.signOut();
      }
      await closureService.clearReceiptOwner(receipt);
    } catch (_) {
      // Retry on a subsequent launch while the receipt is still associated.
    }
  }

  Future<bool> finishAccountClosure(String uid, ClosureReceipt receipt) async {
    final authentication = switch (auth) {
      final AccountClosureAuthentication repository => repository,
      _ => null,
    };
    if (authentication == null ||
        authentication.authenticatedClosureUid != uid) {
      return false;
    }
    hasClosureReceipts = true;
    closingAccountsOnDevice.add(uid);
    var draftsCleared = false, signedOut = false;
    final avatarPath = store.profileUserId == uid ? store.avatar : null;
    try {
      await auth.signOut();
      signedOut = true;
    } catch (_) {
      // Disable the local session even if the native sign-out has to retry.
    }
    try {
      await clearClosureDrafts(uid, avatarPath: avatarPath);
      draftsCleared = true;
    } catch (_) {
      // Keep the local receipt linked until a subsequent cleanup can retry.
    }
    if (authentication.authenticatedClosureUid case final current?
        when current != uid) {
      return false;
    }
    session = null;
    shellTab = 0;
    authError = null;
    await store.signOut();
    if (mounted) setState(() {});
    if (draftsCleared && signedOut) {
      try {
        await closureService.clearReceiptOwner(receipt);
      } catch (_) {
        // The already-saved receipt remains available on this device.
      }
    }
    return true;
  }

  @override
  void dispose() {
    if (widget.store == null) store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ListenableBuilder(
      listenable: AppPreferences.instance,
      builder: (context, _) => MaterialApp(
        title: 'Dishcrave',
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: child!,
        ),
        debugShowCheckedModeBanner: false,
        locale: AppPreferences.instance.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: dishcraveTheme(Brightness.light),
        darkTheme: dishcraveTheme(Brightness.dark),
        themeMode: AppPreferences.instance.mode,
        themeAnimationDuration:
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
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
              if (!store.loaded || !authLoaded || store.profileResolving) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              if (store.replayIntro ||
                  (!store.onboardingDone &&
                      !store.profileComplete &&
                      !hasClosureReceipts)) {
                return const OnboardingScreen();
              }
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
              return Scaffold(
                // AuthScreen owns keyboard resizing; do not consume insets twice.
                resizeToAvoidBottomInset: false,
                body: Column(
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
                        closureStatus: hasClosureReceipts
                            ? ClosureStatusLink(service: closureService)
                            : null,
                        onAuthenticated: (value) async {
                          authError = null;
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
                ),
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
    return SocialScope(
      store: store,
      child: switch (auth) {
        final AccountClosureAuthentication authentication =>
          AccountClosureAccess(
            service: closureService,
            authentication: authentication,
            onAccepted: finishAccountClosure,
            child: app,
          ),
        _ => app,
      },
    );
  }
}
