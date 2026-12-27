import 'package:flutter_test/flutter_test.dart';

import 'release.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('layout strategies preserve area and hit identity in a translated viewport', checkLibrary);
}
