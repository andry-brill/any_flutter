import 'package:flutter_test/flutter_test.dart';

import 'release.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('past and future thresholds, localized plurals and date-only updates', checkLibrary);
}
