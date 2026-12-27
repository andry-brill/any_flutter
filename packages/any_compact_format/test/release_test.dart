import 'package:flutter_test/flutter_test.dart';

import 'release.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('decimal carry, half-even ties, localization and invalid precision', checkLibrary);
}
