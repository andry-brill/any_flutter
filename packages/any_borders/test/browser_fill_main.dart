// Standalone browser regression runner, independent of package:test's host.
// From example/: flutter run -d chrome -t ../test/browser_fill_main.dart
import 'package:material_ui/material_ui.dart';

import 'release.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String result;
  try {
    await checkLibrary();
    result = 'PASS: border painting regressions';
  } catch (error, stack) {
    result = 'FAIL: $error\n$stack';
  }
  print(result);
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(24), child: SelectableText(result)),
      ),
    ),
  );
}
