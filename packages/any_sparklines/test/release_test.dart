import 'package:flutter_test/flutter_test.dart';

import 'release.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('interpolated gradient bars keep their thickness and honor chart clipping', checkLibrary);
}
