import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;

import 'package:any_borders/any_contour.dart';

import 'any_box_border_profiles.dart';
import 'any_edge_profile.dart';
import 'src/geometry/core.dart' show AnyBoxEdgeInfo;
import 'src/utils.dart';

enum AnyBoxShape {
  rectangle,
  square,
  circle,
  pill,
}

/// Rectangular border with independent side and corner overrides.
class AnyBoxBorder extends AnyBorder {
  /// Geometry profiles applied to the fitted edges by [AnyBoxDecoration].
  final AnyBoxBorderProfiles profiles;

  /// Paint-only gaps across opposing edges of the fitted box.
  final List<AnyBoxBreak> breaks;

  /// Side used for the left edge.
  final AnySide? left;

  /// Side used for the top edge.
  final AnySide? top;

  /// Side used for the right edge.
  final AnySide? right;

  /// Side used for the bottom edge.
  final AnySide? bottom;

  /// Fallback side used by the top and bottom edges.
  final AnySide? horizontal;

  /// Fallback side used by the left and right edges.
  final AnySide? vertical;

  /// Shape corner used at the top-left point.
  final AnyCorner? topLeft;

  /// Shape corner used at the top-right point.
  final AnyCorner? topRight;

  /// Shape corner used at the bottom-right point.
  final AnyCorner? bottomRight;

  /// Shape corner used at the bottom-left point.
  final AnyCorner? bottomLeft;

  /// Explicit outer corner overrides; null derives them from the shape.
  final AnyCorner? outerTopLeft;
  final AnyCorner? outerTopRight;
  final AnyCorner? outerBottomRight;
  final AnyCorner? outerBottomLeft;

  /// Inner corner used at the top-left point.
  final AnyCorner? innerTopLeft;

  /// Inner corner used at the top-right point.
  final AnyCorner? innerTopRight;

  /// Inner corner used at the bottom-right point.
  final AnyCorner? innerBottomRight;

  /// Inner corner used at the bottom-left point.
  final AnyCorner? innerBottomLeft;

  const AnyBoxBorder({
    double? ratio,
    AnyBoxShape shape = AnyBoxShape.rectangle,
    AnyCorner? corners,
    super.outerCorners,
    super.innerCorners,
    super.sides,
    super.offset,
    this.profiles = const AnyBoxBorderProfiles(),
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
          corners: shape == AnyBoxShape.circle || shape == AnyBoxShape.pill
              ? const RoundedCorner.infinity()
              : corners,
          ratio: shape == AnyBoxShape.circle || shape == AnyBoxShape.square
              ? 1.0
              : ratio,
        );

  /// Whole-side fallbacks in top, right, bottom, left construction order.
  @override
  List<AnySide> get resolvedSides => List<AnySide>.unmodifiable([
        top ?? horizontal ?? sides,
        right ?? vertical ?? sides,
        bottom ?? horizontal ?? sides,
        left ?? vertical ?? sides,
      ]);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is AnyBoxBorder &&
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

/// Rectangular [AnyDecoration] with independent side and corner overrides.
class AnyBoxDecoration extends AnyDecoration {
  const AnyBoxDecoration({
    AnyBoxBorder border = const AnyBoxBorder(),
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super(border: border);

  const AnyBoxDecoration.multi({
    required List<AnyBoxBorder> borders,
    super.primaryBorderIndex,
    super.shadows,
    super.clipBase,
    super.shadowBase,
    super.background,
    super.enableCache,
    super.offset,
  }) : super.multi(borders: borders);

  @override
  List<AnyBoxBorder> get borders => super.borders.cast<AnyBoxBorder>();

  @override
  AnyBoxBorder get border => super.border as AnyBoxBorder;

  @override
  Rect adjustBounds(
          Rect layoutBounds,
          TextDirection? textDirection,
          covariant AnyBoxBorder border,
          double offset,
          List<double> sideOffsets) =>
      AnyUtils.displaceBox(layoutBounds, offset,
          top: sideOffsets[0],
          right: sideOffsets[1],
          bottom: sideOffsets[2],
          left: sideOffsets[3]);

  @override
  List<AnyPoint> buildPoints(Rect bounds, TextDirection? textDirection,
      covariant AnyBoxBorder border, List<double> sideOffsets) {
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
    if (identical(border.profiles, const AnyBoxBorderProfiles()) &&
        border.breaks.isEmpty) {
      return vertices;
    }
    final profiles = border.profiles.resolvedProfiles;
    for (int i = 0; i < 4; i++) {
      final p = vertices[i], profile = profiles[i];
      if (profile is! AnyWholeEdgeProfile &&
          border.breaks.isEmpty &&
          p.side.dash == null &&
          p.side.start == null &&
          p.side.end == null) {
        continue;
      }
      final edge = vertices[(i + 1) % 4].point - p.point;
      final segment = profile is AnyWholeEdgeProfile
          ? _localSegment(profile.firstSegment(edge.distance, p.side), edge)
          : p.segment;
      vertices[i] = AnyPoint(
          point: p.point,
          shape: p.shape,
          side: p.side,
          marker: p.marker,
          outer: p.outer,
          inner: p.inner,
          segment: segment,
          boxEdge: border.breaks.isNotEmpty ||
                  p.side.dash != null ||
                  p.side.start != null ||
                  p.side.end != null
              ? AnyBoxEdgeInfo(bounds, i, border.breaks)
              : null);
    }
    return [
      for (var i = 0; i < vertices.length; i++) ...[
        vertices[i],
        ..._profilePoints(
            vertices[i], vertices[(i + 1) % vertices.length], profiles[i]),
      ],
    ];
  }

  AnySegment _localSegment(AnySegment segment, Offset edge) {
    if (segment is! AnyBiarc) return segment;
    final u = edge / edge.distance, v = Offset(-u.dy, u.dx);
    Offset map(Offset t) => u * t.dx + v * t.dy;
    return AnyBiarc(
        startTangent: map(segment.startTangent),
        endTangent: map(segment.endTangent));
  }

  Iterable<AnyPoint> _profilePoints(
      AnyPoint start, AnyPoint end, AnyEdgeProfile profile) sync* {
    final edge = end.point - start.point;
    final tangent = edge / edge.distance;
    // Box traversal is clockwise in screen coordinates.
    final inward = Offset(-tangent.dy, tangent.dx);
    for (final p in profile.buildPoints(edge.distance, start.side)) {
      yield AnyPoint(
        point: start.point + tangent * p.point.dx + inward * p.point.dy,
        side: p.side,
        segment: _localSegment(p.segment, edge),
        boxEdge: start.boxEdge,
        marker: p.marker,
        shape: p.shape,
        outer: p.outer,
        inner: p.inner,
      );
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is AnyBoxDecoration && super == other;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, AnyBoxDecoration);
}
