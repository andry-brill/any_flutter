import 'package:any_timeago_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the comparison includes every format and locale', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: FormatShowcase())),
      ),
    );
    expect(find.text('3 minutes ago'), findsOneWidget);
    expect(find.text('3 min ago'), findsOneWidget);
    expect(find.text('3m ago'), findsOneWidget);
    expect(find.text('3m'), findsOneWidget);
    for (final language in ['English', 'Polish', 'Swedish', 'Spanish', 'French']) {
      expect(find.text(language), findsWidgets);
    }
  });
}
