import 'dart:io';

import 'package:flutter/material.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/food_passport.dart';
import 'package:dishcrave_flutter/food_passport_screen.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';

FoodPassport sample(bool ar) {
  final visits = <PassportEntry>[];
  for (final (i, row) in [
    (
      'alex-delices-raml',
      'Délices',
      'ديليس',
      'Raml Station',
      'محطة الرمل',
      'French',
      'فرنسي',
      'Croissant',
      'كرواسون',
      31.2004,
      29.8983,
    ),
    (
      'alex-trianon-le-salon',
      'Trianon',
      'تريانون',
      'Raml Station',
      'محطة الرمل',
      'French',
      'فرنسي',
      'Éclair',
      'إكلير',
      31.201,
      29.904,
    ),
    (
      'alex-cilantro-alex-library',
      'Cilantro',
      'سيلانترو',
      'El Shatby',
      'الشاطبي',
      'Café',
      'مقهى',
      'Latte',
      'لاتيه',
      31.209,
      29.909,
    ),
    (
      'alex-minouche-san-stefano',
      'Pizza Minouche',
      'بيتزا مينوش',
      'San Stefano',
      'سان ستيفانو',
      'Italian',
      'إيطالي',
      'Margherita',
      'مارغريتا',
      31.245,
      29.961,
    ),
  ].indexed) {
    final address = row.$4;
    final venue = Venue.public(row.$1, {
      'name': row.$2,
      'nameAr': row.$3,
      'address': address,
      'neighborhood': ar ? row.$5 : row.$4,
      'cuisine': ar ? row.$7 : row.$6,
      'verificationStatus': 'unclaimed',
      'latitude': row.$10,
      'longitude': row.$11,
      'locationEvidenceVerified': true,
      'locationEvidence': {
        'precision': 'branch',
        'address': address,
        'latitude': row.$10,
        'longitude': row.$11,
        'sourceType': 'field_check',
        'confidence': 'high',
        'sourceUrl': 'https://example.org/sample',
        'checkedAt': '2026-01-01',
      },
    });
    visits.add(
      PassportEntry(
        venue,
        DateTime(2026, 12, 19 - i * 3),
        dish: ar ? row.$9 : row.$8,
        cents: 9000 + i * 2500,
        rating: 4,
      ),
    );
  }
  return FoodPassport(visits);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final file = File('${Directory.systemTemp.path}/passport-demo');
  final rendered = File('${file.path}.ready');
  var previous = '';
  while (true) {
    final code = file.existsSync() ? file.readAsStringSync() : 'en-stamps';
    if (code != previous) {
      previous = code;
      if (rendered.existsSync()) rendered.deleteSync();
      final ar = code.startsWith('ar'),
          page =
              PassportPage.values
                  .where((v) => code.endsWith(v.name))
                  .firstOrNull ??
              PassportPage.stamps;
      runApp(
        MaterialApp(
          key: ValueKey(code),
          debugShowCheckedModeBanner: false,
          theme: dishcraveTheme(Brightness.light),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          locale: Locale(ar ? 'ar' : 'en'),
          home: Builder(
            builder: (context) => Scaffold(
              appBar: AppBar(
                title: Text(AppLocalizations.of(context).passportTitle),
                leading: const BackButton(),
                actions: [
                  IconButton(onPressed: () {}, icon: const Icon(Icons.refresh)),
                ],
              ),
              body: SafeArea(
                top: false,
                child: PassportPages(
                  book: code.endsWith('empty') ? FoodPassport([]) : sample(ar),
                  name: ar ? 'ليلى حسن' : 'Layla Hassan',
                  uid: 'preview-account',
                  handle: '@alex.foodie',
                  issued: DateTime(2026, 12, 1),
                  initial: code.endsWith('cover') ? null : page,
                  open: (_) {},
                  log: () {},
                  onRefresh: () async {},
                ),
              ),
            ),
          ),
        ),
      );
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!code.endsWith('detail')) rendered.writeAsStringSync(code);
    }
    if (code.endsWith('detail')) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (file.existsSync() && file.readAsStringSync() == code) {
        void inspect(Element e) {
          if (e.widget case GestureDetector(
            key: ValueKey(value: 'inspect-alex-delices-raml'),
            :final onTap,
          )) {
            onTap?.call();
            return;
          }
          e.visitChildren(inspect);
        }

        inspect(WidgetsBinding.instance.rootElement!);
        await WidgetsBinding.instance.endOfFrame;
        rendered.writeAsStringSync(code);
        while (file.existsSync() && file.readAsStringSync() == code) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}
