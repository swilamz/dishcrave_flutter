import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'l10n/app_localizations.dart';

String relativeTime(DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final age = current.difference(date);
  if (age.inMinutes < 1) return 'Just now';
  if (age.inMinutes < 60) {
    return '${age.inMinutes} ${age.inMinutes == 1 ? 'minute' : 'minutes'} ago';
  }
  if (age.inHours < 24) {
    return '${age.inHours} ${age.inHours == 1 ? 'hour' : 'hours'} ago';
  }
  if (age.inDays == 1) return 'Yesterday';
  if (age.inDays < 7) return '${age.inDays} days ago';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}${date.year == current.year ? '' : ', ${date.year}'}';
}

class RelativeTime extends StatefulWidget {
  const RelativeTime(this.date, {super.key});
  final DateTime date;
  @override
  State<RelativeTime> createState() => _RelativeTimeState();
}

class _RelativeTimeState extends State<RelativeTime> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    localizedRelativeTime(context, widget.date),
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

String localizedRelativeTime(BuildContext context, DateTime date) {
  final l = AppLocalizations.of(context), age = DateTime.now().difference(date);
  if (Localizations.localeOf(context).languageCode == 'en') {
    return relativeTime(date);
  }
  if (age.inMinutes < 1) return l.justNow;
  if (age.inMinutes < 60) return l.minutesAgo(age.inMinutes);
  if (age.inHours < 24) return l.hoursAgo(age.inHours);
  if (age.inDays == 1) return l.yesterday;
  if (age.inDays < 7) return l.daysAgo(age.inDays);
  return DateFormat.yMMMd('ar').format(date.toLocal());
}
