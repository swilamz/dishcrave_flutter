import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'business_menu.dart';
import 'menu_recognition.dart';
import 'l10n/app_localizations.dart';

String menuPrice(BuildContext context, int cents) => NumberFormat.currency(
  locale: AppLocalizations.of(context).localeName,
  symbol: AppLocalizations.of(context).msCurrency,
  decimalDigits: cents % 100 == 0 ? 0 : 2,
).format(cents / 100);

class BusinessMenuRow extends StatelessWidget {
  const BusinessMenuRow(this.item, {super.key});
  final BusinessMenuItem item;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: Theme.of(context).textTheme.titleSmall),
              if (item.category.isNotEmpty)
                Text(
                  item.category,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          menuPrice(context, item.priceCents),
          style: Theme.of(context).textTheme.titleSmall,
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
  late final price = TextEditingController(
    text: widget.item == null
        ? ''
        : (widget.item!.priceCents / 100).toStringAsFixed(2),
  );
  @override
  void dispose() {
    name.dispose();
    category.dispose();
    price.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) {
      Navigator.pop(
        context,
        BusinessMenuItem(
          id: widget.item?.id ?? newMenuId(),
          name: name.text.trim(),
          category: category.text.trim(),
          priceCents:
              (double.parse(
                        menuDigits(price.text.trim()).replaceAll(',', '.'),
                      ) *
                      100)
                  .round(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(widget.item == null ? l.ui1 : l.ui29),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              key: const ValueKey('menu-item-price'),
              controller: price,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: l.ui57,
                prefixText: '${l.msCurrency} ',
              ),
              validator: (value) {
                final normalized = menuDigits((value ?? '').trim())
                    .replaceAll(',', '.');
                if (!RegExp(r'^\d{1,7}(?:\.\d{1,2})?$').hasMatch(normalized)) {
                  return l.msPriceInvalid;
                }
                final amount = double.tryParse(normalized);
                return amount == null || amount > 1000000
                    ? l.msPriceInvalid
                    : null;
              },
            ),
          ],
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
