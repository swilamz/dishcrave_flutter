import 'package:flutter/material.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

const _countries = [
  (code: '+20', flag: '🇪🇬', length: 10),
  (code: '+966', flag: '🇸🇦', length: 9),
  (code: '+971', flag: '🇦🇪', length: 9),
  (code: '+1', flag: '🇺🇸', length: 10),
  (code: '+44', flag: '🇬🇧', length: 10),
  (code: '+91', flag: '🇮🇳', length: 10),
];

String asciiPhoneDigits(String value) => String.fromCharCodes(
  value.runes.map((c) {
    if (c >= 0x660 && c <= 0x669) return c - 0x660 + 48;
    if (c >= 0x6f0 && c <= 0x6f9) return c - 0x6f0 + 48;
    return c;
  }),
);

/// Accepts local numbers, trunk prefixes and a pasted international number.
/// Never strips a country-like prefix from a valid national number.
String internationalPhoneNumber(String countryCode, String raw) {
  final normalized = asciiPhoneDigits(raw).trim();
  var digits = normalized.replaceAll(RegExp(r'\D'), '');
  final prefix = countryCode.substring(1);
  final nationalLength = _countries
      .firstWhere((c) => c.code == countryCode)
      .length;
  if (normalized.startsWith('00')) digits = digits.substring(2);
  final international =
      normalized.startsWith('+') || normalized.startsWith('00');
  if (international) return '+$digits';
  if (digits.startsWith(prefix) &&
      digits.length == prefix.length + nationalLength) {
    digits = digits.substring(prefix.length);
  }
  // The North American numbering plan has no national trunk zero.
  if (countryCode != '+1') digits = digits.replaceFirst(RegExp(r'^0+'), '');
  return '$countryCode$digits';
}

class PhoneNumberInput extends StatelessWidget {
  const PhoneNumberInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.countryCode,
    required this.onCountryChanged,
    required this.onSubmitted,
    this.enabled = true,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final String countryCode;
  final ValueChanged<String> onCountryChanged;
  final VoidCallback onSubmitted;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final country = _countries.firstWhere((c) => c.code == countryCode);
    // Reserve the same scaled text line as TextFormField, even when the
    // compact country content needs to shrink horizontally on a small phone.
    final line = TextPainter(
      text: TextSpan(text: '0', style: Theme.of(context).textTheme.bodyLarge),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final lineHeight = line.height;
    line.dispose();
    final names = [
      l.authEgypt,
      l.authSaudiArabia,
      l.authUae,
      l.authUnitedStates,
      l.authUnitedKingdom,
      l.authIndia,
    ];
    Future<void> chooseCountry() async {
      focusNode.unfocus();
      final selected = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        builder: (context) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l.ui22,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < _countries.length; i++)
                  ListTile(
                    leading: Text(
                      _countries[i].flag,
                      style: const TextStyle(fontSize: 24),
                    ),
                    title: Text(names[i]),
                    subtitle: Text(
                      _countries[i].code,
                      textDirection: TextDirection.ltr,
                    ),
                    selected: _countries[i].code == countryCode,
                    selectedColor: Theme.of(context).colorScheme.onSurface,
                    trailing: _countries[i].code == countryCode
                        ? BrandIcon(
                            Icons.check,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    onTap: () => Navigator.pop(context, _countries[i].code),
                  ),
              ],
            ),
          ),
        ),
      );
      if (context.mounted && selected != null) onCountryChanged(selected);
    }

    // Keep international numbers in their reading order in both UI languages.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextFieldTapRegion(
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                flex: 2,
                child: Semantics(
                  label:
                      '${l.ui22}, ${names[_countries.indexOf(country)]}, $countryCode',
                  button: true,
                  child: InkWell(
                    key: const ValueKey('phone-country'),
                    onTap: enabled ? chooseCountry : null,
                    borderRadius: BorderRadius.circular(16),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 18,
                        ),
                      ),
                      child: SizedBox(
                        height: lineHeight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${country.flag} $countryCode'),
                              const SizedBox(width: 4),
                              BrandIcon(
                                Icons.expand_more,
                                size: 16,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: TextFormField(
                  key: const ValueKey('phone-number'),
                  controller: controller,
                  focusNode: focusNode,
                  onTapOutside: (_) => focusNode.unfocus(),
                  readOnly: !enabled,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  decoration: InputDecoration(
                    hintText: l.ui56,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 18,
                    ),
                    errorMaxLines: 3,
                  ),
                  validator: (raw) {
                    final value = asciiPhoneDigits(raw ?? '');
                    final phone = internationalPhoneNumber(countryCode, value);
                    return RegExp(r'^\+\d{8,15}$').hasMatch(phone) &&
                            !RegExp(r'[^\d\s+()\-]').hasMatch(value) &&
                            phone.length > countryCode.length + 6
                        ? null
                        : l.option62;
                  },
                  onFieldSubmitted: (_) => onSubmitted(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
