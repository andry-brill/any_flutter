import 'package:flutter_test/flutter_test.dart';

import 'release.dart';

void main() {
  testWidgets('dry and live measurement agree at the scaled ellipsis boundary', (tester) async {
    await checkEllipsis(tester.pumpWidget);
  });
}
