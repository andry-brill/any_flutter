# any_borders

[![pub package](https://img.shields.io/pub/v/any_borders.svg)](https://pub.dev/packages/any_borders) [![CI](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml)

Draw borders that follow the shape of your Flutter widgets. Style each side and corner independently, curve or interrupt an edge, and layer fills, shadows and clipping.

**Beyond [`BoxDecoration`](https://api.flutter.dev/flutter/painting/BoxDecoration-class.html)** · `Dashed borders` · `Gradient strokes` · `Mixed corners` · `Curved sides` · `Custom markers`

![Six borders showing side alignment, mixed corners, layers, gradients, image fills and shadows](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/screenshots/overview.png)

**Any packages** · [any_borders](https://pub.dev/packages/any_borders) · [any_compact_format](https://pub.dev/packages/any_compact_format) · [any_layout](https://pub.dev/packages/any_layout) · [any_sparklines](https://pub.dev/packages/any_sparklines) · [any_text](https://pub.dev/packages/any_text) · [any_timeago](https://pub.dev/packages/any_timeago) · [any_treemap](https://pub.dev/packages/any_treemap)

**License** · [Full terms](https://pub.dev/packages/any_borders/license) · Free for non-commercial use. For commercial use, please become a [sponsor](https://github.com/sponsors/andry-brill).

[Quick start](#quick-start) · [Example](#example) · [Border configuration](#border-configuration) · [Curves and profiles](#curves-and-profiles) · [Dashes](#dashes) · [Breaks and markers](#breaks-and-markers) · [Animation](#animation) · [Extending the package](#extending-the-package)

## Quick start

This version of `any_borders` requires Flutter 3.47.9 or later and Dart `>=3.13.7 <4.0.0`.

Run this command in your Flutter application.

```sh
flutter pub add any_borders
```

Start with `BoxDecoration`. This card clips its child to the inside of
the border so a photo can fill the card without covering the stroke.

```dart
import 'package:any_borders/any_borders.dart';
import 'package:flutter/material.dart'
    hide Border, BoxBorder, BoxDecoration, BoxShape, Decoration, DecorationTween, Shadow;

Widget borderedCard(Widget child) => Container(
  width: 240,
  height: 144,
  clipBehavior: Clip.antiAlias,
  decoration: const BoxDecoration(
    border: BoxBorder(
      sides: Side(width: 6, color: Color(0xFF176067)),
      corners: RoundedCorner(radius: 24),
    ),
    background: Background(color: Color(0xFFD8F3ED)),
    clipBase: ShapeBase.innerBorder,
    shadows: [
      Shadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4)),
    ],
  ),
  child: child,
);
```

The examples use `hide` to avoid clashes with Flutter's built-in types.
If you need both sets of types, import `package:any_borders/any_borders.dart`
with `as borders` and use `borders.BoxDecoration` alongside Flutter's
`BoxDecoration`.

## Example

Compare rounded, beveled and dashed outlines. Tap the examples to see their transitions.

![Arcs, waves, gradient dashes, custom ends and markers, notched corners and a crown changing shape](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/screenshots/overview_2.png)

From the repository root, run the [example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/main.dart) with the following commands.

```sh
fvm install
fvm flutter pub get --enforce-lockfile
cd packages/any_borders/example
fvm flutter run --no-pub -d chrome
```

## Border configuration

Set `sides` once, then override just the edges that differ. This panel has a
thicker bottom edge, a beveled top right and a rounded cutout at the bottom left.

```dart
const panel = BoxDecoration(
  border: BoxBorder(
    sides: Side(width: 3, color: Colors.teal),
    bottom: Side(width: 8, color: Colors.indigo),
    corners: RoundedCorner(radius: 16),
    topRight: BevelCorner(radius: 20),
    bottomLeft: InverseRoundedCorner(radius: 12),
  ),
);
```

| To change | Use |
| --- | --- |
| Shape | `BoxBorder.shape` accepts `BoxShape.rectangle`, `square`, `circle` or `pill`. Use `ratio` for a width-to-height ratio. |
| Side style | The box checks the named edge first, then `horizontal` (top and bottom) or `vertical` (left and right), then `sides`. Each override replaces the whole `Side`. Set both a width and a fill. |
| Stroke position | `Side.alignInside` (default), `alignCenter` or `alignOutside`. Intermediate values from -1 to 1 also work. |
| Size without changing layout | The `offset` values on the decoration, border and selected side add up before ratio fitting. Negative values inset the shape and positive values expand it. Allow space for paint outside the widget. |

### Corners

Use `corners` for all vertices or override one with `topLeft`, `topRight`,
`bottomLeft` or `bottomRight`.
`RoundedCorner.infinity()` gives the largest rounding that fits.
In `RoundedCorner.elliptical(p: 8, n: 24)`, `p` controls the rounding along the
previous edge and `n` along the next. `BevelCorner` and
`InverseRoundedCorner` also have `.elliptical` constructors.

The inner and outer edges follow the shape by default. Set `innerCorners` or
`outerCorners` to style them independently, or use `innerTopLeft` and
`outerTopLeft` for one corner. Rounded and beveled corners also accept a
`CornerConverter` to preserve proportions (`preserveRatio`), keep the specified
dimensions (`equal`) or adapt to adjacent widths (`dynamicRatio`, the default).

### Multiple borders

`BoxDecoration.multi` paints layers in list order. This example insets
a thin gradient border by 8 logical pixels.

```dart
const doubleBorder = BoxDecoration.multi(
  borders: [
    BoxBorder(
      sides: Side(width: 4, color: Colors.indigo),
      corners: RoundedCorner(radius: 20),
    ),
    BoxBorder(
      offset: -8,
      sides: Side(
        width: 2,
        gradient: LinearGradient(colors: [Colors.teal, Colors.indigo]),
      ),
      corners: RoundedCorner(radius: 12),
    ),
  ],
);
```

### Fills, backgrounds, clipping, and shadows

`Side`, `Background` and `Shadow` accept a `color`, a `gradient` or a
`DecorationImage` through `image`. A gradient takes precedence over color.
Images paint first, so use a translucent color or gradient for a tint.

Choose the path for each effect with `Background.shapeBase`,
`Decoration.clipBase` and `Decoration.shadowBase`. For multiple borders,
`primaryBorderIndex` selects the layer that supplies all three paths (default 0).

| `ShapeBase` | Area |
| --- | --- |
| `shapeBorder` (default) | The original shape after offsets and ratio fitting |
| `outerBorder` | Everything up to the outside of the stroke |
| `innerBorder` | The area inside the stroke |
| `zeroBorder` | The shape derived from the outer corners at zero stroke offset |

Set `Container.clipBehavior` to enable child clipping. The default
`Clip.none` leaves the child unclipped.

## Curves and profiles

A profile changes the outline, including its background, clip and shadow.
Set `BoxBorder.profiles` to style one edge, a pair (`horizontal` or
`vertical`) or `all`. Use `StraightProfile()` to cancel an inherited profile.

### Curved sides

Wrap a segment in `SegmentProfile` to curve a whole edge. This example
gives the top an S curve and bows the bottom outward.

```dart
const curved = BoxDecoration(
  border: BoxBorder(
    sides: Side(width: 6, color: Colors.teal),
    corners: RoundedCorner(radius: 14),
    profiles: BoxBorderProfiles(
      top: SegmentProfile(Biarc(
        startTangent: Offset(1, 1),
        endTangent: Offset(1, 1),
      )),
      bottom: SegmentProfile(Arc(bulge: .2)),
    ),
  ),
  background: Background(color: Color(0xFFD8F3ED)),
);
```

- `Line()` is the default straight segment.
- `Arc` draws a circular arc. A `bulge` of 0 is straight and ±1 gives a
  semicircle. `Arc.sweep` takes radians, positive clockwise on screen.
- `Biarc` joins two arcs smoothly. Give it two nonzero tangent vectors
  pointing along the path. Their lengths don't matter. The join stays
  within one side, so it doesn't restart the dash pattern.

Box edges run clockwise from the top left. In a profile, local x follows
the edge and positive y points inward. In a custom decoration, tangents
use the same coordinates as the points.

### Edge profiles

Use `WaveProfile` for a smooth edge that touches the original box.
Leave space for rounded corners with `startClearance` and `endClearance`.

```dart
const receipt = BoxDecoration(
  border: BoxBorder(
    sides: Side(width: 3, color: Colors.indigo),
    corners: RoundedCorner(radius: 12),
    profiles: BoxBorderProfiles(
      bottom: WaveProfile(
        count: 6,
        depth: 8,
        startClearance: 14,
        endClearance: 14,
      ),
    ),
  ),
);
```

For steps or teeth, use `StepsProfile` or `ZigZagProfile`. Both accept
`corners` to soften the turns. All three profiles support `EdgePlacement.inset`
and `outset`. Steps and zigzags also support `center` to alternate across the
edge. For a centered zigzag, `count` is the number of lobes and `firstInside`
sets the first direction.

## Dashes

Set `Side.dash` to repeat a pattern along the fitted outline. Here every
side has the same 18-pixel dashes and 12-pixel gaps between corners.
Only the corner dashes grow to fill the remaining space.

```dart
const dashed = BoxDecoration(
  border: BoxBorder(
    sides: Side(
      width: 6,
      color: Colors.teal,
      dash: Dash(
        pattern: [18, 12],
        cap: DashCap.round,
        flow: DashFlow.solidCorners,
        resizing: {DashResize.corners},
      ),
    ),
    corners: RoundedCorner(radius: 20),
  ),
);
```

`pattern` alternates painted lengths and gaps in logical pixels. Use
positive lengths. The default `DashCap.flat` ends at the cut. Round
caps extend by half the stroke width at each end, so leave enough gap
to keep the dashes separate.

| `DashFlow` | How it places dashes |
| --- | --- |
| `continuous` (default) | Continues across adjacent sides with matching dash settings, even when the fill changes |
| `restartPerSide` | Restarts on each side |
| `fitCorners` | Centers a dash on each corner |
| `solidCorners` | Extends the corner dash to cover the whole turn |

Use `resizing` to choose what can change when fitting whole repeats.

- `{DashResize.dashes}` (default) keeps gaps fixed. `{DashResize.gaps}`
  keeps dashes fixed. Select both to scale them proportionally.
- `continuous` and `restartPerSide` support `phase` to shift the pattern.
  They ignore `DashResize.corners`. Use `resizing: {}` for exact lengths
  if an incomplete final repeat is acceptable.
- `fitCorners` and `solidCorners` ignore `phase` and need at least one
  resize target. Choose `{DashResize.corners}` to put all spare length
  into the corner dashes, or combine it with the other targets.

If there isn't room for a gap, a fitted side can become solid.

## Breaks and markers

### Paired box breaks

Use `BoxBreak.horizontal` for matching gaps on the left and right.
The gap below is centered halfway down the box, with 14 logical pixels
trimmed on each side of the center.

```dart
const ticket = BoxDecoration(
  border: BoxBorder(
    sides: Side(width: 8, color: Color(0xFF176067)),
    corners: RoundedCorner(radius: 20),
    breaks: [
      BoxBreak.horizontal(
        position: .5,
        ends: ZigZagSideEnd.wave(trim: 14, depth: 3),
        marker: SlashMarker.doubleSlash(
          overhang: 4,
          fill: Side(color: Colors.deepOrange),
        ),
      ),
    ],
  ),
  background: Background(color: Color(0xFFD8F3ED)),
);
```

`position` is a fraction of the fitted box height measured from the top.
`BoxBreak.vertical` cuts the top and bottom at a fraction of the width
measured from the left. Breaks and trims cut the paint after dash layout.
The outline, background, clip, shadow and dash phase stay the same.
Use `SlashMarker.doubleSlash(flip: true)` to reverse the slant of the marks.

### Trimming a side

Set `Side.start` and `end` independently. Each trim follows the fitted
side, including its share of the corner.

```dart
const shortened = BoxDecoration(
  border: BoxBorder(
    top: Side(
      width: 8,
      color: Colors.indigo,
      start: RoundedSideEnd(trim: 16),
      end: SlantedSideEnd(trim: 12, depth: 3),
    ),
  ),
);
```

Other cuts include `StraightSideEnd` and `ZigZagSideEnd`. Set the zigzag's
`rounding` from 0 to 1, or use `ZigZagSideEnd.wave` for full rounding.

On a custom outline, split a side at a `Point`. Trim the incoming
side's `end` and the outgoing side's `start`. Set `marker` on the point to
draw a `SlashMarker` or `ZigZagMarker` there, even with unequal trims.
Markers inherit the outgoing fill unless you supply `fill`. Adding a point
can change corner fitting. Use a paired box break to preserve the original
box corners.

Try both approaches in [Curves and breaks](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/curved_borders.dart).

## Animation

Use `DecorationTween` to animate between decorations. This widget bends
the top and bottom edges as it transitions from [`panel`](#border-configuration)
to [`curved`](#curved-sides).

```dart
Widget animatedPanel() => TweenAnimationBuilder<Decoration>(
  tween: DecorationTween(begin: panel, end: curved),
  duration: const Duration(milliseconds: 600),
  builder: (context, decoration, child) => DecoratedBox(
    decoration: decoration,
    child: child,
  ),
  child: const SizedBox(width: 240, height: 144),
);
```

Layers and points pair by index. Keep the same starting point, traversal
direction and point count for a smooth morph. Lines can transition to arcs
and biarcs. For a biarc, tangent angles interpolate relative to the line
joining the endpoints. If a bend would cross another side or cannot be
constructed, that frame uses the nearer endpoint outline. Different point
counts also cause the outline to switch halfway through.

To turn a square into a triangle, put two consecutive points of the target
at the same position. All four points participate in the animation. When
points coincide, the last in traversal order supplies the corner, marker
and outgoing side, including across the closing join.

## Extending the package

| Rounded crown | Ticket | Cut gem |
| --- | --- | --- |
| ![Crown with rounded points](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/rounded_crown.png) | ![Ticket with inset edges](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/alignment_ticket.png) | ![Gem with different stroke alignments](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/alignment_gem.png) |

See the [ticket and gem decorations](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/alignment_figures.dart)
for examples with changing widths and alignments along a straight edge.

### Custom decorations

Extend `Decoration` to define a new outline. Return points in order from
`buildPoints`. Each point owns the corner at its position and the side and
segment leading to the next point. The last point connects back to the first.

```dart
class DiamondDecoration extends Decoration {
  const DiamondDecoration({super.border, super.background, super.offset});

  @override
  List<Point> buildPoints(
    Rect bounds,
    TextDirection? textDirection,
    Border border,
    List<double> sideOffsets,
  ) {
    final side = border.sides.copyWith(offset: sideOffsets.single);
    return [
      point(bounds.topCenter, border: border, side: side),
      point(bounds.centerRight, border: border, side: side),
      point(bounds.bottomCenter, border: border, side: side),
      point(bounds.centerLeft, border: border, side: side),
    ];
  }
}

const diamond = DiamondDecoration(
  border: Border(
    sides: Side(width: 5, color: Colors.indigo),
    corners: RoundedCorner(radius: 12),
  ),
);
```

- `bounds` already includes offsets and ratio fitting. Pass `border` to
  `point` for defaults, and carry the current `sideOffsets` into each side
  so animations use the right values.
- `Border` has one shared side. For several independent sides, expose
  them in a stable order with `resolvedSides` and override `adjustBounds` to
  place them. Override `sideOffsetsForBorder` if you use a different order.
- Use `segment`, `shape`, `inner`, `outer` or `marker` on `point` to customize a
  single vertex. Keep settings and collections immutable. Include any extra
  fields in `==` and `hashCode` so the decoration cache can distinguish them.

### Custom edge profiles

Extend `EdgeProfile` to change one edge of a box. Return only the
interior points in local coordinates and pass the supplied side through.
This profile adds a V-shaped notch at the center of the top edge.

```dart
class NotchProfile extends EdgeProfile {
  final double depth;
  const NotchProfile(this.depth);

  @override
  List<Point> buildPoints(double length, Side side) {
    final points = [
      Offset(length * .4, 0),
      Offset(length * .5, depth),
      Offset(length * .6, 0),
    ];
    return [
      for (final p in points)
        Point(point: p, shape: const RoundedCorner(), side: side),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is NotchProfile && other.depth == depth;

  @override
  int get hashCode => depth.hashCode;
}

const notched = BoxDecoration(
  border: BoxBorder(
    sides: Side(width: 4, color: Colors.indigo),
    profiles: BoxBorderProfiles(top: NotchProfile(12)),
  ),
);
```

To curve the segment from the starting box corner to the first interior
point, also implement `WholeEdgeProfile` and override `firstSegment`.

### Custom ends and markers

- Extend `SideEnd` and implement `copyWith` and `buildSegments`. Return a
  connected chain of segments from `frame.outer` to `frame.inner` using
  `CornerSegment`. Use `frame.isStart` to orient an asymmetric cut.
- Extend `Marker` and implement `buildPath` to return a filled `Path`.
  Size it with `frame.width` or `frame.gap`. In `frame.at(x, y)`, the origin
  is the center of the stroke, x follows the side and y points inward.

See [NotchedSideEnd and DotMarker](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/curved_borders.dart) for
complete implementations. Override `lerpTo` to animate custom settings.

### Custom corners

Use your own corner wherever you would use `RoundedCorner`. The
[NotchCorner example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/custom_corner.dart) covers straight
and curved sides.

1. Extend `Corner` with immutable settings, `copyWith` and `lerpTo`.
   Return your provider from `geometry`.
2. Extend `CornerGeometry`. Use `resolve` for the shape and `buildBoundary`
   for the inner and outer edges. Override `buildReversal` to customize a
   180° turn.
3. For curved sides, implement `CurvedCornerGeometry.fitCurved`. Return
   a `CornerFit` with the corner and the distance consumed on each side,
   or `null` to retry with a smaller corner.

## Extras

Import `extras.dart` for `TabDecoration`. It uses `BoxBorder` and
the two bottom corners control the tab feet. Set `offsetOutward: false` to
keep them inside the box. Inset feet share up to half the width so the
tab body stays visible. Edge profiles and paired breaks apply only to
`BoxDecoration`.

```dart
import 'package:any_borders/extras.dart';

const tab = TabDecoration(
  border: BoxBorder(
    sides: Side(width: 4, color: Colors.teal),
    corners: RoundedCorner(radius: 16),
  ),
  background: Background(color: Color(0xFFD8F3ED)),
);
```

| Inside | Center | Outside |
| --- | --- | --- |
| ![Inside tab border](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/tab_inside.png) | ![Centered tab border](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/tab_middle.png) | ![Outside tab border](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_borders/test/goldens/tab_outside.png) |

## Working with paths and canvas

### Inspecting geometry

Use `points` to read the vertices you supplied. Use `buildContour` to
inspect the primary layer after fitting, or `buildContours` for all layers.
This finds the halfway point along the top curve between the corner contacts.

```dart
Offset topMidpoint(Size size) {
  final contour = curved.buildContour(size, TextDirection.ltr);
  final top = contour.segmentAt(0);
  final trims = contour.trimsAt(0);
  final visible = top.range(trims.start, top.length - trims.end);
  return visible.pointAtDistance(visible.length / 2);
}
```

- `segmentAt` returns the full side. `trimsAt` reports the length consumed by
  each corner, independent of paint trims.
- `range` extracts a subcurve by distance. `offset` returns a parallel curve,
  or `null` if an arc would collapse.
- Inspect `shapeCorners`, `outerCorners` and `innerCorners` for contact points
  and tangents. Use `contour.pathFor(ShapeBase.innerBorder)` for a Flutter
  `Path`. See the [corner inspector](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/corner_inspector.dart).

### Repeated painting

Decorations cache contours by size and text direction by default. Set
`enableCache: false` to opt out. For many copies on a canvas, call
`resolveRenderer` once and reuse the recording across frames.

```dart
DecorationRenderer recordBadge() => diamond.resolveRenderer(
  const ImageConfiguration(size: Size(64, 64), textDirection: TextDirection.ltr),
);

void paintBadges(Canvas canvas, DecorationRenderer renderer) {
  for (var i = 0; i < 5; i++) {
    renderer.paint(canvas, Offset(i * 72.0, 0));
  }
}
```

Call `renderer.dispose()` when finished or before replacing it after a
decoration or configuration change. For images, pass `onChanged` to
`resolveRenderer` to request a repaint when a frame loads.
See the [repeated painting example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/example/lib/repeated_borders.dart).

## How the core works

Each border layer defines a contour. Profiles and corners change its
geometry. Dashes, trims, breaks and markers affect the paint on that contour.

```mermaid
flowchart TB
  Decoration["Decoration or BoxDecoration"] --> Bounds["Apply offsets and fit the ratio per layer"]
  Border["Border or BoxBorder"] --> Bounds
  Bounds --> Points["Point list<br/>Sides, segments, corners and markers"]
  Profiles["Box edge profiles"] --> Points
  Tween["DecorationTween"] -.->|Interpolate| Points
  Points --> Contour["Contour<br/>Merge coincident points and fit corners"]
  Corners["CornerGeometry"] --> Contour
  Contour --> Paths["Primary layer paths"]
  Contour --> Regions["Regions<br/>Border fills and marker overlays"]
  Effects["Dashes, trims and box breaks"] --> Regions
  Paths --> Clip["Child clip"]
  Paths --> Background["Background and shadows"]
  Background --> Painter["BoxPainter"]
  Regions --> Painter
  Painter --> Canvas["Flutter Canvas"]
```

---

[Changelog](https://github.com/andry-brill/any_flutter/blob/main/packages/any_borders/CHANGELOG.md) · [Source](https://github.com/andry-brill/any_flutter/tree/main/packages/any_borders) · [Report an issue](https://github.com/andry-brill/any_flutter/issues) · [Full collection](https://github.com/andry-brill/any_flutter)
