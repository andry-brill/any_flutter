import 'package:any_text/any_text.dart' as text;
import 'package:any_text_example/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('modifier controls update the same label independently', (tester) async {
    await tester.pumpWidget(const TextExample());
    await tester.scrollUntilVisible(find.byKey(const Key('uppercase')), 250);
    await tester.pumpAndSettle();
    InlineSpan sample() => tester
        .widget<Text>(find.byWidgetPredicate((w) => w is Text && w.textSpan?.toPlainText().toLowerCase() == 'go'))
        .textSpan!;
    String label() => sample().toPlainText(includeSemanticsLabels: false);
    expect(label(), '··GO··');
    expect(sample().style?.fontWeight, FontWeight.bold);
    await tester.tap(find.byKey(const Key('uppercase')));
    await tester.pumpAndSettle();
    expect(label(), '··Go··');
    expect(sample().style?.fontWeight, isNull);
    await tester.tap(find.byKey(const Key('pad')));
    await tester.pumpAndSettle();
    expect(label(), 'Go');
  });

  testWidgets('the file row preserves its full description at narrow widths', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SelectionArea(
            onSelectionChanged: (content) => selected = content?.plainText,
            child: const DefaultTextStyle(
              style: TextStyle(fontSize: 14, fontFamily: 'FlutterTest'),
              child: SizedBox(width: 168, child: travelFileRow),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester.state<SelectionAreaState>(find.byType(SelectionArea)).selectableRegion.selectAll();
    await tester.pump();
    expect(selected, 'Summe...2 GB');
    expect(find.bySemanticsLabel('/Documents/Travel/Summer vacation.pdf, 1 200 MB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('calendar cells paint three labels and remeasure at the selected scale', (tester) async {
    await tester.pumpWidget(const TextExample());
    final calendar = find.byKey(const Key('calendar'));
    await tester.scrollUntilVisible(calendar, 230);
    await tester.pumpAndSettle();
    final height = tester.getSize(calendar).height;
    expect(
      calendar,
      paints
        ..paragraph()
        ..paragraph()
        ..paragraph(),
    );
    expect(find.bySemanticsLabel('Monday 14, Tuesday 15, Wednesday 16'), findsOneWidget);
    final slider = find.byKey(const Key('scale'));
    await tester.tapAt(tester.getCenter(slider) + Offset(tester.getSize(slider).width * .25, 0));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(calendar, 200);
    expect(tester.getSize(calendar).height, greaterThan(height));
    await tester.tap(find.byKey(const Key('rtl')));
    await tester.pumpAndSettle();
    expect(
      calendar,
      paints
        ..paragraph()
        ..paragraph()
        ..paragraph(),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('controls resize, scale and reverse the live samples', (tester) async {
    await tester.pumpWidget(const TextExample());
    final sample = find.byKey(const ValueKey('sample-0'));
    final first = find.descendant(of: sample, matching: find.byType(text.Text));
    final width = tester.getSize(sample).width;
    final height = tester.getSize(first).height;
    for (final key in ['width', 'scale']) {
      final slider = find.byKey(Key(key));
      await tester.tapAt(tester.getCenter(slider) + Offset(tester.getSize(slider).width * .3, 0));
      await tester.pumpAndSettle();
    }
    expect(tester.getSize(sample).width, greaterThan(width));
    expect(tester.getSize(first).height, greaterThan(height));
    await tester.tap(find.byKey(const Key('rtl')));
    await tester.pumpAndSettle();
    expect(Directionality.of(tester.element(first)), TextDirection.rtl);
    await tester.scrollUntilVisible(find.textContaining('Deferred direction label'), 250);
    expect(find.text('Right to left', findRichText: true), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Multiline'), 250);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow preview can show the full range of examples', (tester) async {
    tester.view.physicalSize = const Size(340, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const TextExample());
    await tester.scrollUntilVisible(find.textContaining('Multiline'), 240);
    expect(tester.takeException(), isNull);
  });
}
