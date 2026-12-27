part of 'core.dart';

enum DashCap { flat, round }

/// Placement of a dash pattern along the fitted contour.
enum DashFlow {
  /// Carry the pattern across adjacent sides with matching dashes.
  continuous,

  /// Start at the requested phase on each authored side.
  restartPerSide,

  /// Center the first dash on each corner and fit repeats between corners.
  fitCorners,

  /// Extend each corner dash to cover the entire fitted turn.
  solidCorners;

  /// Corner fitting fixes the pattern's origin, so [Dash.phase] is ignored.
  bool get usesPhase => this == continuous || this == restartPerSide;
}

/// Which parts of a dash pattern may change length to fit the available space.
enum DashResize {
  /// Painted intervals between corners.
  dashes,

  /// Spaces between painted intervals. Explicit border breaks are unaffected.
  gaps,

  /// Allow the reserved corner portions to grow in the two corner flows.
  /// Ignored by [DashFlow.continuous] and [DashFlow.restartPerSide].
  corners,
}

/// Alternating painted/empty distances in logical pixels. Positive phase
/// advances into the pattern for continuous and per-side restarts. Both
/// corner flows ignore phase. Keep [pattern] and [resizing] immutable for
/// the lifetime of the decoration.
class Dash {
  final List<double> pattern;
  final double phase;
  final DashCap cap;
  final DashFlow flow;

  /// Fit whole repetitions by resizing the selected lengths proportionally.
  /// An empty set preserves exact distances in the two phase-based flows.
  /// Corner fitting requires at least one target.
  final Set<DashResize> resizing;

  const Dash(
      {required this.pattern,
      this.phase = 0,
      this.cap = DashCap.flat,
      this.flow = DashFlow.continuous,
      this.resizing = const {DashResize.dashes}});
  @override
  bool operator ==(Object other) =>
      other is Dash &&
      phase == other.phase &&
      cap == other.cap &&
      flow == other.flow &&
      setEquals(resizing, other.resizing) &&
      listEquals(pattern, other.pattern);
  @override
  int get hashCode => Object.hash(phase, cap, flow, Object.hashAll(pattern),
      Object.hashAllUnordered(resizing));

  void validate() {
    if (!flow.usesPhase && resizing.isEmpty) {
      throw ArgumentError(
          'Corner fitting requires at least one dash resize target.');
    }
    if (pattern.isEmpty ||
        !phase.isFinite ||
        pattern.any((d) => d <= 0 || !d.isFinite) ||
        !pattern.fold(0.0, (a, b) => a + b).isFinite) {
      throw ArgumentError(
          'Dash entries must be positive and finite, and phase finite.');
    }
  }

  // An ignored target must not restart a continuous pattern at a fill change.
  bool _samePattern(Dash other) {
    if (identical(this, other)) return true;
    if (flow != other.flow ||
        cap != other.cap ||
        !listEquals(pattern, other.pattern)) {
      return false;
    }
    if (!flow.usesPhase) return setEquals(resizing, other.resizing);
    return phase == other.phase &&
        resizing.contains(DashResize.dashes) ==
            other.resizing.contains(DashResize.dashes) &&
        resizing.contains(DashResize.gaps) ==
            other.resizing.contains(DashResize.gaps);
  }

  static Dash? _lerp(Dash? a, Dash? b, double t) {
    if (a == b) return a;
    if (a == null || b == null || a.pattern.length != b.pattern.length) {
      return t < .5 ? a : b;
    }
    return Dash(
        pattern: List.unmodifiable(List.generate(a.pattern.length,
            (i) => lerpDouble(a.pattern[i], b.pattern[i], t)!)),
        phase: lerpDouble(a.phase, b.phase, t)!,
        cap: t < .5 ? a.cap : b.cap,
        flow: t < .5 ? a.flow : b.flow,
        resizing: t < .5 ? a.resizing : b.resizing);
  }
}

/// Cross-section of a fitted side at a paint end or marker. Local x follows
/// traversal and y points from the outer to the inner boundary.
class SideFrame {
  final Offset outer, inner, tangent;

  /// Removed distance at a cut, or the combined trims at a point marker.
  final double gap;
  final double overhang;

  /// True at the start of a painted section. Always false for markers.
  final bool isStart;
  const SideFrame._(this.outer, this.inner, this.tangent, this.gap,
      this.overhang, this.isStart);
  Offset get center => (outer + inner) / 2;
  double get width => (inner - outer).distance;
  Offset at(double x, double y) =>
      center + tangent * x + geometryUnit(inner - outer) * y;
}

/// One paint cut on a fitted side, measured from its corner ownership split.
/// A zero [trim] preserves the join. Subclasses should implement value equality
/// and include all of their settings in their hash code.
abstract class SideEnd {
  final double trim;
  const SideEnd({required this.trim});

  /// Signed distances along the outer and inner rails from the cut.
  /// Each is limited to [limit] so neighboring cuts cannot cross.
  ({double outer, double inner}) boundaryOffsets(
          {required bool isStart, required double limit}) =>
      (outer: 0, inner: 0);

  /// Return a finite, connected chain from [SideFrame.outer] to
  /// [SideFrame.inner]. The renderer handles reversed traversal.
  List<CornerSegment> buildSegments(SideFrame frame);

  /// Override only if the cut stays within the untrimmed side on a simple
  /// contour. Complex contours always use the side's ownership mask.
  bool get requiresClipping => true;

  @mustCallSuper
  void validate() {
    if (!trim.isFinite || trim < 0) {
      throw ArgumentError.value(
          trim, 'trim', 'Must be finite and nonnegative.');
    }
  }

  SideEnd copyWith({double? trim});

  /// Called only for matching types. Override to interpolate extra settings.
  SideEnd lerpTo(covariant SideEnd other, double t) =>
      (t < .5 ? this : other).copyWith(trim: lerpDouble(trim, other.trim, t)!);

  static SideEnd? lerp(SideEnd? a, SideEnd? b, double t) {
    if (a == b || t <= 0) return a;
    if (t >= 1) return b;
    if (a == null) return b!.copyWith(trim: b.trim * t);
    if (b == null) return a.copyWith(trim: a.trim * (1 - t));
    if (a.runtimeType == b.runtimeType) return a.lerpTo(b, t);
    return (t < .5 ? a : b).copyWith(trim: lerpDouble(a.trim, b.trim, t)!);
  }
}

/// A filled overlay anchored at a resolved point or paired box break.
/// A null fill inherits the outgoing side's fill. With zero [overhang]
/// a point marker is clipped to both adjacent, untrimmed side areas.
abstract class Marker {
  final double overhang;
  final Fill? fill;
  const Marker({this.overhang = 0, this.fill});

  /// Return a filled path in contour coordinates. The renderer applies the
  /// clip and fill. Implement value equality for reusable marker settings.
  Path buildPath(SideFrame frame);

  /// Override only if [buildPath] already bounds the path across the border.
  bool get requiresOverhangClip => true;

  @mustCallSuper
  void validate() {
    if (!overhang.isFinite || overhang < 0) {
      throw ArgumentError.value(
          overhang, 'overhang', 'Must be finite and nonnegative.');
    }
  }

  @protected
  Fill? lerpFill(Marker other, double t) {
    final a = fill, b = other.fill;
    return a is Side && b is Side
        ? Side.lerp(a, b, t)
        : t < .5
            ? a
            : b;
  }

  /// Called only for matching types. The default switches at the midpoint.
  Marker lerpTo(covariant Marker other, double t) => t < .5 ? this : other;

  static Marker? lerp(Marker? a, Marker? b, double t) {
    if (a == b || t <= 0) return a;
    if (t >= 1) return b;
    if (a == null || b == null || a.runtimeType != b.runtimeType) {
      return t < .5 ? a : b;
    }
    return a.lerpTo(b, t);
  }
}

/// Horizontal breaks cross left and right. Vertical breaks cross top and
/// bottom. Position is a fraction of the fitted height or width. Each end
/// contributes its trim to the nominal gap along that axis.
class BoxBreak {
  final Axis axis;
  final double position;
  final SideEnd ends;
  final Marker? marker;

  const BoxBreak(
      {required this.axis,
      this.position = .5,
      required this.ends,
      this.marker});
  const BoxBreak.horizontal(
      {double position = .5, required SideEnd ends, Marker? marker})
      : this(
            axis: Axis.horizontal,
            position: position,
            ends: ends,
            marker: marker);
  const BoxBreak.vertical(
      {double position = .5, required SideEnd ends, Marker? marker})
      : this(
            axis: Axis.vertical,
            position: position,
            ends: ends,
            marker: marker);

  double get length => 2 * ends.trim;

  void validate() {
    if (!position.isFinite || !length.isFinite) {
      throw ArgumentError('A box break requires a finite position and gap.');
    }
    ends.validate();
    marker?.validate();
  }

  @override
  bool operator ==(Object other) =>
      other is BoxBreak &&
      axis == other.axis &&
      position == other.position &&
      ends == other.ends &&
      marker == other.marker;
  @override
  int get hashCode => Object.hash(axis, position, ends, marker);

  static BoxBreak _lerp(BoxBreak a, BoxBreak b, double t) {
    if (a.axis != b.axis) return t < .5 ? a : b;
    return BoxBreak(
        axis: a.axis,
        position: lerpDouble(a.position, b.position, t)!,
        ends: SideEnd.lerp(a.ends, b.ends, t)!,
        marker: Marker.lerp(a.marker, b.marker, t));
  }

  static List<BoxBreak> _list(List<BoxBreak> a, List<BoxBreak> b, double t) {
    if (identical(a, b) || a.length != b.length || a.isEmpty) {
      return t < .5 ? a : b;
    }
    return List.unmodifiable(
        [for (int i = 0; i < a.length; i++) _lerp(a[i], b[i], t)]);
  }
}

// Only box construction and layer interpolation need to carry edge ownership.
// Keep this extension out of the package exports.
@internal
extension PointConstruction on Point {
  Point forBoxEdge(
          Rect bounds, int index, List<BoxBreak> breaks, Segment segment) =>
      _copy(
          point,
          segment,
          side,
          breaks.isEmpty &&
                  side.dash == null &&
                  side.start == null &&
                  side.end == null
              ? null
              : _BoxEdgeInfo(bounds, index, breaks));

  Point inBoxProfile(Point start, Offset position, Segment segment) =>
      _copy(position, segment, side, start._boxEdge);

  Point withoutWidth() =>
      _copy(point, segment, side.copyWith(width: 0), _boxEdge);

  Point _copy(
          Offset position, Segment segment, Side side, _BoxEdgeInfo? edge) =>
      Point._(
          point: position,
          segment: segment,
          side: side,
          shape: shape,
          outer: outer,
          inner: inner,
          marker: marker,
          boxEdge: edge);
}

class _BoxEdgeInfo {
  final Rect bounds;
  final int edge;
  final List<BoxBreak> breaks;
  const _BoxEdgeInfo(this.bounds, this.edge, this.breaks);
  static _BoxEdgeInfo? _lerp(_BoxEdgeInfo? a, _BoxEdgeInfo? b, double t) {
    if (a == null || b == null) {
      final edge = a ?? b;
      if (edge == null || edge.breaks.isEmpty || (t < .5 ? a : b) != null) {
        return edge;
      }
      // Keep profiles grouped as their trims grow from zero. Only the box
      // break list itself switches at the midpoint.
      return _BoxEdgeInfo(edge.bounds, edge.edge, const []);
    }
    if (a.edge != b.edge) return t < .5 ? a : b;
    return _BoxEdgeInfo(
        Rect.lerp(a.bounds, b.bounds, t)!,
        a.edge,
        a.breaks.isEmpty && b.breaks.isEmpty
            ? const []
            : BoxBreak._list(a.breaks, b.breaks, t));
  }
}

void _validateEffects(List<Point> points) {
  for (final p in points) {
    p.side.dash?.validate();
    p.side.start?.validate();
    p.side.end?.validate();
    p.marker?.validate();
    for (final b in p._boxEdge?.breaks ?? const <BoxBreak>[]) {
      b.validate();
    }
  }
}
