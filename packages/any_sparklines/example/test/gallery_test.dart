import 'package:any_sparklines/any_sparklines.dart';
import 'package:any_sparklines_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the standalone plots include every initial gallery series exactly once', (tester) async {
    await tester.pumpWidget(const MyApp());
    final charts = tester.widgetList<SparklinesChart>(find.byType(SparklinesChart));
    Iterable<List<DataPoint>> series(Iterable<SparklinesChart> plots) =>
        plots.expand((plot) => plot.charts).map((data) => data.toList());

    expect(galleryPlots, hasLength(9));
    expect(series(galleryPlots.values), unorderedEquals(series(charts)));
  });

  testWidgets('tapping the gallery toggles its data in both directions', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    final plot = find.byType(SparklinesChart).first;
    SparklinesChart chart() => tester.widget<SparklinesChart>(plot);
    final initial = chart().charts;
    await tester.tap(plot);
    await tester.pumpAndSettle();
    expect(chart().charts, isNot(equals(initial)));
    await tester.tap(plot);
    await tester.pumpAndSettle();
    expect(chart().charts, equals(initial));
  });
}
