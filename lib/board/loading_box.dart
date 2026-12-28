import 'package:material_ui/material_ui.dart';

import '../widgets/controls.dart';

/// Over everything while a file opens, so that nothing else can be pressed;
/// the X stops it.
class LoadingBox extends StatelessWidget {
  const LoadingBox({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    contentPadding: const EdgeInsets.all(4),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            key: const ValueKey('loading-stop'),
            tooltip: 'Stop',
            onPressed: () => Navigator.pop(context),
            icon: const SymbolIcon('close'),
          ),
        ),
        const CircularProgressIndicator(),
        const SizedBox(height: 20),
        const Text(
          'Loading, wait…',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 32, width: 280),
      ],
    ),
  );
}
