import 'dart:math' as math;

import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:flutter/rendering.dart'
    show
        Axis,
        BoxConstraints,
        Clip,
        CrossAxisAlignment,
        FlexFit,
        MainAxisAlignment,
        MainAxisSize,
        RenderObject,
        TextBaseline,
        TextDirection,
        WrapAlignment;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ConstrainedBox,
        Directionality,
        ExcludeFocus,
        MultiChildRenderObjectWidget,
        ParentDataWidget,
        SizedBox,
        State,
        StatefulWidget,
        StatelessWidget,
        ValueKey,
        Widget,
        WidgetsBinding;

import 'render.dart';

part 'wrap.dart';

FlowDirection _direction(BuildContext context, TextDirection? explicit) =>
    (explicit ?? Directionality.maybeOf(context) ?? TextDirection.ltr) == TextDirection.rtl
    ? FlowDirection.rtl
    : FlowDirection.ltr;
AlignmentMode _main(MainAxisAlignment v) => AlignmentMode.values.byName(v.name);
AlignmentMode _cross(CrossAxisAlignment v) => AlignmentMode.values.byName(v.name);

/// A CSS Flex container supporting numeric and auto-shrinking children on each line.
class Flex extends StatelessWidget {
  const Flex({
    super.key,
    required this.direction,
    this.children = const [],
    this.mainAxisSize = MainAxisSize.max,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.textDirection,
    this.textBaseline,
    this.reverse = false,
    this.wrap = Wrapping.none,
    this.spacing = 0,
    this.gapBetween,
    this.runSpacing = 0,
    this.runAlignment = AlignmentMode.stretch,
    this.clipBehavior = Clip.none,
  });
  final Axis direction;
  final List<Widget> children;
  final MainAxisSize mainAxisSize;
  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;
  final TextDirection? textDirection;
  final TextBaseline? textBaseline;
  final bool reverse;
  final Wrapping wrap;
  final double spacing, runSpacing;
  final AlignmentMode runAlignment;

  /// Resolves one minimum gap for adjacent content endpoints (source indices).
  final double Function(int previous, int next)? gapBetween;
  final Clip clipBehavior;
  @override
  Widget build(BuildContext context) {
    final style = FlexStyle(
      axis: direction == Axis.horizontal ? LayoutAxis.horizontal : LayoutAxis.vertical,
      expandMain: mainAxisSize == MainAxisSize.max,
      direction: _direction(context, textDirection),
      reverse: reverse,
      wrap: wrap,
      gap: spacing,
      lineGap: runSpacing,
      justify: _main(mainAxisAlignment),
      align: _cross(crossAxisAlignment),
      alignContent: runAlignment,
    );
    return _Layout(
      style: style,
      expandWidth: false,
      expandHeight: false,
      baseline: textBaseline,
      clip: clipBehavior,
      gapBetween: gapBetween,
      children: children,
    );
  }
}

/// A horizontal [Flex].
class Row extends Flex {
  const Row({
    super.key,
    super.children,
    super.mainAxisSize,
    super.mainAxisAlignment,
    super.crossAxisAlignment,
    super.textDirection,
    super.textBaseline,
    super.reverse,
    super.wrap,
    super.spacing,
    super.gapBetween,
    super.runSpacing,
    super.runAlignment,
    super.clipBehavior,
  }) : super(direction: Axis.horizontal);
}

/// A vertical [Flex].
class Column extends Flex {
  const Column({
    super.key,
    super.children,
    super.mainAxisSize,
    super.mainAxisAlignment,
    super.crossAxisAlignment,
    super.textDirection,
    super.textBaseline,
    super.reverse,
    super.wrap,
    super.spacing,
    super.gapBetween,
    super.runSpacing,
    super.runAlignment,
    super.clipBehavior,
  }) : super(direction: Axis.vertical);
}

/// A CSS Grid. Lines start at one. Negative lines count back from the explicit end.
class Grid extends StatelessWidget {
  const Grid({
    super.key,
    this.columns = const [],
    this.rows = const [],
    this.autoColumns = const Track.auto(),
    this.autoRows = const Track.auto(),
    this.areas = const [],
    this.flow = GridFlow.row,
    this.columnGap = 0,
    this.rowGap = 0,
    this.justifyContent = AlignmentMode.stretch,
    this.alignContent = AlignmentMode.stretch,
    this.justifyItems = AlignmentMode.stretch,
    this.alignItems = AlignmentMode.stretch,
    this.textDirection,
    this.textBaseline,
    this.expandWidth = true,
    this.expandHeight = false,
    this.clipBehavior = Clip.none,
    this.children = const [],
  });
  final List<Track> columns, rows;
  final Track autoColumns, autoRows;
  final List<String> areas;
  final GridFlow flow;
  final double columnGap, rowGap;
  final AlignmentMode justifyContent, alignContent, justifyItems, alignItems;
  final TextDirection? textDirection;
  final TextBaseline? textBaseline;
  final bool expandWidth, expandHeight;
  final Clip clipBehavior;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => _Layout(
    style: GridStyle(
      columns: columns,
      rows: rows,
      autoColumns: autoColumns,
      autoRows: autoRows,
      areas: areas,
      flow: flow,
      direction: _direction(context, textDirection),
      columnGap: columnGap,
      rowGap: rowGap,
      justify: justifyContent,
      align: alignContent,
      justifyItems: justifyItems,
      alignItems: alignItems,
    ),
    expandWidth: expandWidth,
    expandHeight: expandHeight,
    baseline: textBaseline,
    clip: clipBehavior,
    children: children,
  );
}

abstract class _Metadata extends ParentDataWidget<LayoutParentData> {
  const _Metadata({super.key, required super.child});
  Object get settings;
  Cell? get _cell => null;
  NodeStyle Function(bool, double?)? get _flexStyle => null;
  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as LayoutParentData;
    final next = (runtimeType, settings);
    final changed = data.settings != next;
    data.settings = next;
    data.cell = _cell;
    data.wrap = this is WrapItem ? (this as WrapItem)._placement : null;
    data.expandedFlex = this is Expanded ? (this as Expanded).flex : null;
    data.flexStyle = _flexStyle;
    data.isSpacer = this is Spacer;
    final item = this;
    data.expandedCross = item is FlexItem ? item.expandedCross : null;
    data.compactCross = item is FlexItem ? item.compactCross : null;
    data.dryBaseline = item is FlexItem ? item.dryBaseline : null;
    if (changed) renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => Flex;
}

/// CSS basis, grow/shrink factors, size bounds in logical pixels and self alignment.
///
/// When axis-relative and physical bounds overlap, the larger minimum and the
/// smaller maximum apply. If an item's minimum exceeds its maximum, the minimum wins.
class FlexItem extends _Metadata {
  const FlexItem({
    super.key,
    required super.child,
    this.basis = const Dimension.auto(),
    this.grow = 0,
    this.shrink = 1,
    this.remainingMin,
    this.weight = 1,
    FlexFit? fit,
    this.minMain,
    this.maxMain,
    this.minCross,
    this.maxCross,
    this.minWidth,
    this.maxWidth,
    this.minHeight,
    this.maxHeight,
    this.alignSelf,
    this.adaptive,
    this.expandedCross,
    this.compactCross,
    this.dryBaseline,
  }) : fit = fit ?? (shrink == FlexShrink.auto ? FlexFit.loose : FlexFit.tight),
       assert(grow >= 0 && grow < double.infinity),
       assert(shrink >= 0),
       assert(weight > 0 && weight < double.infinity),
       assert(minMain == null || minMain >= 0 && minMain < double.infinity),
       assert(maxMain == null || maxMain >= 0),
       assert(minCross == null || minCross >= 0 && minCross < double.infinity),
       assert(maxCross == null || maxCross >= 0),
       assert(minWidth == null || minWidth >= 0 && minWidth < double.infinity),
       assert(maxWidth == null || maxWidth >= 0),
       assert(minHeight == null || minHeight >= 0 && minHeight < double.infinity),
       assert(maxHeight == null || maxHeight >= 0);
  final Dimension basis;
  final double grow, shrink, weight;

  /// Allocate the minimum left after siblings and gaps on this Flex line.
  /// [RemainingMin.fixed] takes that share exactly. [RemainingMin.grow] can
  /// use more, up to the remaining maximum. Peers share space by [weight].
  /// This replaces [basis], [grow], [shrink] and [fit], keeping size bounds.
  final RemainingMin? remainingMin;

  /// Width bounds in a row and height bounds in a column.
  final double? minMain, maxMain;

  /// Height bounds in a row and width bounds in a column, including during stretch.
  final double? minCross, maxCross;

  /// Width bounds in either orientation.
  final double? minWidth, maxWidth;

  /// Height bounds in either orientation.
  final double? minHeight, maxHeight;
  final CrossAxisAlignment? alignSelf;
  final FlexFit fit;
  final AdaptiveSize? adaptive;
  final double? expandedCross, compactCross;

  /// Optional declared distance from the top under a speculative offer.
  final double? Function(BoxConstraints, TextBaseline)? dryBaseline;

  /// Retains all layout settings when a composition styles the inner child.
  FlexItem withChild(Widget child) => FlexItem(
    key: key,
    basis: basis,
    grow: grow,
    shrink: shrink,
    remainingMin: remainingMin,
    weight: weight,
    fit: fit,
    minMain: minMain,
    maxMain: maxMain,
    minCross: minCross,
    maxCross: maxCross,
    minWidth: minWidth,
    maxWidth: maxWidth,
    minHeight: minHeight,
    maxHeight: maxHeight,
    alignSelf: alignSelf,
    adaptive: adaptive,
    expandedCross: expandedCross,
    compactCross: compactCross,
    dryBaseline: dryBaseline,
    child: child,
  );

  @override
  NodeStyle Function(bool, double?) get _flexStyle => _resolveStyle;

  NodeStyle _resolveStyle(bool row, double? gap) {
    Dimension bound(double? physical, double? logical, double Function(double, double) combine) {
      if (physical != null && logical != null) return Dimension.px(combine(physical, logical));
      final value = physical ?? logical;
      return value == null ? auto : Dimension.px(value);
    }

    return NodeStyle(
      minWidth: bound(minWidth, row ? minMain : minCross, math.max),
      maxWidth: bound(maxWidth, row ? maxMain : maxCross, math.min),
      minHeight: bound(minHeight, row ? minCross : minMain, math.max),
      maxHeight: bound(maxHeight, row ? maxCross : maxMain, math.min),
      flex: FlexChild(
        basis: basis,
        grow: grow,
        shrink: shrink,
        remainingMin: remainingMin,
        weight: weight,
        looseAllocation: fit == FlexFit.loose,
        adaptive: adaptive,
        gapBefore: gap,
        align: alignSelf == null ? null : _cross(alignSelf!),
      ),
    );
  }

  @override
  Object get settings => (
    basis,
    grow,
    shrink,
    remainingMin,
    weight,
    fit,
    minMain,
    maxMain,
    minCross,
    maxCross,
    minWidth,
    maxWidth,
    minHeight,
    maxHeight,
    alignSelf,
    adaptive,
    expandedCross,
    compactCross,
    dryBaseline,
  );
}

/// A [FlexItem] that can use up to its share of the remaining main-axis space.
///
/// Positive [flex] factors grow from a zero percentage basis. When the parent
/// shrink-wraps this axis, the basis falls back to the child's natural size.
/// A zero factor keeps the child's natural extent within its bounds.
/// Use [FlexFit.tight] or [Expanded] to fill the share.
class Flexible extends FlexItem {
  const Flexible({
    super.key,
    required super.child,
    num flex = 1,
    FlexFit fit = FlexFit.loose,
    super.minMain = 0,
    super.maxMain,
    super.minCross,
    super.maxCross,
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    super.alignSelf,
  }) : super(
         basis: flex == 0 ? auto : const Dimension.percent(0),
         grow: 1.0 * flex,
         shrink: flex == 0 ? 0 : 1,
         fit: fit,
       );

  double get flex => grow;
}

/// A tight [Flexible] that fills its share within its size bounds.
class Expanded extends Flexible {
  const Expanded({
    super.key,
    required super.child,
    super.flex,
    super.minMain,
    super.maxMain,
    super.minCross,
    super.maxCross,
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    super.alignSelf,
  }) : super(fit: FlexFit.tight);

  @override
  Expanded withChild(Widget child) => Expanded(
    key: key,
    flex: flex,
    minMain: minMain,
    maxMain: maxMain,
    minCross: minCross,
    maxCross: maxCross,
    minWidth: minWidth,
    maxWidth: maxWidth,
    minHeight: minHeight,
    maxHeight: maxHeight,
    alignSelf: alignSelf,
    child: child,
  );
}

/// An auto-shrinking [FlexItem] with a zero main-axis minimum by default.
class Shrinkable extends FlexItem {
  const Shrinkable({
    super.key,
    required super.child,
    double flex = 1,
    FlexFit fit = FlexFit.loose,
    double minMain = 0,
    super.maxMain,
    super.minCross,
    super.maxCross,
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    super.adaptive,
    super.expandedCross,
    super.compactCross,
    super.dryBaseline,
  }) : super(shrink: FlexShrink.auto, weight: flex, grow: fit == FlexFit.tight ? flex : 0, minMain: minMain, fit: fit);

  double get flex => weight;
}

/// A zero-basis item that grows into its share of surplus space.
class Spacer extends _Metadata {
  const Spacer({super.key, num flex = 1})
    : assert(flex > 0 && flex < double.infinity),
      flex = 1.0 * flex,
      super(child: const SizedBox.shrink());
  final double flex;
  @override
  NodeStyle Function(bool, double?) get _flexStyle => _resolveStyle;

  NodeStyle _resolveStyle(bool row, double? gap) {
    final child = FlexChild(basis: zero, grow: flex, isSpacer: true, gapBefore: gap);
    return row ? NodeStyle(minWidth: zero, flex: child) : NodeStyle(minHeight: zero, flex: child);
  }

  @override
  Object get settings => flex;
}

/// One-based grid position, positive spans or a rectangular named area.
class GridPlacement extends _Metadata {
  const GridPlacement({
    super.key,
    required super.child,
    this.columnStart,
    this.rowStart,
    this.columnSpan = 1,
    this.rowSpan = 1,
    this.area,
    this.justifySelf,
    this.alignSelf,
  });
  final int? columnStart, rowStart;
  final int columnSpan, rowSpan;
  final String? area;
  final AlignmentMode? justifySelf, alignSelf;
  @override
  Cell get _cell => Cell(
    columnStart: columnStart,
    rowStart: rowStart,
    columnSpan: columnSpan,
    rowSpan: rowSpan,
    area: area,
    justify: justifySelf,
    align: alignSelf,
  );

  @override
  Object get settings => (columnStart, rowStart, columnSpan, rowSpan, area, justifySelf, alignSelf);
  @override
  Type get debugTypicalAncestorWidgetClass => Grid;
}

class _Layout extends MultiChildRenderObjectWidget implements LayoutConfig {
  const _Layout({
    required this.style,
    required this.expandWidth,
    required this.expandHeight,
    required this.baseline,
    required this.clip,
    this.gapBetween,
    this.onLayout,
    required super.children,
  });
  @override
  final void Function(NodeLayout)? onLayout;
  @override
  final ContainerStyle style;
  @override
  final bool expandWidth, expandHeight;
  @override
  final TextBaseline? baseline;
  @override
  final Clip clip;
  @override
  final double Function(int, int)? gapBetween;
  @override
  RenderLayoutBox createRenderObject(BuildContext context) => RenderLayoutBox(this);
  @override
  void updateRenderObject(BuildContext context, RenderLayoutBox renderObject) {
    renderObject.config = this;
  }
}
