import 'package:any_borders_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the full gallery scrolls horizontally on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    final tile = find.byType(E).first;
    final start = tester.getTopLeft(tile);
    await tester.drag(tile, const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(tile).dx, lessThan(start.dx));
    expect(find.byTooltip('Curves and breaks'), findsOneWidget);
  });
}
