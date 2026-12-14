import 'brand_icons.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences extends ChangeNotifier {
  static final instance = AppPreferences();
  Locale locale = const Locale('en');
  ThemeMode mode = ThemeMode.system;
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    locale = Locale(p.getString('preferences.language') == 'ar' ? 'ar' : 'en');
    mode = ThemeMode.values.firstWhere(
      (v) => v.name == p.getString('preferences.appearance'),
      orElse: () => ThemeMode.system,
    );
    notifyListeners();
  }

  Future<void> setLocale(String value) async {
    locale = Locale(value);
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      'preferences.language',
      value,
    );
    await syncEmailLocale();
  }

  Future<void> syncEmailLocale() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await FirebaseFirestore.instance
          .doc('users/${user.uid}/preferences/email')
          .set({'locale': locale.languageCode});
    } catch (_) {
      // Local language selection still works offline; sync again on next login.
    }
  }

  Future<void> setMode(ThemeMode value) async {
    mode = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      'preferences.appearance',
      value.name,
    );
  }
}

ThemeData dishcraveTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF055052),
    brightness: brightness,
    primary: brandTeal,
    onPrimary: const Color(0xFFFAF7ED),
    surface: dark ? const Color(0xFF18191A) : const Color(0xFFFAF7ED),
    onSurface: dark ? const Color(0xFFE4E6EB) : const Color(0xFF08242B),
    surfaceContainerHighest: dark
        ? const Color(0xFF303134)
        : const Color(0xFFF0EDE3),
    surfaceContainer: dark ? const Color(0xFF242526) : const Color(0xFFF5F1E7),
    surfaceContainerLow: dark
        ? const Color(0xFF202122)
        : const Color(0xFFFAF7ED),
    surfaceContainerHigh: dark
        ? const Color(0xFF2B2C2E)
        : const Color(0xFFF0EDE3),
    outlineVariant: dark ? const Color(0xFF44464A) : const Color(0xFFD5DCD5),
    onSurfaceVariant: dark ? const Color(0xFFB0B3B8) : const Color(0xFF647470),
    tertiary: dark ? const Color(0xFFFFAB88) : const Color(0xFFCC5933),
    onTertiary: dark ? const Color(0xFF18191A) : const Color(0xFFFAF7ED),
    secondary: dark ? const Color(0xFFB6C79A) : const Color(0xFF5E6B4A),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    // Avoid rectangular ink on bare navigation labels, categories and photos.
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    hoverColor: scheme.primary.withValues(alpha: .06),
    textTheme: (dark ? ThemeData.dark() : ThemeData.light()).textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: scheme.onSurfaceVariant,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (context) => const BrandIcon(Icons.arrow_back),
      closeButtonIconBuilder: (context) => const BrandIcon(Icons.close),
      drawerButtonIconBuilder: (context) => const BrandIcon(Icons.menu),
      endDrawerButtonIconBuilder: (context) => const BrandIcon(Icons.menu),
    ),
    iconTheme: const IconThemeData(color: brandTeal),
    listTileTheme: const ListTileThemeData(
      minLeadingWidth: 32,
      horizontalTitleGap: 10,
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    ),
    dividerColor: scheme.outlineVariant,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 17),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: dark ? scheme.onSurface : scheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        side: BorderSide(color: scheme.primary.withValues(alpha: .3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.all(18),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withValues(alpha: .25),
      selectionHandleColor: scheme.primary,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface),
    ),
  );
}
