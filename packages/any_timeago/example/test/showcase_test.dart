import 'package:any_timeago/any_timeago.dart';
import 'package:any_timeago_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('advance a due date through New Year and reset the preview', (tester) async {
    await initializeTimeAgoDateFormatting();
    await tester.pumpWidget(const TimeAgoExample());
    final advance = find.byKey(const ValueKey('date-only-advance'));
    await tester.scrollUntilVisible(advance, 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('As of 30 Dec 2026'), findsOneWidget);
    expect(find.text('1 Jan 2027'), findsOneWidget);
    for (final label in ['tomorrow', 'today', 'yesterday', '1 Jan', '1 Jan 2027']) {
      await tester.tap(advance);
      await tester.pump();
      expect(find.text(label), findsOneWidget);
    }
  });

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
    for (final language in ['English', 'Japanese', 'Polish', 'Swedish', 'Spanish', 'French']) {
      expect(find.text(language), findsWidgets);
    }
    final examples = FormatShowcase.examples;
    expect(examples.map((example) => (example.language, example.feature)), [
      ('English', 'Past'),
      ('English', 'Future'),
      ('Japanese', 'Future'),
      ('Polish', 'Future'),
      ('English', 'Cutoff'),
      ('Swedish', 'Cutoff'),
      ('English', 'Custom unit'),
      ('Spanish', 'Custom unit'),
      ('English', 'Multi-unit'),
      ('French', 'Multi-unit'),
    ]);
    for (final example in examples) {
      expect(example.formats.keys, ['Long', 'Short', 'Narrow', 'Mini']);
      expect(example.formats.values, everyElement(isNotEmpty));
    }
    final labels = tester.widgetList<SelectableText>(find.byType(SelectableText));
    expect(labels.map((label) => label.data), examples.expand((example) => example.formats.values));
  });
}
