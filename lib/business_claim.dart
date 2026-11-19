import 'package:flutter/material.dart';

import 'app_preferences.dart';
import 'l10n/app_localizations.dart';
import 'local_media_client.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';

Future<void> openRestaurantClaim(
  BuildContext context, {
  required String uid,
  required String name,
  Map<String, dynamic>? prior,
}) async {
  final restaurant = await pickRestaurant(
    context,
    claimableOnly: true,
    selectedId: prior?['claimRestaurantId'] as String?,
  );
  if (restaurant == null || !context.mounted) return;
  final same = prior?['claimRestaurantId'] == restaurant.id;
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => RestaurantClaimScreen(
        restaurant: restaurant,
        name: same ? (prior?['applicant'] as String? ?? name) : name,
        evidence: same ? (prior?['evidence'] as String? ?? '') : '',
        submit: (applicant, evidence) async {
          await AppPreferences.instance.syncEmailLocale();
          await LocalMediaClient.shared.socialRequest('/v1/business/claim', {
            'restaurantId': restaurant.id,
            'applicant': applicant,
            'evidence': evidence,
          }, expectedUid: uid);
        },
      ),
    ),
  );
}

class RestaurantClaimScreen extends StatefulWidget {
  const RestaurantClaimScreen({
    super.key,
    required this.restaurant,
    required this.name,
    required this.submit,
    this.evidence = '',
  });

  final RestaurantProfileData restaurant;
  final String name, evidence;
  final Future<void> Function(String applicant, String evidence) submit;

  @override
  State<RestaurantClaimScreen> createState() => _RestaurantClaimScreenState();
}

class _RestaurantClaimScreenState extends State<RestaurantClaimScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _evidence = TextEditingController(text: widget.evidence);
  bool _submitting = false;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    _evidence.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _failed = false;
    });
    try {
      await widget.submit(_name.text.trim(), _evidence.text.trim());
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.bizClaimExisting)),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                widget.restaurant.name,
                style: theme.textTheme.headlineSmall,
              ),
              if (widget.restaurant.location.isNotEmpty)
                Text(widget.restaurant.location),
              const SizedBox(height: 16),
              Text(l.bizClaimHelp),
              const SizedBox(height: 24),
              TextFormField(
                enabled: !_submitting,
                controller: _name,
                maxLength: 120,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l.bizApplicant),
                validator: (value) => (value?.trim().length ?? 0) < 2
                    ? l.bizClaimApplicant
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                enabled: !_submitting,
                controller: _evidence,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  hintText: l.bizEvidence,
                  alignLabelWithHint: true,
                ),
                validator: (value) => (value?.trim().length ?? 0) < 20
                    ? l.bizClaimEvidence
                    : null,
              ),
              const SizedBox(height: 16),
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    l.bizClaimFailure,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.bizSubmit),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
