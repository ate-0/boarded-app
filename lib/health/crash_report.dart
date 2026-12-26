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
          onPressed: () => copyCrashReport(health),
        ),
      ),
    );
}

/// Puts the report on the clipboard.
Future<void> copyCrashReport(Health health) async =>
    Clipboard.setData(ClipboardData(text: await health.report()));
