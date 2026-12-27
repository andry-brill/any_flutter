import 'package:any_borders/any_borders.dart';
import 'package:any_borders_example/curved_borders.dart';
import 'package:any_borders_example/demo_palette.dart';
import 'package:any_borders_example/main.dart';
import 'package:material_ui/material_ui.dart' hide Decoration, BoxDecoration, DecorationTween;

Future<Map<String, Widget>> screenshots(
  BuildContext context,
  Widget Function(int, List<(String, Widget)>) gallery,
) async {
  await Future.wait([
    for (final image in [marbleBlue, marbleGreen]) precacheImage(image.image, context),
  ]);
  final samples = {for (final item in examples().whereType<E>()) item.title: item};

  Widget shape(Decoration decoration, {double scale = 1, double width = 200, double height = 100}) => Transform.scale(
    scale: scale,
    child: Container(width: width, height: height, decoration: decoration),
  );

  const blue = Side(color: DemoColors.blue, width: 9, align: Side.alignCenter);
  const marker = SlashMarker.doubleSlash(overhang: 6, width: 3, fill: Side(color: DemoColors.green));
  const curve = Biarc(startTangent: Offset(1, -1.3), endTangent: Offset(1, -1.3));
  final thumb = curvedBox(
    curve,
    blue.copyWith(
      dash: const Dash(pattern: [18, 14], cap: DashCap.round),
    ),
    const RoundedSideEnd(trim: 20),
    marker,
  );
  final crown = samples['Crown']!;
  final shadow = buildShadows(
    colors: [DemoColors.blueTint],
    images: [],
    spreadRadius: const Offset(4, 4),
    shadowOffset: const Offset(8, 8),
    blurRadius: 5,
  ).first;
  return {
    'screenshot': gallery(1, [('', shape(thumb, scale: 2.85, height: 142))]),
    'overview': gallery(2, [
      ('Side alignment', shape(samples['Side alignment\nLTRB(in:center:out:center)']!.begin)),
      ('Mixed corners', shape(samples['Mixed corners']!.begin)),
      ('Layered edges', shape(samples['Multi']!.begin)),
      ('Gradient fill', shape(samples['Gradient steps']!.begin)),
      ('Clipped images', shape(samples['Images']!.end, height: 92)),
      ('Soft shadow', shape(shadow.end)),
    ]),
    'overview_2': gallery(2, [
      ('Circular arc', shape(curvedBox(const Arc(bulge: .2), blue, const StraightSideEnd(trim: 0), null), height: 86)),
      ('Wave profile', shape(samples['Bounded waves']!.end)),
      ('Gradient dashes', shape(samples['Gradient dash']!.begin)),
      ('Custom ends and markers', shape(curvedBox(curve, blue, const NotchedSideEnd(trim: 18), marker))),
      ('Custom corners', shape(samples['NotchCorner']!.begin)),
      (
        'Shape transition',
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final decoration in [crown.begin, crown.end])
              SizedBox(
                width: 126,
                child: FittedBox(
                  child: Padding(padding: const EdgeInsets.all(24), child: shape(decoration)),
                ),
              ),
          ],
        ),
      ),
    ]),
  };
}
