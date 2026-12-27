import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../../any_fill.dart';
import '../utils.dart';
import '../geometry_diagnostics.dart' as diagnostics;
import 'math.dart';

part 'segments.dart';
part 'curved_fitting.dart';
part 'curved_contour.dart';
part 'border_effects.dart';
part 'dash_fit.dart';
part 'interval_paint.dart';
part 'corner_contract.dart';
part 'corner_curves.dart';
part 'contour_engine.dart';
part 'contour_transition.dart';

enum AnyShapeBase {
  /// Legacy zero-offset boundary derived from the outer border corners.
  zeroBorder,

  /// Contour built on the outer edge of side widths.
  outerBorder,

  /// Contour built on the inner edge of side widths.
  innerBorder,

  /// Source boundary defined directly by shape corners, before borders.
  shapeBorder,
}

/// Fill and geometry for one contour side.
///
/// Sides are assigned to [AnyPoint] entries and are painted between that point
/// and the next point in the contour.
class AnySide with MAnyFill {
  /// Places the full side width inside the source contour.
  static const double alignInside = -1;

  /// Centers the side width on the source contour.
  static const double alignCenter = 0;

  /// Places the full side width outside the source contour.
  static const double alignOutside = 1;

  /// Stroke width for this side.
  final double width;

  /// Align means align relative to the corresponding side, not the whole shape.
  final double align;

  /// Signed construction-bounds adjustment added to decoration and border offsets.
  ///
  /// Positive values move outward; negative values move inward. Decoration
  /// bounds hooks apply this before ratio fitting and point construction. An [AnyContour]
  /// constructed directly from points does not apply it again.
  final double offset;

  /// Optional dash pattern measured along the fitted source path.
  final AnyDash? dash;

  /// Optional paint trims measured from the fitted side's two ends.
  /// These include the owned parts of the corners and leave dash phase intact.
  final AnySideEnd? start, end;

  /// Solid color used as the side base fill.
  @override
  final Color? color;

  /// Gradient used as the side base fill.
  @override
  final Gradient? gradient;

  /// Image painted into the side path.
  @override
  final DecorationImage? image;

  /// Blend mode applied to the side base fill.
  @override
  final BlendMode? blendMode;

  /// Whether side paths should be anti-aliased.
  @override
  final bool isAntiAlias;

  const AnySide({
    this.width = 0.0,
    this.align = alignInside,
    this.offset = 0.0,
    this.dash,
    this.start,
    this.end,
    this.color,
    this.gradient,
    this.image,
    this.blendMode,
    this.isAntiAlias = true,
  })  : assert(width >= 0.0),
        assert(align >= alignInside && align <= alignOutside);

  AnySide copyWith({
    double? width,
    double? align,
    double? offset,
    AnyDash? dash,
    bool clearDash = false,
    AnySideEnd? start,
    AnySideEnd? end,
    bool clearStart = false,
    bool clearEnd = false,
    Color? color,
    Gradient? gradient,
    DecorationImage? image,
    BlendMode? blendMode,
    bool? isAntiAlias,
  }) {
    return AnySide(
      width: width ?? this.width,
      dash: clearDash ? null : dash ?? this.dash,
      start: clearStart ? null : start ?? this.start,
      end: clearEnd ? null : end ?? this.end,
      align: align ?? this.align,
      offset: offset ?? this.offset,
      color: color ?? this.color,
      gradient: gradient ?? this.gradient,
      image: image ?? this.image,
      blendMode: blendMode ?? this.blendMode,
      isAntiAlias: isAntiAlias ?? this.isAntiAlias,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AnySide &&
        other.width == width &&
        other.dash == dash &&
        other.start == start &&
        other.end == end &&
        other.align == align &&
        other.offset == offset &&
        other.color == color &&
        other.gradient == gradient &&
        other.image == image &&
        other.blendMode == blendMode &&
        other.isAntiAlias == isAntiAlias;
  }

  @override
  int get hashCode => Object.hash(
        width,
        dash,
        start,
        end,
        align,
        offset,
        color,
        gradient,
        image,
        blendMode,
        isAntiAlias,
      );

  static AnySide lerp(AnySide a, AnySide b, double t) {
    if (identical(a, b) && a.runtimeType == AnySide) return a;
    return AnySide(
      width: lerpDouble(a.width, b.width, t)!,
      dash:
          identical(a.dash, b.dash) ? a.dash : AnyDash._lerp(a.dash, b.dash, t),
      start: identical(a.start, b.start)
          ? a.start
          : AnySideEnd.lerp(a.start, b.start, t),
      end: identical(a.end, b.end) ? a.end : AnySideEnd.lerp(a.end, b.end, t),
      align: lerpDouble(a.align, b.align, t)!,
      offset: lerpDouble(a.offset, b.offset, t)!,
      color: Color.lerp(a.color, b.color, t),
      gradient: Gradient.lerp(a.gradient, b.gradient, t),
      image: AnyUtils.pickLerpNullable(a.image, b.image, t),
      blendMode: AnyUtils.pickLerpNullable(a.blendMode, b.blendMode, t),
      isAntiAlias: AnyUtils.pickLerp(a.isAntiAlias, b.isAntiAlias, t),
    );
  }
}

/// One source point in an `AnyDecoration` contour.
///
/// [shape], [outer] and [inner] describe the corner. [side] and [segment]
/// describe the outgoing edge. Interpolation keeps all authored points.
/// When consecutive points coincide, the last in traversal order supplies
/// the corner, marker and outgoing edge, including across the closing join.
class AnyPoint {
  /// Corner of the source shape, independent of side widths and alignment.
  final AnyCorner shape;

  /// Corner used for the outer contour band at this point.
  /// When omitted, it is derived from [shape].
  final AnyCorner? outer;

  /// Optional corner used for the inner contour band at this point.
  ///
  /// When null, the contour derives an inner corner directly from [shape]
  /// and the adjacent inside offsets.
  final AnyCorner? inner;

  /// Vertex position in local decoration coordinates.
  final Offset point;

  /// Outgoing geometry from this point to the next active vertex.
  final AnySegment segment;

  /// Optional overlay on the resolved join, independent of side trims.
  final AnyMarker? marker;

  @internal
  final AnyBoxEdgeInfo? boxEdge;

  /// Side painted from this point to the next contour point.
  final AnySide side;

  /// Creates a contour point with explicit geometry and side data.
  const AnyPoint({
    required this.shape,
    this.outer,
    this.inner,
    required this.point,
    this.segment = const AnyLine(),
    this.boxEdge,
    this.marker,
    required this.side,
  });

  /// Linearly interpolates two point lists for `AnyDecorationTween`.
  ///
  /// If the lists have different lengths, one list is picked based on [t]
  /// because point-by-point interpolation is not possible.
  static List<AnyPoint>? lerp(List<AnyPoint>? a, List<AnyPoint>? b, double t) {
    if (a == null || b == null) return null;
    if (identical(a, b)) return a;
    if (a.length != b.length) return AnyUtils.pickLerp(a, b, t);

    AnyCorner? lerpOptional(AnyCorner? a, AnyCorner? b) {
      if (a == null && b == null) return null;
      if (a == null || b == null) return AnyUtils.pickLerpNullable(a, b, t);
      return AnyCorner.lerp(a, b, t);
    }

    return List<AnyPoint>.generate(a.length, (index) {
      final pa = a[index];
      final pb = b[index];
      final from = pa.point, to = pb.point;

      return AnyPoint(
        // Prepared frames cache the first sample. Keep each fixed coordinate
        // exact, even when the other axis is moving.
        point: from == to
            ? from
            : Offset(
                lerpDouble(from.dx, to.dx, t)!, lerpDouble(from.dy, to.dy, t)!),
        segment: identical(pa.segment, pb.segment)
            ? pa.segment
            : _lerpSegment(a, b, index, t),
        marker: identical(pa.marker, pb.marker)
            ? pa.marker
            : AnyMarker.lerp(pa.marker, pb.marker, t),
        boxEdge: identical(pa.boxEdge, pb.boxEdge)
            ? pa.boxEdge
            : AnyBoxEdgeInfo._lerp(pa.boxEdge, pb.boxEdge, t),
        shape: AnyCorner.lerp(pa.shape, pb.shape, t),
        outer: lerpOptional(pa.outer, pb.outer),
        inner: lerpOptional(pa.inner, pb.inner),
        side: AnySide.lerp(pa.side, pb.side, t),
      );
    }, growable: false);
  }

  static AnySegment _lerpSegment(
      List<AnyPoint> a, List<AnyPoint> b, int i, double t) {
    final j = (i + 1) % a.length;
    final from = a[j].point - a[i].point, to = b[j].point - b[i].point;
    return AnySegment._lerp(
        a[i].segment, b[i].segment, from, to, Offset.lerp(from, to, t)!, t);
  }
}

// A vertex survives exactly when it owns a nonzero outgoing edge. Keep
// authored indices so a tween can follow the same corner across a collapse.
// The common case needs neither an index list nor a second point list.
List<int>? _pointOwners(List<AnyPoint> points) {
  final n = points.length;
  if (n < 2) return null;
  List<int>? owners;
  for (int i = 0; i < n; i++) {
    final a = points[i].point, b = points[i + 1 == n ? 0 : i + 1].point;
    if (_coincident(a, b)) {
      owners ??= List.generate(i, (j) => j);
    } else if (owners != null) {
      // A tolerance-sized displacement can expose another zero-length edge.
      while (owners.isNotEmpty && _coincident(points[owners.last].point, a)) {
        owners.removeLast();
      }
      owners.add(i);
    }
  }
  if (owners == null) return null;
  if (owners.isEmpty) {
    throw ArgumentError('A contour must enclose a nonzero area.');
  }
  while (owners.length > 1 &&
      _coincident(points[owners.last].point, points[owners.first].point)) {
    owners.removeLast();
  }
  return owners;
}

class AnyRegions {
  final (AnyFill, Path)? background;
  final List<(AnyFill, Path)> regions;

  /// Markers are composited in paint order after disjoint border coverage.
  final List<(AnyFill, Path)> overlays;

  /// Uncut paint coordinates for pattern fills, indexed like [regions].
  final List<Path>? fillReferences;

  const AnyRegions({
    this.background,
    this.regions = const [],
    this.overlays = const [],
    this.fillReferences,
  });

  AnyRegions withOffset(Offset offset) {
    return AnyRegions(
      background: background == null
          ? null
          : (background!.$1, background!.$2.shift(offset)),
      overlays: overlays.isEmpty
          ? const []
          : [
              for (final overlay in overlays)
                (overlay.$1, overlay.$2.shift(offset))
            ],
      fillReferences:
          fillReferences?.map((p) => p.shift(offset)).toList(growable: false),
      regions: regions
          .map((el) => (el.$1, el.$2.shift(offset)))
          .toList(growable: false),
    );
  }
}

/// Resolved geometry for one border layer. Local corner segments are retained
/// for inspection; [pathFor] returns the final, topology-correct filled area.
/// An empty point list represents an exhausted outline and produces empty paths.
class AnyContour {
  final AnyShapeBase shadowBase;
  final AnyShapeBase clipBase;
  final AnyShapeBase backgroundBase;
  final AnyFill? background;
  final AnyContourTransition? _transition;
  final double _progress;
  AnyContour(
      {required AnyFill? background,
      required AnyShapeBase backgroundBase,
      required AnyShapeBase clipBase,
      required AnyShapeBase shadowBase,
      required List<AnyPoint> points})
      : this._resolved(List<AnyPoint>.of(points, growable: false), null, 0,
            background: background,
            backgroundBase: backgroundBase,
            clipBase: clipBase,
            shadowBase: shadowBase);

  AnyContour._resolved(
      List<AnyPoint> authored, this._transition, this._progress,
      {required this.background,
      required this.backgroundBase,
      required this.clipBase,
      required this.shadowBase})
      : _owners = _pointOwners(authored) {
    final owners = _owners;
    _prepareGeometry(owners == null
        ? authored
        : [
            for (final i in owners) authored[i],
          ]);
  }

  final List<int>? _owners;
  int _authoredIndex(int i) => _owners?[i] ?? i;

  // Only boundary transitions need the inverse lookup on a collapsed endpoint.
  late final _indices = {for (final (i, owner) in _owners!.indexed) owner: i};
  int? _resolvedIndex(int owner) => _owners == null ? owner : _indices[owner];

  _CurvedContour? _curved;
  bool _hasEffects = false;

  /// Untrimmed geometry, measured in logical pixels. Straight contours only
  /// allocate a chain on explicit inspection or when effects are requested.
  AnySegmentChain segmentAt(int i) =>
      _curved?.source[i] ??
      AnySegmentChain._(
          [_Span.line(_points[i].point, _points[_wrap(i + 1)].point)]);

  /// Arc length consumed at each end, in traversal order.
  ({double start, double end}) trimsAt(int side,
      {AnyShapeBase base = AnyShapeBase.shapeBorder}) {
    final corners = _corners(base);
    final fits = _curved?.boundaries[corners]?.fits;
    return (
      start: fits?[side].nextConsumed ?? corners[side].nextExtent,
      end: fits?[_wrap(side + 1)].previousConsumed ??
          corners[_wrap(side + 1)].previousExtent
    );
  }

  /// Number of vertices after resolving consecutive coincident points.
  late final int count;
  late final List<AnySide> sides;
  late final List<AnyCornerFrame> frames;
  late final List<AnyResolvedCorner> shapeCorners;
  late final List<AnyPoint> _points;
  late final List<AnyCorner?> _outerSettings =
      List.unmodifiable(_points.map((p) => p.outer));
  late final List<AnyCorner?> _innerSettings =
      List.unmodifiable(_points.map((p) => p.inner));
  late final _outerOnSourceRays =
      _resolveBand(_outerSettings, AnyShapeBase.outerBorder);
  late final List<AnyResolvedCorner> outerCorners = _fitAlignmentJoins(
      _outerOnSourceRays, _outerSettings, AnyShapeBase.outerBorder);
  late final List<AnyResolvedCorner> innerCorners = _fitAlignmentJoins(
      _resolveBand(_innerSettings, AnyShapeBase.innerBorder),
      _innerSettings,
      AnyShapeBase.innerBorder);
  late final _straightVertices = {
    for (var i = 0; i < count; i++)
      if (frames[i].parallel &&
          !frames[i].backtracking &&
          shapeCorners[i].segments.length == 1 &&
          shapeCorners[i].segments.single.isLine &&
          shapeCorners[i].start == shapeCorners[i].end)
        i
  };
  late final List<AnyResolvedCorner> zeroCorners = _resolveZeroBand();
  late final List<double> sideInsideOffset;
  late final List<double> sideOutsideOffset;
  late final List<double> sideLength;
  late final List<bool> _explicitOuter =
      _explicitSettings(_outerSettings, AnyShapeBase.outerBorder);
  late final List<bool> _explicitInner =
      _explicitSettings(_innerSettings, AnyShapeBase.innerBorder);
  final Map<AnyShapeBase, Path> _paths = {};
  final Map<AnyShapeBase, bool> _directBands = {};
  final Map<List<AnyResolvedCorner>, bool> _simpleBands = Map.identity();
  final Map<(List<AnyResolvedCorner>, List<AnyResolvedCorner>), bool>
      _partitions = {};
  bool? _directPartition;
  List<Path>? _paintRegions;
  AnyRegions? _regionsMerged;
  AnyRegions? _regionsSeparate;

  int _wrap(int index) => index % count;
  double _offsetForBase(int side, AnyShapeBase base) => switch (base) {
        AnyShapeBase.innerBorder => sideInsideOffset[side],
        AnyShapeBase.outerBorder => -sideOutsideOffset[side],
        _ => 0,
      };

  /// A defensive copy of the final area, including empty or multiple contours.
  Path pathFor(AnyShapeBase base) => Path.from(_areaFor(base));
  Path get clipPath => pathFor(clipBase);
  Path get shadowPath => pathFor(shadowBase);
  Path? get backgroundPath => background == null || !background!.hasFill
      ? null
      : pathFor(backgroundBase);
  Path shiftedClipPath(Offset offset) => clipPath.shift(offset);
  Path shiftedShadowPath(Offset offset) => shadowPath.shift(offset);

  AnyRegions regions({required bool backgroundMerge}) =>
      backgroundMerge && !_hasEffects
          ? _regionsMerged ??= _buildRegions(true)
          : _regionsSeparate ??= _buildRegions(false);
  AnyRegions shiftedRegions(
          {required Offset offset, required bool backgroundMerge}) =>
      regions(backgroundMerge: backgroundMerge).withOffset(offset);
}
