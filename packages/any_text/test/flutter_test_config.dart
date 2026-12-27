import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'test_font.dart' if (dart.library.js_interop) 'test_font_web.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUpAll(loadTestFont);
  await testMain();
}
