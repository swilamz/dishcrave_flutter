import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'product_telemetry.dart';
import 'widgets.dart';

class TelemetrySettingsLink extends StatelessWidget {
  const TelemetrySettingsLink({
    super.key,
    this.telemetry,
    this.compact = false,
    this.onReturn,
  });
  final ProductTelemetry? telemetry;
  final bool compact;
  final VoidCallback? onReturn;

  @override
  Widget build(BuildContext context) {
    final measurement = telemetry ?? ProductTelemetry.instance;
    final title = Text(AppLocalizations.of(context).telemetrySettings);
    Future<void> open() async {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _TelemetrySettings(telemetry: measurement),
        ),
      );
      if (context.mounted) onReturn?.call();
    }

    return ListenableBuilder(
      listenable: measurement,
      builder: (context, _) {
        if (!measurement.available) return const SizedBox.shrink();
        return compact
            ? TextButton(onPressed: open, child: title)
            : ListTile(
                leading: const Icon(Icons.analytics_outlined, size: 22),
                trailing: Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                title: title,
                onTap: open,
              );
      },
    );
  }
}

class _TelemetrySettings extends StatelessWidget {
  const _TelemetrySettings({required this.telemetry});
  final ProductTelemetry telemetry;

  Future<void> change(
    BuildContext context, {
    bool? usage,
    bool? diagnostics,
  }) async {
    try {
      await telemetry.setConsent(usage: usage, diagnostics: diagnostics);
    } catch (_) {
      if (context.mounted) {
        notice(context, AppLocalizations.of(context).telemetryError);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.telemetrySettings)),
      body: ListenableBuilder(
        listenable: telemetry,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(l.telemetryExplanation),
            const SizedBox(height: 12),
            SwitchListTile(
              title: Text(l.telemetryUsage),
              subtitle: Text(l.telemetryUsageDetail),
              value: telemetry.usage,
              onChanged: telemetry.changing
                  ? null
                  : (value) => change(context, usage: value),
            ),
            SwitchListTile(
              title: Text(l.telemetryDiagnostics),
              subtitle: Text(l.telemetryDiagnosticsDetail),
              value: telemetry.diagnostics,
              onChanged: telemetry.changing
                  ? null
                  : (value) => change(context, diagnostics: value),
            ),
          ],
        ),
      ),
    );
  }
}
