# any_borders

[![Tests](https://github.com/andry-brill/a-borders/actions/workflows/test.yml/badge.svg)](https://github.com/andry-brill/a-borders/actions/workflows/test.yml)

A Flutter package for custom shapes and layered borders with per-side widths and alignment, independent inner and outer corners, and pre-fit bounds offsets. Combine solid colors, gradients, images, shadows, and clipping, animate between decorations, or extend the library with your own shapes and corner geometry.

![App Screenshot](https://raw.githubusercontent.com/andry-brill/a-borders/main/example/web/screenshot.png)

> You might also like my other packages: [any_compact_format](https://pub.dev/packages/any_compact_format), [any_sparklines](https://pub.dev/packages/any_sparklines), [any_timeago](https://pub.dev/packages/any_timeago), and [any_treemap](https://pub.dev/packages/any_treemap).

## Quick start

Add `any_borders` to your dependencies:

```sh
flutter pub add any_borders
```

```dart
import 'package:any_borders/any_borders.dart';
import 'package:flutter/material.dart';
```

Use `AnyBoxDecoration` anywhere Flutter accepts a `Decoration`:

```dart
Container(
  width: 180,
  height: 96,
  decoration: const AnyBoxDecoration(
    border: AnyBoxBorder(
      sides: AnySide(
        color: Color(0xFF2E685F),
        width: 12,
        align: AnySide.alignCenter,
      ),
      corners: RoundedCorner(radius: 24),
    ),
    background: AnyBackground(color: Color(0xFF85AEA8)),
  ),
)
```

For repeated canvas drawing, use
[`resolveRenderer`](#repeated-painting) to record a decoration once and paint it
at many positions, including under animated canvas rotations.

## How the core works

`AnyDecoration` describes an outline as points and border settings. The generic
engine resolves local corner geometry, assembles filled regions, and passes them
to the painter. Each corner selects its geometry provider; core code depends on
the shared contract and never imports concrete corner implementations.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  subgraph Execution[" "]
    direction TB
    subgraph Core["Generic geometry"]
      Tween["AnyDecorationTween<br/>interpolate decoration settings"]
      Prepared["Prepared contour transitions (internal)<br/>reuse endpoint preparation across frames"]
      Contour["AnyContour<br/>normalize sources; resolve requested boundaries lazily"]
      Frame["AnyCornerFrame<br/>rays, normals, winding and shifted vertex"]
      API["AnyCornerGeometry<br/>sizing, source, boundary and transition contracts"]
      Resolved["AnyResolvedCorner<br/>canonical AnyCornerSegments, extents, traits and provider state"]
      Assembly["AnyContour region assembly<br/>whole-contour checks; direct or general construction"]
      Regions["AnyRegions<br/>filled paths paired with fills"]
      %% Invisible parallel links keep the main flow in one reading column.
      Tween ~~~ Prepared ~~~ Contour ~~~ Frame ~~~ API ~~~ Resolved ~~~ Assembly ~~~ Regions
      Tween -.-> Prepared --> Contour --> Frame --> API --> Resolved --> Assembly --> Regions
      Tween ~~~ Prepared ~~~ Contour ~~~ Frame ~~~ API ~~~ Resolved ~~~ Assembly ~~~ Regions
      Prepared -.-|optional transition specialization| API
    end
    Painter["Decoration BoxPainter<br/>effects, fill coverage and ordered border layers"]
    Canvas["Flutter Canvas"]
    Regions ~~~ Painter ~~~ Canvas
    Regions --> Painter --> Canvas
    Regions ~~~ Painter ~~~ Canvas
    Contour -->|selected background, clip and shadow paths| Painter
  end

  subgraph Settings[" "]
    direction TB
    Border["AnyBorder / AnyBoxBorder<br/>side, corner, ratio and offset settings"]
    Decoration["AnyDecoration / AnyBoxDecoration<br/>adjust bounds; fit ratio; build points for each border"]
    Points["AnyPoint<br/>displaced vertex, outgoing AnySide and corner settings"]
    Corner["AnyCorner<br/>immutable settings; geometry getter"]
    Border --> Decoration --> Points -.-> Corner
    subgraph Providers["Implementations"]
      direction TB
      CornerTypes["RoundedCorner<br/>BevelCorner<br/>InverseRoundedCorner<br/>Custom corner"]
      GeometryTypes["RoundedCornerGeometry<br/>BevelCornerGeometry<br/>InverseRoundedCornerGeometry<br/>Custom geometry provider"]
      CornerTypes -.->|geometry getter selects corresponding provider| GeometryTypes
    end
    Corner -.->|implemented by| CornerTypes
    Cache["AnyDecorationCache<br/>reuse contour lists by decoration, size and direction"]
    Fills["AnyFill<br/>shared by AnySide, AnyBackground and AnyShadow"]
    GeometryTypes ~~~ Cache ~~~ Fills
  end

  Tween -.-> Decoration
  Points --> Contour
  API -.-|implemented by| GeometryTypes
  Contour -.- Cache
  Fills -.-> Painter

  style Execution fill:none,stroke:none
  style Settings fill:none,stroke:none
```

Read each column from top to bottom. Solid arrows show construction and data flow;
dotted links show configuration, provider implementations, and reuse.
Frames, edge allocation, curve mathematics,
contour checks, region assembly, and painting are fixed shared mechanics.
Providers supply local corner behavior through the contract; there is no
registration step or configurable optimization pipeline.

## Border configuration

`AnyBorder` supplies defaults for a decoration's points. `AnyBoxBorder` adds
per-edge and per-corner settings for rectangular outlines.

| Setting | Meaning | Box-specific overrides |
| --- | --- | --- |
| `sides` | Default edge width, alignment, offset, and fill | `left`, `top`, `right`, `bottom`; `horizontal` falls back for top/bottom, `vertical` for left/right |
| `corners` | Source shape corners | `topLeft`, `topRight`, `bottomRight`, `bottomLeft` |
| `outerCorners` | Optional independently authored outer boundary | `outerTopLeft`, `outerTopRight`, `outerBottomRight`, `outerBottomLeft` |
| `innerCorners` | Optional independently authored inner boundary | `innerTopLeft`, `innerTopRight`, `innerBottomRight`, `innerBottomLeft` |
| `ratio` | Width/height ratio fitted inside offset-adjusted bounds | `shape` offers `AnyBoxShape.rectangle`, `square`, `circle`, and `pill` presets |
| `offset` | Signed pre-fit bounds adjustment, added to the decoration's offset | Applies to every edge of this layer |

An omitted inner or outer corner derives independently from the normalized
source shape. An explicit override affects only its own boundary. `circle` and
`pill` use infinite rounded source dimensions; `circle` and `square` set ratio 1.

`AnySide` describes the edge from one point to the next. Its `width` is the
thickness; `align` ranges from `alignInside` (`-1`, the default), through
`alignCenter` (`0`), to `alignOutside` (`1`). Inside and outside distances are
`width * (1 - align) / 2` and `width * (1 + align) / 2` respectively.

```dart
const AnyBoxDecoration(
  border: AnyBoxBorder(
    sides: AnySide(color: Color(0xFF2E685F), width: 8),
    top: AnySide(color: Color(0xFF2E685F), width: 16),
    right: AnySide(color: Color(0xFF2E685F), width: 24),
    corners: RoundedCorner(radius: 20),
    outerTopLeft: BevelCorner(radius: 28),
  ),
  background: AnyBackground(color: Color(0xFF85AEA8)),
)
```

### Curved sides

Each `AnyPoint.segment` runs to the next active point, including the closing
edge. The default is `const AnyLine()`. For a box, wrap the segment in
`AnySegmentProfile`. A biarc has one side, one width, and one pair of endpoint
corners. Its internal join shares a tangent and never starts a new dash pattern.

```dart
const decoration = AnyBoxDecoration(
  border: AnyBoxBorder(
    sides: AnySide(width: 8, color: Color(0xff005d62)),
    corners: RoundedCorner(radius: 14),
    profiles: AnyBoxBorderProfiles(
      top: AnySegmentProfile(AnyBiarc(
        startTangent: Offset(1, 1),
        endTangent: Offset(1, 1),
      )),
      bottom: AnySegmentProfile(AnyArc(bulge: .2)),
    ),
  ),
);
```

- `AnyArc.sweep(radians)` turns clockwise for positive sweeps in Flutter
  screen coordinates. Equivalently, `bulge = tan(sweep / 4)`. A bulge of
  zero gives a line and ±1 gives a semicircle. Use two distinct points with
  `AnyArc(bulge: 1)` on both outgoing sides for a complete disk.
- `AnyBiarc` takes two nonzero directions pointing along the path. Magnitudes
  are ignored. In a box profile, local x follows the edge and local y points
  inward. In a custom contour, both use the contour coordinate system.
  The balanced solution can reduce to a line or one arc. Invalid directions
  that would require a reversing joint or a piece over half a turn throw
  `ArgumentError`. Add an intermediate point to specify a more complex path.
- A custom `AnyEdgeProfile` can return points with curved outgoing segments.
  Implement `AnyWholeEdgeProfile.firstSegment` to set the segment from the
  initial box vertex too.

### Dashes, side ends and markers

```dart
const ticket = AnyBoxDecoration(
  border: AnyBoxBorder(
    sides: AnySide(
      color: Color(0xff005d62),
      width: 8,
      dash: AnyDash(
        pattern: [18, 10],
        cap: AnyDashCap.round,
        flow: AnyDashFlow.solidCorners,
        resizing: {DashResize.corners},
      ),
    ),
    corners: RoundedCorner(radius: 16),
    breaks: [
      AnyBoxBreak.horizontal(
        position: .5,
        ends: ZigZagSideEnd(trim: 15, depth: 3),
        marker: SlashMarker.doubleSlash(overhang: 4),
      ),
    ],
  ),
);
```

Dash entries alternate paint and space in logical pixels. Use positive finite
lengths. An odd list repeats twice per cycle. Positive phase advances into
the pattern. The default flat caps end at each cut. Round caps extend by
half the local width. Equal patterns continue over adjacent sides, including
their fitted corner pieces. When a round cap crosses a corner, each side
paints its portion with its own fill. A break also cuts any caps that reach
it from the adjacent side.

Choose `AnyDash.flow` to control where the dashes land.

- `AnyDashFlow.continuous` (default) fits whole repeats across matching
  sides, including changes of fill. A closed run starts at the first
  side's paint split and joins at the same phase.
- `AnyDashFlow.restartPerSide` fits each authored edge separately and
  restarts at the requested phase.
- `AnyDashFlow.fitCorners` reserves half the first dash on each side of
  a corner. For `[18, 14]`, each edge contributes at least 9 pixels per end.
- `AnyDashFlow.solidCorners` increases those reservations as needed to
  cover the entire fitted turn.

`AnyDash.resizing` selects which lengths can change. The default
`{DashResize.dashes}` adjusts painted intervals and keeps the gaps fixed.
Use `{DashResize.gaps}` for fixed dash lengths, or select both to scale
them proportionally. For example, a circle with a 50 pixel radius and
pattern `[18, 14]` fits ten repeats with dashes of about 17.42 pixels
and 14 pixel gaps by default.

The two phase-based flows ignore `DashResize.corners`. Pass `resizing: {}`
to keep exact lengths, even if the last repeat is incomplete. When fitting,
one full cycle of the original phase advances one fitted repeat.

The two corner flows ignore `phase` and require a nonempty set. Choose
`{DashResize.corners}` to keep both interior dashes and gaps exact and
split spare length equally between the two ends. When combined with other
targets, the corner portions share extra length proportionally. They never
shrink below the reserved coverage.

If the selected targets cannot fit a usable gap, a fitted edge is solid.
A biarc joint or a vertex generated by a box profile stays within its edge.
Explicit breaks still cut through corner dashes. Keep the pattern list
and resizing set immutable while the decoration is in use.

#### Trimming a side

Set `AnySide.start` and `AnySide.end` independently. Each `AnySideEnd` combines a
trim distance and the shape of the exposed end. A null end or zero trim
preserves the join. Use `copyWith(clearStart: true)` or `clearEnd: true` to
remove an end. Both trims are measured in logical pixels along the fitted
side, including the portions of the adjoining corners it owns. A trim on a
box edge profile applies once across the whole edge. If the trims consume
the entire side, its paint disappears.

To split a custom contour, put a point at the split. For example, these
two consecutive points in `buildPoints` leave a nominal 12 pixel opening
centered on the top edge. The next point is at `bounds.topRight`.

```dart
const cut = ZigZagSideEnd.wave(trim: 6, depth: 2);
final first = point(bounds.topLeft,
    border: border, side: border.sides.copyWith(end: cut));
final middle = point(bounds.topCenter,
    border: border,
    shape: const RoundedCorner(),
    marker: const SlashMarker.doubleSlash(overhang: 3),
    side: border.sides.copyWith(start: cut));
```

Adding a vertex affects corner fitting and per-side dash layout. The trims
themselves leave the contour, clip, shadow, fill bounds and dash phase intact.
The renderer applies cuts after dash layout, including round caps coming
from adjacent sides.

Choose `StraightSideEnd`, `SlantedSideEnd`, `RoundedSideEnd` or
`ZigZagSideEnd`. A rounded end reaches into the gap by up to half the local
width, limited by its trim. The zigzag's `rounding` ranges from 0 (sharp)
to 1 (smooth). `ZigZagSideEnd.wave()` sets it to 1.

#### Markers and paired box breaks

An `AnyPoint.marker` stays at the resolved join even with unequal trims or
no trims. A marker on a rounded join follows the boundary shared by both
side fills. Use `SlashMarker()` for a single slash, `SlashMarker.doubleSlash()`
for a pair, `SlashMarker(count: 3)` for three strokes or `ZigZagMarker()`
for a bent stroke. An `AnySideFrame` maps local coordinates with `at(x, y)`.
The x axis follows the contour, and y runs
from the outside toward the inside of the border. Markers inherit the
outgoing fill by default and can specify their own `fill`. With zero
`overhang` a point marker is clipped to both adjacent uncut sides.

`AnyBoxBreak.horizontal` places paired cuts on the left and right at the
same fitted y coordinates. `AnyBoxBreak.vertical` cuts the top and bottom at
matching x coordinates. Position is a fraction of the fitted box height or
width. The same `ends` descriptor applies to both cuts, so a trim of 15 on
each end gives a nominal 30 pixel gap along that axis. A straight gap of 30
uses `ends: StraightSideEnd(trim: 15)`. Overlapping gaps merge. Box breaks
leave the original vertices intact.

Open **Curves and breaks** in the [example](example/lib/curved_borders.dart)
to compare paired box breaks with independent trims on either side of an
authored point. The same example implements `NotchedSideEnd` and `DotMarker`
using only public APIs.

#### Custom ends and markers

Extend `AnySideEnd` and implement `copyWith` and `buildSegments`. Return
a finite, connected chain from `frame.outer` to `frame.inner`. The renderer
handles reversed traversal and cuts through round dashes. `frame.isStart`
identifies the beginning of a painted section even when the renderer is
subtracting the gap. To shift the contacts, override `boundaryOffsets`.
Both offsets follow contour traversal. The engine limits them to the
available room, then passes the shifted contacts to `buildSegments`.

Extend `AnyMarker` and implement `buildPath` to supply a filled path in contour
coordinates. The renderer resolves the fill and clips the path to the requested
overhang. A marker can read the combined trims from `frame.gap`.

For both classes, use immutable settings, value equality and consistent hash
codes for the decoration cache. Override `validate` to check extra fields and
call `super.validate()`. Override `lerpTo` for matching types to interpolate
their settings. Across different end types the trim continues to interpolate
and the style switches halfway. A missing end animates from or to zero trim.
Different marker types switch halfway.

### Edge profiles

`AnyBoxBorder.profiles` can also expand the fitted edges of `AnyBoxDecoration`
into steps or zigzags before corner and contour construction. Each
generated segment inherits that edge's resolved `AnySide`, including its offset
metadata. Profiles affect the shape used by backgrounds, clipping, and shadows.

```dart
const AnyBoxDecoration(
  border: AnyBoxBorder(
    sides: AnySide(color: Color(0xFF2E685F), width: 4),
    corners: RoundedCorner(radius: 10),
    profiles: AnyBoxBorderProfiles(
      vertical: AnyStepsProfile(
        count: 4,
        depth: 16,
        startClearance: 12,
        endClearance: 12,
        corners: RoundedCorner.infinity(),
      ),
      left: AnyStraightProfile(), // Override the vertical fallback.
      bottom: AnyZigZagProfile(count: 6, depth: 8),
    ),
  ),
  background: AnyBackground(color: Color(0xFF85AEA8)),
)
```

`AnyBoxBorderProfiles` resolves top/right/bottom/left using the specific edge,
then `horizontal` or `vertical`, then `all` (straight by default). Null inherits;
`AnyStraightProfile()` explicitly keeps an edge straight. Profiles are per border
layer and apply to `AnyBoxDecoration`; other decoration builders opt in themselves.

`AnyStepsProfile` creates rectangular notches, each occupying half a repeat with
quarter-repeat gaps at the two ends. `AnyZigZagProfile` creates triangular teeth.
Both accept a positive `count`, finite nonnegative `depth`, and optional
`startClearance`/`endClearance` in logical units. Explicit clearances must be finite
and nonnegative. Clearance is measured clockwise: top left-to-right,
right top-to-bottom, bottom right-to-left, and left bottom-to-top. Placement defaults
to `AnyEdgePlacement.inset`; `outset` protrudes beyond the original edge. Depth is
not clamped to the box size, so choose it to avoid crossing opposing edges.
For waves centered on the original edge, use `AnyZigZagProfile` with
`placement: AnyEdgePlacement.center` and rounded profile corners.
For centered zigzags, `count` is the number of **alternating lobes**, not pairs.
`firstInside: true` (the default) starts inward; false starts outward. Odd counts
end in the same direction as they start, even counts in the opposite direction.
Each unrounded lobe reaches half the depth inward or outward.

Null zigzag clearances select automatic spacing. For centered placement, each
automatic end reserves one lobe width, which is half a full wave. With both ends
automatic, `lobeWidth = sideLength / (count + 2)`. Explicit values, including zero,
override this independently at each end. Non-centered zigzags and steps retain
zero automatic clearance.

```dart
AnyZigZagProfile(
  count: 7,
  depth: 24,
  placement: AnyEdgePlacement.center,
  firstInside: true,
  corners: RoundedCorner.infinity(),
  // Automatic half-wave clearance at each end.
)
```

Centered zigzags fit infinite rounded corners to a common radius that allows
rounded entry/exit transitions as well as equal-sized alternating peaks. The fit
is recomputed during compatible animations, including depth changes and saved
tween retargeting. Finite radii and other corner types use normal corner fitting.
Centered steps also alternate between half-depth levels, with vertical transitions
at the repeat boundaries and midpoints and quarter-repeat straight end leads.

Generated `corners`, `outerCorners`, and `innerCorners` are independent of the
four box corners. Null generated boundary overrides derive from the profile's
source corners. Infinite rounded corners produce the largest fitting circular
fillets, potentially leaving straight segments; they do not promise a sine wave.
Clearance preserves straight leads but corner normalization may still reduce
large box or profile corners to fit the available edges.

Zero depth or clearance consuming the full edge produces a straight edge.
Fixed point counts/order support the existing decoration tween. Changing repeat
count, switching to centered placement, collapsing to straight, or adding/removing
zigzag clearance vertices can change topology and use its midpoint fallback.
Profile placement and depth do not change widget layout or add padding.

Custom profiles extend `AnyEdgeProfile` and implement
`List<AnyPoint> buildPoints(double length, AnySide side)`. Return only interior
vertices in traversal order, with local x along the edge and positive local y
inward. The box maps them onto each side and retains its own endpoint corners.
Forward the supplied side and implement deterministic construction and value
equality/hashing. The gradient examples demonstrate sharp-to-rounded steps and
zigzags using this same contour pipeline.

### Waves that touch the rectangle

Use `AnyWaveProfile` for a smooth edge whose crests touch the original
rectangle. Each trough reaches the requested `depth`. Repeats join with
matching tangents at the crest and trough.

```dart
const AnyBoxBorder(
  sides: AnySide(color: Color(0xFF386A64), width: 3, align: AnySide.alignInside),
  corners: RoundedCorner(radius: 16),
  profiles: AnyBoxBorderProfiles(
    horizontal: AnyWaveProfile(
      count: 7, depth: 5, startClearance: 16, endClearance: 16,
    ),
    vertical: AnyWaveProfile(
      count: 3, depth: 5, startClearance: 16, endClearance: 16,
    ),
  ),
)
```

The **Bounded waves** shadow example uses this configuration. Set the clearances
to at least the box corners' edge contacts (16 for these quarter-circles), so the
waves join the rounded corners tangentially. Inside alignment keeps the painted
border within the same bounds; shadows may extend beyond them. Profile crests
are exact contacts with the source edge, and troughs reach exactly `depth`.
The source curves stay inside that envelope without clipping or overshoot.
Shallow repeats consist of circular fillets. When depth exceeds a half-repeat's
width, the fit stretches the fillets vertically to avoid backwards loops.
Placement defaults to inset. Outset mirrors the curves outside the rectangle.
For centered waves use `AnyZigZagProfile` with centered placement and rounded
corners. Switching profile types can change the vertex layout. Animating
depth within the same wave layout preserves the matching vertices.

Wave profiles support normal offsets, gradients, clipping and shadows. Use
finite nonnegative dimensions and a positive count. Zero depth or exhausted
clearances produce a straight edge.

### Bounds offsets

`AnyDecoration.offset`, `AnyBorder.offset`, and `AnySide.offset` adjust available
construction bounds in logical units, defaulting to `0.0`. Positive expands;
negative insets. Consumed effective offsets and resulting coordinates must be finite.

```text
layer offset = decoration.offset + border.offset
effective edge adjustment = layer offset + selectedSide.offset
layout bounds -> adjust bounds -> check exhaustion -> fit ratio -> build points/corners
```

For boxes and tabs, left/top adjustments subtract from the corresponding coordinates;
right/bottom adjustments add. Contributions combine before exhaustion is checked,
so a side outset can compensate for a scalar inset. If the adjusted width or height
is nonpositive, every contour boundary is empty; stroke width cannot revive it.

Each layer fits its ratio around the adjusted rectangle's center. Asymmetric
adjustments shift that center by `((right-left)/2, (bottom-top)/2)`. Some adjusted
space may remain unused after fitting: an offset does not promise the same movement
of the final contour edge. Null/nonpositive ratios use all adjusted bounds.

```dart
const AnyBoxDecoration(
  border: AnyBoxBorder(
    shape: AnyBoxShape.circle,
    horizontal: AnySide(offset: 7), // Top and bottom edges.
  ),
)
```

With layout `24 x 14`, the available rectangle becomes `(0,-7)-(24,21)` (`24 x 28`).
The fitted circle is `(0,-5)-(24,19)` (`24 x 24`), centered at `(12,7)`.
Circles and squares retain their proportions after bounds adjustment.

Corner descriptors keep their authored meaning: a radius of 20 remains 20 unless
normal contour normalization must reduce it. Border widths and alignment are then
measured from the constructed source. Outside/centered borders and shadow spread
may extend beyond the fitted bounds; unequal widths may yield noncircular outer
or inner boundaries. Offsets never become corner boundary distances.

Offsets change drawing geometry, not widget layout, padding, or hit-test extent.
Ancestor clipping can hide overflow. Backgrounds, clipping, and shadows use the
primary layer's resulting contour; shadow spread, translation, blur, and `offsetClip`
remain later effects. Bounds offsets are not perpendicular polygon-edge displacement;
[custom decorations](#custom-decorations) define a construction-bounds policy.

Side selection uses whole objects: `top`/`bottom` fall back to `horizontal`,
`left`/`right` fall back to `vertical`, and both fall back to `sides`. Individual
fields do not merge. An explicit `AnySide(width: 2)` has offset `0`, even when
`sides.offset` is nonzero.

```dart
const AnyBoxDecoration(
  offset: 2,
  border: AnyBoxBorder(
    offset: -1,
    sides: AnySide(offset: 4, width: 2, color: Color(0xFF1565C0)),
    top: AnySide(offset: 8, width: 2, color: Color(0xFF1565C0)),
    right: AnySide(offset: -6, width: 2, color: Color(0xFF1565C0)),
  ),
)
// Effective displacements: top +9, right -5, bottom +5, left +5.
```

These offsets also move the primary layer's background, clipping, and shadow
source paths. Width and alignment are still measured from the displaced outline.
Direct `AnyContour` construction consumes coordinates as supplied; side-offset
metadata does not move those points again.

Use different layer offsets to separate strokes. A zero-width primary layer
can give the background, clip, and shadows a path independent of painted borders:

```dart
const AnyBoxDecoration.multi(
  offset: -4,
  primaryBorderIndex: 0,
  borders: [
    AnyBoxBorder(corners: RoundedCorner(radius: 20)), // Effects: inset 4.
    AnyBoxBorder(
      offset: 12, // Effective outset 8.
      corners: RoundedCorner(radius: 20),
      sides: AnySide(width: 4, color: Color(0xFF1565C0)),
    ),
    AnyBoxBorder(
      offset: -4, // Effective inset 8.
      corners: RoundedCorner(radius: 20),
      sides: AnySide(width: 2, color: Color(0xFF2E685F)),
    ),
  ],
  background: AnyBackground(color: Color(0xFFE3F2FD)),
)
```

### Multiple borders

Base, box, and tab decorations support const `.multi(...)` constructors:

```dart
const AnyBoxDecoration.multi(
  primaryBorderIndex: 0,
  borders: [
    AnyBoxBorder(
      corners: RoundedCorner(radius: 20),
      sides: AnySide(width: 4, align: AnySide.alignOutside,
          color: Color(0xFF1565C0)),
    ),
    AnyBoxBorder(
      corners: RoundedCorner(radius: 20),
      sides: AnySide(width: 2, align: AnySide.alignOutside,
          color: Color(0xFFFFFFFF)),
    ),
  ],
  background: AnyBackground(color: Color(0xFFE3F2FD)),
)
```

Borders paint in list order, each fitted independently into the same paint size.
In this example, white covers the inner two pixels of the blue stroke, leaving
two visible blue pixels and two white pixels. Layers overlap and composite
normally; their placement is independent of preceding layers.

`primaryBorderIndex` selects the layer supplying background, clip, and shadow
paths. Effects paint once before border layers. Primary selection changes
neither paint order nor the other layers' silhouettes. `border` returns the
primary border; `borders` exposes a read-only ordered view.

Keep supplied lists immutable after construction. The list must be nonempty and
the primary index in range; use a zero-width single border for a background-only
decoration. Single-border and equivalent one-entry multi decorations compare
equally.

## Corners

`AnyCorner` is an immutable descriptor. `p` belongs to the ray toward the
previous vertex and `n` to the ray toward the next vertex. When reversing an
outline, swap `p`/`n` and move side settings to their corresponding reversed edges.

| Corner | Meaning of `p` / `n` | Contacts along the rays at angle θ |
| --- | --- | --- |
| `RoundedCorner` | Ray-based scales of a unit circular fillet | `p * cot(θ/2)`, `n * cot(θ/2)` |
| `BevelCorner` | Straight-cut distances | `p`, `n` |
| `InverseRoundedCorner` | Ray-based scales of a circular sector centered at the vertex | `p`, `n` |

Here θ is the smaller angle between the incident rays; winding and convexity are
tracked separately. Equal dimensions produce circular rounded and inverse-rounded
sources, including at non-right angles.

```dart
const RoundedCorner(radius: 24)
const RoundedCorner.elliptical(p: 40, n: 16)
const BevelCorner(radius: 24)
const InverseRoundedCorner.elliptical(p: 32, n: 18)
```

Elliptical forms use the two incident rays as their basis. Outside right-angle
frames, `p` and `n` need not be the ellipse's principal semiaxes. Rounded and
inverse-rounded sources are sharp when either component is zero; a bevel with
one zero component retains its other contact.

Rounded and bevel corners accept a `CornerConverter` policy:

| Policy | Boundary behavior |
| --- | --- |
| `dynamicRatio` (default) | Adjust components independently; bevels intersect displaced lines |
| `preserveRatio` | Preserve rounded proportions; use one weighted parallel bevel |
| `equal` | Keep authored dimensions at the shifted vertex |

These are shape-design policies. The [geometry section](#geometry) describes
their construction and the normal-offset policy for inverse-rounded corners.

## Fills, backgrounds, clipping, and shadows

`AnyFill` is shared by `AnySide`, `AnyBackground`, and `AnyShadow`:

| Field | Effect |
| --- | --- |
| `color` | Solid base fill |
| `gradient` | Gradient base fill, taking precedence over `color` |
| `image` | `DecorationImage` painted before the base fill |
| `blendMode` | Blend mode for the base paint |
| `isAntiAlias` | Path antialiasing, enabled by default |

Custom fill implementations can use `MAnyFill` for `hasFill`, `hasBaseFill`,
`isSameAs`, and `createBasePaint`.

```dart
const AnySide(
  width: 20,
  align: AnySide.alignOutside,
  gradient: LinearGradient(
    colors: [Color(0xFF85AEA8), Color(0xFF2E685F)],
  ),
)
```

`AnyBackground.shapeBase`, `AnyDecoration.clipBase`, and
`AnyDecoration.shadowBase` each select an `AnyShapeBase` on the primary border:

| Base | Selected area |
| --- | --- |
| `shapeBorder` (default) | Source corners resolved on the layer's displaced outline |
| `outerBorder` | Outside boundary of the aligned sides |
| `innerBorder` | Inside boundary of the aligned sides |
| `zeroBorder` | Boundary derived back from the resolved outer corners using their conversion policy |

The cut gem uses `outerBorder` for its lavender background so the fill reaches
the shoulders and tip as the corners animate from rounded to bevel. [Expanded cut gem](test/goldens/alignment_gem_expanded.png)

`zeroBorder` can differ from `shapeBorder` when outer overrides or conversion
policies affect the return path. `getClipPath` supplies the selected clip to
Flutter; use it with the clipping behavior of the surrounding widget.

The decoration's `shadows` list accepts `AnyShadow` values. In addition to fill
settings, a shadow provides `blurRadius`, two-axis `spreadRadius`, `offset`,
and `style` (`BlurStyle`). `offsetClip` controls whether an inner/outer/solid
shadow's clipping or cutout path follows its offset.

Within a border, distinct source-over fills share a coverage layer so adjacent
antialiased regions combine correctly, including opaque colors. Built-in
image-free colors and gradients draw directly into it with additive premultiplied
blending: four distinct solid sides use one temporary layer. Image-bearing and
custom fills also use individual composition groups. A single fill or explicit
non-source-over blend mode uses direct compositing. Image painters are reused
and disposed with the decoration painter.

CanvasKit on the measured Chrome backend has a diagonal coverage deficit at
DPR 3 with both grouped and direct-to-coverage painting—for example, alpha 111
where ideal coverage is 128. Browser regressions check agreement between those
routes and independent interior alpha; native regressions also check seam alpha.

## Geometry

### Source normalization and boundary policies

Sources must form a simple resolved outline. Collinear points and backtracking
tab helpers are supported. Non-finite coordinates or widths and arbitrary
self-intersecting source outlines are invalid.

`points(...)` keeps every authored vertex. When constructing an `AnyContour`,
the engine collapses consecutive vertices at most `1e-12` logical pixels apart,
including the closing pair. In `A → B → C → D` with `B == C` in position, A
still owns the incoming side. C supplies the corner, inner and outer overrides,
marker, outgoing segment, side, dashes and trims. B's zero-length edge disappears.
Contour indices refer to the remaining vertices. The result must still
enclose a nonzero area.

The engine allocates physical edge contacts, resolves positive infinity against
available edges, and scales both dimensions of an affected corner proportionally.
Nonadjacent source-corner crossings trigger a further common reduction.
Allocation uses the points returned by the builder after bounds adjustment and ratio fitting.
Border widths and explicit boundary overrides do not affect source normalization.
Derived curves are trimmed or collapsed according to their policy, rather than
rescaled to force a surviving outline.

Boundary distances are signed along material-facing normals: positive inward,
negative outward. Automatic construction uses these policies:

- **Rounded:** at a convex box corner, the next side changes `p` and the previous
  side changes `n`. Shrinkage clamps at zero; growth tapers near zero to keep the
  sharp limit continuous. Unequal widths can produce an elliptical boundary
  around a circular source.
- **Bevel:** intersect shifted sides with displaced bevel lines. Equal dynamic
  distances give a parallel bevel; unequal distances can change its slope.
- **Inverse rounded:** retain the source vertex as the reference center and
  offset along source normals. Equal-distance circular scoops are concentric:
  radius `r-d` outside and `r+d` inside at a convex vertex. Elliptical offsets
  are parallel curves, which need not be ellipses. Unequal distances interpolate
  over the source angular parameter. Side intersections trim the arc; outward
  contacts use straight tangent joins. Exhausted arcs become sharp joins.
  Uniform normal spacing applies to the surviving curve, not the join extensions.

Explicit inner/outer scoops retain their authored dimensions and use their own
boundary's side-intersection vertex as center. Outer-derived zero scoops keep
their reference curve and accumulate return distances.

### Straight-through joins and reversals

The turn angle here is measured between consecutive **directions of travel**.
At a 0° turn the path continues forward. For each border boundary, the two
incident offsets share an anchor halfway between their shifted contacts.
If the offsets differ, the adjoining edges slope into that anchor. The engine
fits the corner to the angle between those actual edges and shares the
available length with its neighbors. A positive rounded radius produces a
tangent fillet, a zero radius keeps the bend sharp, and collinear boundary
edges pass straight through. Inner and outer boundaries use their own offsets
and corner settings. Side paints meet across the resulting continuous band.

| Rounded crown | Ticket | Cut gem |
| --- | --- | --- |
| ![Crown with a shallow, rounded lower band](test/goldens/rounded_crown.png) | ![Ticket with inset runs along its long edges](test/goldens/alignment_ticket.png) | ![Gem with changing alignment along both diagonal facets](test/goldens/alignment_gem.png) |

Tap the ticket and gem row to see these joins turn into flat bevels. On the
gem, the 6-pixel outside rim meets 24-pixel inside facets at four straight-through
vertices. [Beveled ticket](test/goldens/alignment_ticket_expanded.png) · [Beveled gem](test/goldens/alignment_gem_expanded.png)

At a 180° turn, the incoming and returning sides each supply a contact at
their own offset. The corner selected for that boundary connects the contacts.
A rounded corner wraps the tip in a semicircle. A bevel draws a straight cut.
An inverse-rounded corner scoops a semicircle back toward the returning edges.
The distance between contacts is the diameter, including with unequal side
widths. If a neighboring corner reaches the tip and consumes an entire edge,
its tangent sets the contact and the angle spanned by the join. On a contracting
boundary, the returning edges can meet before the cap. The filled area ends
where those edges meet.

Each tab foot uses its corresponding bottom-left or bottom-right corner,
including the `inner` and `outer` overrides. An inside border keeps the original
outer silhouette and raises the baseline by the full stroke width. A middle
border moves each boundary by half the width. An outside border keeps the
original inner silhouette and carries the selected join around the exposed tip.

| Tab corner | Inside | Middle | Outside |
| --- | --- | --- | --- |
| Rounded | ![Rounded inside](test/goldens/tab_inside.png) | ![Rounded middle](test/goldens/tab_middle.png) | ![Rounded outside](test/goldens/tab_outside.png) |
| Bevel | ![Bevel inside](test/goldens/tab_bevel_inside.png) | ![Bevel middle](test/goldens/tab_bevel_middle.png) | ![Bevel outside](test/goldens/tab_bevel_outside.png) |
| Inverse-rounded | ![Inverse-rounded inside](test/goldens/tab_inverse_rounded_inside.png) | ![Inverse-rounded middle](test/goldens/tab_inverse_rounded_middle.png) | ![Inverse-rounded outside](test/goldens/tab_inverse_rounded_outside.png) |

### Direct construction and general assembly

Local corner guarantees allow the engine to consider direct construction;
whole-contour checks determine whether a requested area qualifies. Rectangular
checks use right angles and surviving directed spans. Broader candidates use
canonical curve bounds and subdivision checks for simplicity, nesting, and
noncrossing split connectors. Automatic boundaries also require valid,
nonoverlapping source-to-boundary strips.

Certified nested rings use opposite outer/inner winding and nonzero filling.
Side polygons connect corresponding outer and inner corner splits directly.
Each side owns its adjacent corner half, or the whole corner when its neighbor
has zero width. Disjoint equal-fill paths are appended together. Background
merging uses this shortcut only when the fill semantics establish the same union.
A provably exhausted sharp rectangular interior returns an empty area directly.

Folds, reversed spans, uncertain contacts or nesting, helper configurations,
noncircular automatic scoops, and custom geometry without the necessary
guarantees use general assembly. Automatic areas follow source area plus outward
sweeps or minus inward sweeps, so interiors can empty or split into components.
General side candidates are clipped to the final area; the first source side
owns overlapping distant sweeps. Independently authored crossing boundaries
retain XOR fill semantics and their authored dimensions.

PathOps retries use equivalent operand order or filled-area operations after an
engine rejection. Boolean results receive a web fill-rule correction to retain
holes. Failed geometry is never silently discarded or replaced with an
approximate outline.

### Fitting corners to curved sides

Only contours with curved descriptors need the curved side solver. It uses
the endpoint tangents and signed area of the sides to construct each frame.
Circular fillets intersect the two loci of possible centers, then check the
contacts against the finite pieces. Elliptical fillets solve for the two
contacts whose tangent rays give the same virtual vertex. Bevels consume
length along the incident sides. Inverse corners find the first intersections
with the scoop around the vertex. Corner competition is resolved in physical
side lengths, including trims that pass a biarc's internal join.

Custom providers can implement `AnyCurvedCornerGeometry.fitCurved` and
return an `AnyCornerFit` with both consumed lengths. Use the context's
point and tangent methods to locate contacts. For exact intersections, use
`lineContact` and `circleContact` on the incident chains. `pieceAt` and
`pieceStart` expose each line or arc and its distance along the chain.
`AnySegmentPiece.supportIntersections` computes intersections of the infinite
supports. Use `fractionAt` on both pieces to check the finite intervals.
Providers that fit offsets directly from saved geometry can override
`usesCurvedReference` to receive the original reference without an intermediate
fit on tangent rays. Returning null from `fitCurved` asks the allocator to
reduce an infeasible source size. A provider without `AnyCurvedCornerGeometry`
can still serve straight joins. A nondegenerate curved join requiring that
provider raises `UnsupportedError`. See the [notch example](example/lib/custom_corner.dart).

Native lines and arcs have analytic lengths and constant offsets. Arcs are
emitted as rational conics. Variable offsets around a smooth change of width
use adaptively fitted pieces. Mixed cubic topology checks and folded strip
assembly use the canonical curve representation.

### Canonical curves and precision

`AnyResolvedCorner` stores immutable canonical `AnyCornerSegment` lines/cubics
with parameter intervals. Point evaluation, tangents, full paths, and side pieces
all use these same segments; partial cubics use exact de Casteljau subdivision.
Corner tolerance is `max(0.001, 1e-7 * localExtent)` logical units.

Rounded sources and boundaries, explicit inverse sources, and equal-offset
circular scoops use direct cubic Hermite construction from analytic endpoints
and derivatives. A power-of-two interval count satisfies
`B * deltaAngle^4 / 384 <= tolerance / 4`, where `B` bounds the affine circle
map's maximum stretch. Adjacent segments share endpoint evaluations.

Elliptical and unequal-offset automatic scoops use adaptive fitting and bounded
intersection searches. Construction allows at most 4096 segments, fitting depth
20, and flattening depth 24. Exceeding a numerical limit throws `StateError`.
Folded swept polygons use a 1/4096-unit grid, below the minimum curve tolerance,
to avoid coincident-edge ambiguity; ordinary strips retain canonical curves.
Raster coverage also depends on backend floating-point and pixel quantization.

### Inspecting geometry

`contour.segmentAt(i)` gives the untrimmed side and `contour.trimsAt(i)`
reports the two physical cuts. The existing corner extents are projections
on rays. To inspect a side independently, resolve its descriptor directly.

```dart
final s = const AnyArc(bulge: .25).resolve(Offset.zero, const Offset(160, 0));
final middle = s.pointAtDistance(s.length / 2);
final normal = s.normalAtDistance(s.length / 2);
final part = s.range(20, 70);
final offsetPart = part.offset(4);
```

Distances clamp to the side. Reversed ranges reverse traversal. The positive
offset normal is `Offset(-tangent.dy, tangent.dx)`. A constant offset returns
null if a piece reaches or passes its center. The contour renderer handles
collapsed boundaries through its swept-area fallback.

`buildContours(size, direction)` returns all contours in paint order;
`buildContour(size, direction)` returns the primary contour. Their
`shapeCorners`, `outerCorners`, `innerCorners`, and `zeroCorners` expose local
resolved geometry:

```dart
final contour = decoration.buildContour(size, TextDirection.ltr);
final corner = contour.shapeCorners.first;
final contact = corner.previousExtent;
final midpoint = corner.pointAt(0.5);
final tangent = corner.tangentAt(0.5);
final path = Path();
corner.appendTo(path, from: 0, to: 0.371, moveTo: true);
corner.appendTo(path, from: 0.371, to: 1);
final innerArea = contour.pathFor(AnyShapeBase.innerBorder);
```

`source` identifies the normalized, undisplaced source descriptor; nullable
`parameters` describes the resolved curve when a descriptor can represent it.
Automatic offset scoops have
null parameters because their center, trimming, and joins require more state.
Their `center` reports the source reference center, and `circleRadius` reports
the circular radius when applicable. Use `pathFor` for the final filled area;
concatenating local corners does not assemble collapsed or split topology.

The example app's **Inspect corners** view displays boundaries, centers,
tangents, unequal widths, and mixed alignments.

## Custom corners

Extend `AnyCorner` for settings and `AnyCornerGeometry` for construction. Return
a shared, stateless provider from the required `geometry` getter. The built-in
pairs are `RoundedCorner` / `RoundedCornerGeometry`, `BevelCorner` /
`BevelCornerGeometry`, and `InverseRoundedCorner` /
`InverseRoundedCornerGeometry`. All contracts and providers are exported by
`package:any_borders/any_borders.dart` and `package:any_borders/any_contour.dart`.

The complete [NotchCorner example](example/lib/custom_corner.dart) implements
two line segments with an intermediate bend. Its U-turn also has two facets,
with the same bend setting controlling their depth. It uses only public APIs and has
[tests](test/corner_provider_test.dart) covering mixed built-in/custom contours,
normalization, interpolation, and direct/general assembly. Its boundary policy
keeps cut lengths at the shifted vertex; it does not claim a constant-distance
offset.

### Descriptor and sizing contract

Implement `copyWith`, `lerpTo`, equality, and `hashCode`, preserving every extra
field that affects geometry or provider selection. The inherited scaling
operator scales `p`/`n` through `copyWith`; override it if additional dimensions
also need scaling. Zero must be a valid sharp limit.

`contactScale(corner, frame)` defaults to 1. The fixed linear allocator uses
`p * contactScale` and `n * contactScale` as edge consumption. For nonparallel
frames, the scale must be finite, positive, and compatible with proportional
scaling. `retainsSingleZeroExtent` defaults to false; set it to true if one
nonzero component still consumes its edge when the other is zero, as for bevels.

Resolve a descriptor through `corner.geometry.resolve(corner, frame)` and derive
boundaries through `corner.geometry.resolveBoundary(source, ...)`.
Construction hooks belong on the provider:

| Provider hook | Responsibility |
| --- | --- |
| `resolve(corner, frame)` | Build source geometry for the normalized descriptor |
| `buildReversal(corner, frame, start, end, sweep)` | Connect the displaced contacts at a U-turn. The default draws the exposed circular arc. A custom profile can use any canonical segments between these contacts. |
| `buildBoundary(source, parameters, shifted, previousDistance, nextDistance)` | Build an automatic boundary after shared zero-distance and parallel-frame handling |
| `resolveBoundary(source, ...)` | Override only when those shared early returns also need a different policy |
| `resolveZeroBoundary(outer, ...)` | Continue an outer-derived zero boundary; the default reconstructs the outer descriptor and applies return distances |

The boundary hook receives the original resolved source, descriptor parameters,
and an already shifted frame. Preserve the source identity needed by the policy
when constructing derived geometry. Put immutable continuation data in
`AnyResolvedCorner.geometryState` if descriptor parameters are insufficient;
the core stores it without inspecting its concrete type.

### Construction helpers

Supply finite, ordered segments covering `[0, 1]` without gaps; adjacent
endpoints must agree within tolerance. `AnyResolvedCorner(...)` copies and
validates arbitrary segment input and defaults to conservative eligibility.
Build one canonical curve per result so shared subdivision determines side
ownership.

Protected provider helpers offer the same mechanics used by built-ins:

- `resolveDegenerate` handles finite dimensions, parallel frames, and the
  provider's zero-component rule.
- `resolved` is a trusted builder for already-valid canonical segments. It
  evaluates and memoizes the source provider's `traitsFor` only when needed.
- `directArc` and `fitCurve` accept `AnyCornerCurve` point/derivative callbacks.
  `AnyCornerFrame.affine` and `affineStretch` supply the shared ray-basis mapping
  and conservative stretch bound.
- `circularReversal(corner, frame, start, end, sweep)` draws a circular arc
  between the two contacts. Reversing the sign of the sweep recesses the arc.

Providers must keep per-resolution state on results, rather than on shared
provider instances.

### Optional optimization guarantees

`AnyCornerTraits.none` is the default: the curve renders through general
assembly. Opt into shortcuts only when the actual curve and boundary policy
establish these guarantees:

| Trait | Local guarantee |
| --- | --- |
| `directCandidate` | Ordered contacts on incident rays, compatible directed traversal, and parameter ownership suitable for the ordinary-band model; whole-contour certification still applies |
| `rectangularBand` | In convex right-angle frames, simple traversal within the allocated corner region; automatic policies preserve nesting and nonoverlapping source strips when directed spans survive. This permits skipping rectangle curve-pair searches; authored rings still need partition certification |
| `sharpSource` | The original source is sharp and its inward policy supports the exhausted sharp-rectangle rule; a collapsed derived curve alone is insufficient |

Override protected `traitsFor(source, parameters, radius)` when construction
establishes common guarantees, or pass explicit result-dependent traits to the
validating constructor. That constructor does not copy traits automatically.
The NotchCorner example uses `directCandidate` without `rectangularBand`.
Inheriting a built-in descriptor/provider does not automatically grant built-in
shortcuts. `isRectangularDescriptor` is a provider helper; the engine never
consults it directly.

### Custom boundary transitions

A provider can override `prepareTransition(from, to)` to return an
`AnyCornerTransition`. Its `resolve(frame, t)` evaluates the prepared local
geometry in the current frame. The source provider is offered the pair first,
then the destination provider if different. Returning null uses the shared
canonical-segment transition. Custom corners need no registration or engine
changes.

Use the protected `parameterTransition(from, to)` builder only when the two
finite descriptors fully describe the resolved endpoint curves. They are already
fitted; do not allocate their contacts again. A specialized transition owns any
immutable preparation it needs and supplies accurate local eligibility traits.
The generic curve route does not inherit rectangular shortcuts or opaque provider
state from either endpoint.

## Custom decorations

Extend `AnyDecoration` and build points from the already adjusted, ratio-fitted
rectangle. Forward the supplied `AnyBorder` to `point(..., border: border)`.
The fourth argument, `List<double> sideOffsets`, contains current side metadata,
including interpolated values. Do not displace the fitted bounds again.

This diamond uses the base shared-side bounds policy: it uniformly expands/insets
the construction rectangle before fitting, then uses the four edge midpoints.

```dart
class DiamondDecoration extends AnyDecoration {
  const DiamondDecoration({super.border, super.background, super.offset});

  const DiamondDecoration.multi({
    required super.borders,
    super.primaryBorderIndex,
    super.background,
    super.offset,
  }) : super.multi();

  @override
  List<AnyPoint> buildPoints(
      Rect bounds, TextDirection? textDirection, AnyBorder border,
      List<double> sideOffsets) {
    final side = border.sides.copyWith(offset: sideOffsets.single);
    return [
      point(bounds.topCenter, border: border, side: side),
      point(bounds.centerRight, border: border, side: side),
      point(bounds.bottomCenter, border: border, side: side),
      point(bounds.centerLeft, border: border, side: side),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is DiamondDecoration && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, DiamondDecoration);
}
```

Use the supplied border for custom per-layer settings. Put layer-specific
geometry settings on custom border types and include them in equality and hashing.
Box/tab overrides can declare `covariant AnyBoxBorder border`, as the built-ins do.
Explicit values passed to `point(...)` take precedence over border defaults. When constructing
`AnyPoint` directly, supply its required `shape` descriptor. The public
`points(bounds, direction, borderIndex: i)` accepts **raw layout bounds**, including
a nonzero origin, and runs adjustment and ratio fitting before selecting the point
list. Omitting the index selects the primary border. `buildContour`/`buildContours`
use the same pipeline and expose prepared animation geometry. `point(...)` and
direct `AnyContour` construction use coordinates as supplied.

Override this protected hook to define a custom bounds-adjustment policy:

```dart
Rect adjustBounds(
  Rect layoutBounds, TextDirection? textDirection, AnyBorder border,
  double offset, List<double> sideOffsets);
```

The scalar already combines decoration and border offsets. Use the supplied current
slots rather than rereading authored offsets. Return adjusted bounds without ratio
fitting, corner construction, or normalization of crossed edges. The framework
validates consumed offsets/results and handles exhaustion before point construction.
A custom hook can throw `UnsupportedError` for unsupported adjustments.

The base hook uniformly applies the scalar plus one shared side slot; with zero
slots it applies just the scalar. More than one slot requires an override.
Box/tab hooks interpret four slots as top/right/bottom/left. Arbitrary polygon
sides do not automatically correspond to those rectangle edges.

`AnyBorder.resolvedSides` supplies one shared side by default. `AnyBoxBorder`
resolves whole-side fallbacks in top/right/bottom/left order. Custom borders may
override it, or decorations may override:

```dart
List<double> sideOffsetsForBorder(
  Rect layoutBounds, TextDirection? textDirection, AnyBorder border);
```

Discovery always receives **raw** layout bounds, before adjustment or fitting.
Slot count/order must remain stable across layouts for a shape configuration;
compatible animation endpoints must assign the same meanings to matching slots.
Discovery and hooks must be deterministic for their configuration and arguments.
Carry current slots in the returned points' `AnySide.offset` metadata. Include
custom settings in equality and hashing.

Box/tab subclasses customizing only their vertices can override just the
four-argument `buildPoints`, forwarding all four arguments to `super.buildPoints`.
Override `adjustBounds` as well when changing the bounds policy. General-purpose
polygon normal displacement is not supplied by these offset fields.

## Animation and caching

Matching line and arc endpoints interpolate signed sweep. Biarcs interpolate
directions relative to the live chord. Compatible dash entries, phase,
break positions, lengths and marker dimensions interpolate numerically.
Mismatched list sizes and discrete styles switch at the midpoint. Keep all
descriptor lists immutable so equality and cache keys remain stable.

`AnyDecorationTween` pairs borders by list index. Inserted/removed layers retain
endpoint border and side offsets while widths fade; decoration-wide offsets
still interpolate. Exact endpoint decorations are returned at zero and one,
and identical endpoint instances are returned unchanged.

Each sample discovers side slots from raw layout bounds, interpolates offsets,
and calls both endpoint bounds hooks with their original typed borders.
Different slot layouts retain separate endpoint values. The adjusted rectangles
interpolate before exhaustion checking and ratio fitting; both point builders
receive the same fitted rectangle and their current slots.
Explicit ratios interpolate numerically, while unconstrained endpoints use the
current adjusted rectangle's aspect. Circle-to-circle animation therefore keeps
a diameter of `min(availableWidth(t), availableHeight(t))`, even when the limiting
axis changes.

Saved samples preserve their endpoint definitions, interpolation progress, and
sampled boundaries. Retargeting reevaluates bounds, slots, ratios, and nested
corners against the current layout without applying offsets twice. Repeated
sample nodes share construction work within each input context; these temporary
caches do not accumulate across frames.

Transitions between explicit and automatic corners lazily prepare the effective
boundaries, interpolating equivalent corner parameters or matching curve segments.
For example, an explicit circle can morph continuously into the ellipse produced
by unequal side widths. Ordinary corner transitions retain their existing
policies, including shrink/switch/grow between different corner types.
At a U-turn the stroke offsets determine the cap size. A change of corner type
interpolates the two cap profiles between the current offset contacts.
Point interpolation uses the original indices before resolving coincident
vertices. For a square-to-triangle morph, keep four points in both lists and
move two adjacent points to the same tip in the triangle. The side between
them shrinks to zero and reappears on the reverse tween. Every intermediate
outline must still be valid. When a biarc grows from a single point, its
tangents use the nonzero endpoint chord as their reference direction.

Discrete settings and mismatched authored point counts switch at the midpoint.
Incompatible layouts select a complete endpoint sample. For matching vertices,
split or exhausted interiors can select the affected boundary's curves and
filled area. Other compatible geometry keeps interpolating, and saved samples
preserve these selections when retargeted.

Keep the same tween throughout an animation to reuse preparation. Each layer
retains at most one context, keyed by fitted bounds, text direction, and both
endpoint builders' side-slot values. Bounds hooks run for every sample, but equal
resulting contexts reuse preparation; changed contexts replace it. Changing
endpoints creates a new plan. Custom point builders must be deterministic.
Only requested boundaries are prepared, and unchanged source geometry is reused.

`AnyDecorationCache` stores read-only contour lists by decoration equality, size,
and text direction, including decoration, border, and side offsets. A cache hit
skips point construction and reuses the adjusted, fitted outline. The cache uses
a least-recently-used limit of 1000 entries by default, configurable through
`limit`, and exposes `clear()`. Intermediate tween contours bypass this shared
cache; set `enableCache` to false to disable caching for a decoration.

Within each contour, boundaries, eligibility checks, and curve samples are
resolved lazily and memoized. Clipping and painting skip unused boundaries and
regions, and this local data is released with the contour.

### Repeated painting

`AnyDecoration.resolveRenderer` creates an `AnyDecorationRenderer` that records
the decoration once and reuses it at different canvas positions. Keep the
renderer across frames when the decoration and configuration stay the same:

```dart
final renderer = decoration.resolveRenderer(
  const ImageConfiguration(
    size: Size(64, 40),
    textDirection: TextDirection.ltr,
  ),
  onChanged: markNeedsPaint,
);

// In your paint method:
for (final position in positions) {
  renderer.paint(canvas, position);
}

// When finished:
renderer.dispose();
```

Resolution is synchronous and caches drawing commands in a `ui.Picture`,
including backgrounds, borders, and shadows. Rasterization still happens when
painting. The configuration must include a finite, nonnegative `size`.

Images can load or animate later: `onChanged` requests a repaint, and the next
paint refreshes the recording. When the decoration or configuration changes,
dispose the old renderer and resolve a new one.

See the [reusable renderer example](example/lib/repeated_borders.dart).

## Extras

Import optional decorations through the extras barrel or their individual file:

```dart
import 'package:any_borders/any_extras.dart';
// Or: import 'package:any_borders/extras/any_tab_decoration.dart';
```

`AnyTabDecoration` uses `AnyBoxBorder`. Scalar and selected side offsets adjust
each layer's construction rectangle before ratio fitting. Lower tab helpers are
then derived from the fitted bounds and bottom source corners. Corner-derived
helper extents remain separate from `AnySide.offset`. `offsetOutward` defaults to
true, allowing lower helpers beyond the fitted rectangle; false keeps them inset.
Its `.multi(...)` constructor accepts independently configured layers.

```dart
const AnyTabDecoration(
  offsetOutward: true,
  border: AnyBoxBorder(corners: RoundedCorner(radius: 20)),
  background: AnyBackground(color: Color(0xFF85AEA8)),
)
```

## Validation and benchmarks

[Interpolation measurements](test/benchmarks/interpolation_results.json)
compare the same feature build before and after the interpolation changes.
The straight-border benchmark measures interpolation of all 24 vertices in
the six-example Chrome scene separately from contour construction and paint.

[Curved border measurements](test/benchmarks/curved_border_results.json)
include paired straight-border runs and separate preparation and assembly
costs for curved workloads. Run `flutter test test/benchmarks/straight_geometry.dart`
on both revisions with the same harness, then run
`flutter test test/benchmarks/curved_geometry.dart` on the feature revision.

[Benchmarks](test/benchmarks/prepared_transition_results.json) compared native CPU geometry for static shapes and animated gallery examples, plus CanvasKit browser animation, before and after tween preparation.
Persistent-tween geometry stayed around 4.23 ms across 18 examples, fresh tweens cost about 8% more, and both browser builds sustained roughly 60 FPS in the measured scene.
Rerun native benchmarks from the repository root with `flutter test test/benchmarks/animation_geometry.dart` and `flutter test test/benchmarks/prepared_animation.dart`.
For browser comparisons, use the [Chrome profiling harness](test/benchmarks/chrome_profile.mjs) with before/after profile builds of [browser_animation.dart](test/benchmarks/browser_animation.dart) and a check build of [browser_fill_main.dart](test/browser_fill_main.dart).
