import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;

import 'package:any_borders/contour.dart';

import 'box_border_profiles.dart';
import 'edge_profile.dart';
import 'src/geometry/core.dart' show PointConstruction;
import 'src/utils.dart';

enum BoxShape {
  rectangle,
  square,
  circle,
  pill,
}

/// Rectangular border with independent side and corner overrides.
class BoxBorder extends Border {
  /// Geometry profiles applied to the fitted edges by [BoxDecoration].
  final BoxBorderProfiles profiles;

  /// Paint-only gaps across opposing edges of the fitted box.
  final List<BoxBreak> breaks;

  /// Side used for the left edge.
  final Side? left;

  /// Side used for the top edge.
  final Side? top;

  /// Side used for the right edge.
  final Side? right;

  /// Side used for the bottom edge.
  final Side? bottom;

  /// Fallback side used by the top and bottom edges.
  final Side? horizontal;

  /// Fallback side used by the left and right edges.
  final Side? vertical;

  /// Shape corner used at the top-left point.
  final Corner? topLeft;

  /// Shape corner used at the top-right point.
  final Corner? topRight;

  /// Shape corner used at the bottom-right point.
  final Corner? bottomRight;

  /// Shape corner used at the bottom-left point.
  final Corner? bottomLeft;

  /// Explicit outer corner overrides; null derives them from the shape.
  final Corner? outerTopLeft;
  final Corner? outerTopRight;
  final Corner? outerBottomRight;
  final Corner? outerBottomLeft;

  /// Inner corner used at the top-left point.
  final Corner? innerTopLeft;

  /// Inner corner used at the top-right point.
  final Corner? innerTopRight;

  /// Inner corner used at the bottom-right point.
  final Corner? innerBottomRight;

  /// Inner corner used at the bottom-left point.
  final Corner? innerBottomLeft;

  const BoxBorder({
    double? ratio,
    BoxShape shape = BoxShape.rectangle,
    Corner? corners,
    super.outerCorners,
    super.innerCorners,
    super.sides,
    super.offset,
    this.profiles = const BoxBorderProfiles(),
    this.breaks = const [],
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.horizontal,
    this.vertical,
    this.topLeft,
    this.topRight,
    this.bottomRight,
    this.bottomLeft,
    this.outerTopLeft,
    this.outerTopRight,
    this.outerBottomRight,
    this.outerBottomLeft,
    this.innerTopLeft,
    this.innerTopRight,
    this.innerBottomRight,
    this.innerBottomLeft,
  }) : super(
          corners: shape == BoxShape.circle || shape == BoxShape.pill
              ? const RoundedCorner.infinity()
              : corners,
          ratio: shape == BoxShape.circle || shape == BoxShape.square
              ? 1.0
              : ratio,
        );

  /// Whole-side fallbacks in top, right, bottom, left construction order.
  @override
  List<Side> get resolvedSides => List<Side>.unmodifiable([
        top ?? horizontal ?? sides,
        right ?? vertical ?? sides,
        bottom ?? horizontal ?? sides,
        left ?? vertical ?? sides,
      ]);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is BoxBorder &&
        other.profiles == profiles &&
        listEquals(other.breaks, breaks) &&
        other.left == left &&
        other.top == top &&
        other.right == right &&
        other.bottom == bottom &&
        other.horizontal == horizontal &&
        other.vertical == vertical &&
        other.topLeft == topLeft &&
        other.topRight == topRight &&
        other.bottomRight == bottomRight &&
        other.bottomLeft == bottomLeft &&
        other.outerTopLeft == outerTopLeft &&
        other.outerTopRight == outerTopRight &&
        other.outerBottomRight == outerBottomRight &&
        other.outerBottomLeft == outerBottomLeft &&
        other.innerTopLeft == innerTopLeft &&
        other.innerTopRight == innerTopRight &&
        other.innerBottomRight == innerBottomRight &&
        other.innerBottomLeft == innerBottomLeft &&
        super == other;
  }

  @override
  int get hashCode => Object.hash(
        super.hashCode,
        breaks.isEmpty
            ? profiles
            : Object.hash(profiles, Object.hashAll(breaks)),
        left,
        top,
        right,
        bottom,
        horizontal,
        vertical,
        topLeft,
        topRight,
        bottomRight,
        bottomLeft,
        outerTopLeft,
        outerTopRight,
        outerBottomRight,
        outerBottomLeft,
        innerTopLeft,
        innerTopRight,
        innerBottomRight,
        innerBottomLeft,
      );
}

/// Rectangular [Decoration] with independent side and corner overrides.
class BoxDecoration extends Decoration {
  const BoxDecoration({
    BoxBorder border = const BoxBorder(),
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super(border: border);

  const BoxDecoration.multi({
    required List<BoxBorder> borders,
    super.primaryBorderIndex,
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super.multi(borders: borders);

  @override
  List<BoxBorder> get borders => super.borders.cast<BoxBorder>();

  @override
  BoxBorder get border => super.border as BoxBorder;

  @override
  Rect adjustBounds(
          Rect layoutBounds,
          TextDirection? textDirection,
          covariant BoxBorder border,
          double offset,
          List<double> sideOffsets) =>
      Utils.displaceBox(layoutBounds, offset,
          top: sideOffsets[0],
          right: sideOffsets[1],
          bottom: sideOffsets[2],
          left: sideOffsets[3]);

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? textDirection,
      covariant BoxBorder border, List<double> sideOffsets) {
    final resolved = border.resolvedSides;
    final sides = [
      for (var i = 0; i < resolved.length; i++)
        resolved[i].offset == sideOffsets[i]
            ? resolved[i]
            : resolved[i].copyWith(offset: sideOffsets[i]),
    ];
    if (bounds.isEmpty) return const [];
    final vertices = [
      point(
        bounds.topLeft,
        border: border,
        shape: border.topLeft,
        outer: border.outerTopLeft,
        inner: border.innerTopLeft,
        side: sides[0],
      ),
      point(
        bounds.topRight,
        border: border,
        shape: border.topRight,
        outer: border.outerTopRight,
        inner: border.innerTopRight,
        side: sides[1],
      ),
      point(
        bounds.bottomRight,
        border: border,
        shape: border.bottomRight,
        outer: border.outerBottomRight,
        inner: border.innerBottomRight,
        side: sides[2],
      ),
      point(
        bounds.bottomLeft,
        border: border,
        shape: border.bottomLeft,
        outer: border.outerBottomLeft,
        inner: border.innerBottomLeft,
        side: sides[3],
      ),
    ];
    // The overwhelmingly common box has no profile points to expand.
    if (identical(border.profiles, const BoxBorderProfiles()) &&
        border.breaks.isEmpty) {
      return vertices;
    }
    final profiles = border.profiles.resolvedProfiles;
    for (int i = 0; i < 4; i++) {
      final p = vertices[i], profile = profiles[i];
      if (profile is! WholeEdgeProfile &&
          border.breaks.isEmpty &&
          p.side.dash == null &&
          p.side.start == null &&
          p.side.end == null) {
        continue;
      }
      final edge = vertices[(i + 1) % 4].point - p.point;
      final segment = profile is WholeEdgeProfile
          ? _localSegment(profile.firstSegment(edge.distance, p.side), edge)
          : p.segment;
      vertices[i] = p.forBoxEdge(bounds, i, border.breaks, segment);
    }
    return [
      for (var i = 0; i < vertices.length; i++) ...[
        vertices[i],
        ..._profilePoints(
            vertices[i], vertices[(i + 1) % vertices.length], profiles[i]),
      ],
    ];
  }

  Segment _localSegment(Segment segment, Offset edge) {
    if (segment is! Biarc) return segment;
    final u = edge / edge.distance, v = Offset(-u.dy, u.dx);
    Offset map(Offset t) => u * t.dx + v * t.dy;
    return Biarc(
        startTangent: map(segment.startTangent),
        endTangent: map(segment.endTangent));
  }

  Iterable<Point> _profilePoints(
      Point start, Point end, EdgeProfile profile) sync* {
    final edge = end.point - start.point;
    final tangent = edge / edge.distance;
    // Box traversal is clockwise in screen coordinates.
    final inward = Offset(-tangent.dy, tangent.dx);
    for (final p in profile.buildPoints(edge.distance, start.side)) {
      yield p.inBoxProfile(
          start,
          start.point + tangent * p.point.dx + inward * p.point.dy,
          _localSegment(p.segment, edge));
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is BoxDecoration && super == other;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, BoxDecoration);
}
