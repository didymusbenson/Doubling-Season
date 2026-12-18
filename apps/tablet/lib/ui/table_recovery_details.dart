import 'package:flutter/material.dart';

/// Discloses only user-facing labels and the time noticed, never a raw error.
Future<void> showTableRecoveryDetails(
  BuildContext context, {
  required String category,
  required DateTime observedAt,
}) async {
  final localizations = MaterialLocalizations.of(context);
  final date = localizations.formatShortDate(observedAt);
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(observedAt),
  );
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Technical details'),
      scrollable: true,
      content: Text('$category\n$date, $time'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
