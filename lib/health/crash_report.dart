import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'health.dart';

/// Boarded froze, crashed or met errors last time: offer the report.
void showTroubleNotice(BuildContext context, Health health) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('trouble-notice'),
        duration: const Duration(seconds: 12),
        content: const Text('Boarded froze or closed last time.'),
        action: SnackBarAction(
          label: 'Copy crash report',
          onPressed: () => copyCrashReport(context, health),
        ),
      ),
    );
}

/// Puts the report on the clipboard and says so.
Future<void> copyCrashReport(BuildContext context, Health health) async {
  final text = await health.report();
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        content: Text('Crash report copied. Paste it in a message to send it.'),
      ),
    );
}
