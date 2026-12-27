import 'package:any_sparklines/any_sparklines.dart';
import 'package:any_sparklines_site/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('chart controls remain usable on a narrow screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    final plot = find.byType(SparklinesChart).first;
    expect(tester.widget<SparklinesChart>(plot).animate, isTrue);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(tester.widget<SparklinesChart>(plot).animate, isFalse);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(tester.widget<SparklinesChart>(plot).crop, isFalse);
  });
}
