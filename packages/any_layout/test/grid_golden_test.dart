// Adapted from flutter_layout_grid (Scott Hyndman). See goldens/LICENSE.
import 'package:any_layout/any_layout.dart' as layout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Piet screenshot test', (tester) async {
    await _expectGrid(tester, _piet, 'piet.png');
  });

  testWidgets('neighboring cells share borders across a two-column span', (tester) async {
    await _expectGrid(tester, _sharedBorders(), 'shared_borders.png');
  });
}

Future<void> _expectGrid(WidgetTester tester, Widget scene, String file) async {
  // Preserve the original 800 x 600 logical viewport at three pixels per unit.
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(2400, 1800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(WidgetsApp(color: Colors.white, debugShowCheckedModeBanner: false, builder: (_, _) => scene));
  await expectLater(find.byType(WidgetsApp), matchesGoldenFile('goldens/$file'));
}

const _red = ColoredBox(color: Color(0xffc73232));
const _mustard = ColoredBox(color: Color(0xffd7aa22));
const _blue = ColoredBox(color: Color(0xff1553be));
const _grey = ColoredBox(color: Color(0xffcfd4e0));

const _piet = ColoredBox(
  color: Color(0xff242830),
  child: layout.Grid(
    columnGap: 12,
    rowGap: 12,
    columns: [
      layout.Track.fr(1),
      layout.Track.fr(3.5),
      layout.Track.fr(1.3),
      layout.Track.fr(1.3),
      layout.Track.fr(1.3),
    ],
    rows: [layout.Track.fr(1), layout.Track.fr(.3), layout.Track.fr(1.5), layout.Track.fr(1.2)],
    children: [
      layout.GridPlacement(columnStart: 1, rowStart: 1, rowSpan: 2, child: _red),
      layout.GridPlacement(columnStart: 1, rowStart: 3, rowSpan: 2, child: _mustard),
      layout.GridPlacement(columnStart: 2, rowStart: 1, rowSpan: 4, child: _red),
      layout.GridPlacement(columnStart: 3, rowStart: 1, columnSpan: 3, child: _blue),
      layout.GridPlacement(columnStart: 3, rowStart: 2, columnSpan: 3, rowSpan: 2, child: _mustard),
      layout.GridPlacement(columnStart: 3, rowStart: 4, child: _grey),
      layout.GridPlacement(columnStart: 4, rowStart: 4, child: _blue),
      layout.GridPlacement(columnStart: 5, rowStart: 4, child: _mustard),
    ],
  ),
);

// Share a fixed track at each edge so both boxes paint the same border.
Widget _sharedBorders() {
  const border = layout.Track.px(5), fill = layout.Track.fr(1);
  Widget cell(Color color) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(border: Border.all(width: 5)),
    child: ColoredBox(color: color),
  );
  return layout.Grid(
    columns: const [border, fill, border, fill, border, fill, border],
    rows: const [border, fill, border, fill, border],
    children: [
      layout.GridPlacement(columnStart: 1, rowStart: 1, columnSpan: 3, rowSpan: 3, child: cell(Colors.red)),
      layout.GridPlacement(columnStart: 3, rowStart: 1, columnSpan: 3, rowSpan: 3, child: cell(Colors.green)),
      layout.GridPlacement(columnStart: 5, rowStart: 1, columnSpan: 3, rowSpan: 3, child: cell(Colors.blue)),
      layout.GridPlacement(columnStart: 1, rowStart: 3, columnSpan: 5, rowSpan: 3, child: cell(Colors.purple)),
    ],
  );
}
