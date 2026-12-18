import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'business_menu.dart';
import 'menu_recognition.dart';
import 'l10n/app_localizations.dart';

String menuPrice(BuildContext context, int? cents, {String? currency = 'EGP'}) {
  final l = AppLocalizations.of(context);
  if (cents == null) return l.scanPriceNotListed;
  return NumberFormat.currency(
    locale: l.localeName,
    symbol: currency == 'EGP' ? l.msCurrency : currency ?? '',
    decimalDigits: cents % 100 == 0 ? 0 : 2,
  ).format(cents / 100);
}

/// Exact minor-unit parsing. Empty is unknown, never silently converted to zero.
int? parseMenuPrice(String value) {
  final text = menuDigits(value.trim()).replaceAll(',', '.');
  if (text.isEmpty || !RegExp(r'^\d{1,7}(?:\.\d{1,2})?$').hasMatch(text)) {
    return null;
  }
  final parts = text.split('.');
  final cents =
      int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  return cents > 100000000 ? null : cents;
}

String _priceInput(int? cents) => cents == null
    ? ''
    : '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

class BusinessMenuRow extends StatelessWidget {
  const BusinessMenuRow(this.item, {super.key});
  final BusinessMenuItem item;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PricedLine(
            item.name,
            item.priceCents,
            item.currency,
            emphasis: true,
          ),
          if (item.originalName != null && item.originalName != item.name)
            Text(item.originalName!, style: theme.textTheme.bodyMedium),
          if (item.category.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(item.category, style: theme.textTheme.bodySmall),
            ),
          if (item.description?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(item.description!),
            ),
          if (item.variants.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l.scanVariants, style: theme.textTheme.labelMedium),
            for (final option in item.variants)
              _PricedLine(option.name, option.priceCents, item.currency),
          ],
          if (item.modifiers.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(l.scanAddOns, style: theme.textTheme.labelMedium),
            for (final option in item.modifiers) ...[
              _PricedLine(option.name, option.priceCents, item.currency),
              if (option.appliesTo?.isNotEmpty == true)
                Text(option.appliesTo!, style: theme.textTheme.bodySmall),
            ],
          ],
        ],
      ),
    );
  }
}

class _PricedLine extends StatelessWidget {
  const _PricedLine(
    this.name,
    this.cents,
    this.currency, {
    this.emphasis = false,
  });
  final String name;
  final int? cents;
  final String? currency;
  final bool emphasis;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Text(
            name,
            style: emphasis ? Theme.of(context).textTheme.titleSmall : null,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          flex: 2,
          child: Text(
            menuPrice(context, cents, currency: currency),
            textAlign: TextAlign.end,
            style: emphasis ? Theme.of(context).textTheme.titleSmall : null,
          ),
        ),
      ],
    ),
  );
}

Future<BusinessMenuItem?> editBusinessMenuItem(
  BuildContext context, {
  BusinessMenuItem? item,
}) => showDialog<BusinessMenuItem>(
  context: context,
  builder: (_) => _ItemForm(item),
);

class _OptionDraft {
  _OptionDraft([MenuOption? option])
    : name = TextEditingController(text: option?.name),
      price = TextEditingController(text: _priceInput(option?.priceCents)),
      appliesTo = TextEditingController(text: option?.appliesTo),
      sourceText = option?.sourceText;
  final TextEditingController name, price, appliesTo;
  final String? sourceText;
  void dispose() {
    name.dispose();
    price.dispose();
    appliesTo.dispose();
  }

  MenuOption item() => MenuOption(
    name: name.text.trim(),
    priceCents: parseMenuPrice(price.text),
    appliesTo: appliesTo.text.trim().isEmpty ? null : appliesTo.text.trim(),
    sourceText: sourceText,
  );
}

class _ItemForm extends StatefulWidget {
  const _ItemForm(this.item);
  final BusinessMenuItem? item;
  @override
  State<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<_ItemForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.item?.name);
  late final category = TextEditingController(text: widget.item?.category);
  late final description = TextEditingController(
    text: widget.item?.description,
  );
  late final price = TextEditingController(
    text: _priceInput(widget.item?.priceCents),
  );
  late String? currency = widget.item == null ? 'EGP' : widget.item!.currency;
  late final variants = (widget.item?.variants ?? [])
      .map(_OptionDraft.new)
      .toList();
  late final modifiers = (widget.item?.modifiers ?? [])
      .map(_OptionDraft.new)
      .toList();
  @override
  void dispose() {
    for (final controller in [name, category, description, price]) {
      controller.dispose();
    }
    for (final draft in [...variants, ...modifiers]) {
      draft.dispose();
    }
    super.dispose();
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    final existing =
        widget.item ??
        BusinessMenuItem(
          id: newMenuId(),
          name: name.text.trim(),
          priceCents: null,
        );
    Navigator.pop(
      context,
      existing.copyWith(
        name: name.text.trim(),
        category: category.text.trim(),
        currency: currency,
        description: description.text.trim().isEmpty
            ? null
            : description.text.trim(),
        priceCents: parseMenuPrice(price.text),
        variants: variants.map((v) => v.item()).toList(),
        modifiers: modifiers.map((v) => v.item()).toList(),
        reviewStatus: 'approved',
      ),
    );
  }

  String? validatePrice(String? value) =>
      (value ?? '').trim().isNotEmpty && parseMenuPrice(value!) == null
      ? AppLocalizations.of(context).scanPriceInvalid
      : null;

  Widget priceField(TextEditingController controller, {Key? key}) {
    final l = AppLocalizations.of(context);
    return TextFormField(
      key: key,
      controller: controller,
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      maxLength: 10,
      decoration: InputDecoration(
        labelText: l.scanBasePrice,
        prefixText: currency == null ? null : '$currency ',
      ),
      validator: validatePrice,
    );
  }

  Widget optionRows(List<_OptionDraft> rows, {required bool addOn}) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          addOn ? l.scanAddOns : l.scanVariants,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (var i = 0; i < rows.length; i++)
          Padding(
            key: ObjectKey(rows[i]),
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: ValueKey(
                          '${addOn ? 'modifier' : 'variant'}-name-$i',
                        ),
                        controller: rows[i].name,
                        textInputAction: TextInputAction.next,
                        maxLength: 120,
                        decoration: InputDecoration(
                          labelText: l.scanOptionName,
                        ),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? l.msNameRequired
                            : null,
                      ),
                    ),
                    IconButton(
                      tooltip: l.scanRemoveOption,
                      onPressed: () {
                        final removed = rows[i];
                        setState(() => rows.remove(removed));
                        // Detach the input widgets before disposing their controllers.
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => removed.dispose(),
                        );
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                priceField(
                  rows[i].price,
                  key: ValueKey('${addOn ? 'modifier' : 'variant'}-price-$i'),
                ),
                if (addOn) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: rows[i].appliesTo,
                    maxLength: 200,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: l.scanAppliesTo),
                  ),
                ],
              ],
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            key: ValueKey(addOn ? 'add-menu-modifier' : 'add-menu-variant'),
            onPressed: rows.length >= 20
                ? null
                : () => setState(() => rows.add(_OptionDraft())),
            child: Row(
              children: [
                const Icon(Icons.add),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(addOn ? l.scanAddModifier : l.scanAddVariant),
                ),
              ],
            ),
          ),
        ),
        if (rows.length >= 20) Text(l.scanOptionLimit),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      title: Text(widget.item == null ? l.ui1 : l.ui29),
      content: SizedBox(
        width: 460,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('menu-item-name'),
                controller: name,
                autofocus: true,
                textInputAction: TextInputAction.next,
                maxLength: 120,
                decoration: InputDecoration(labelText: l.name),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? l.msNameRequired : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: category,
                maxLength: 80,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l.ui11),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('menu-item-description'),
                controller: description,
                maxLength: 1000,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l.scanDescription),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('menu-item-currency'),
                isExpanded: true,
                initialValue: currency,
                decoration: InputDecoration(labelText: l.scanCurrency),
                hint: Text(l.scanChooseCurrency),
                items: [
                  for (final code in menuCurrencies)
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                onChanged: (value) => setState(() => currency = value),
                validator: (value) =>
                    value == null ? l.scanCurrencyRequired : null,
              ),
              const SizedBox(height: 12),
              priceField(price, key: const ValueKey('menu-item-price')),
              Text(
                l.scanMissingPriceHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              optionRows(variants, addOn: false),
              const SizedBox(height: 20),
              optionRows(modifiers, addOn: true),
              if (widget.item?.warnings.isNotEmpty == true) ...[
                const SizedBox(height: 16),
                Text(
                  l.scanReviewWarnings,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (widget.item?.sourceText?.isNotEmpty == true)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(l.scanSourceText),
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SelectableText(widget.item!.sourceText!),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: submit, child: Text(l.bizSave)),
      ],
    );
  }
}
