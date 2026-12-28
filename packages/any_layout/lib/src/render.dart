import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        Clip,
        ClipRectLayer,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        LayerHandle,
        Offset,
        PaintingContext,
        Rect,
        RenderAbstractViewport,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderObject,
        RenderObjectVisitor,
        Size,
        TextBaseline;
import 'package:flutter/widgets.dart' show RenderAbstractLayoutBuilderMixin;

abstract interface class LayoutConfig {
  ContainerStyle get style;
  bool get expandWidth;
  bool get expandHeight;
  TextBaseline? get baseline;
  Clip get clip;
  double Function(int, int)? get gapBetween;
  void Function(NodeLayout)? get onLayout;
}

class LayoutParentData extends ContainerBoxParentData<RenderBox> {
  Object? settings;
  Cell? cell;
  WrapChild? wrap;
  double? expandedFlex;
  bool visible = true;
  NodeStyle Function(bool horizontal, double? gap)? flexStyle;
  bool isSpacer = false;
  double? expandedCross, compactCross;
  double? Function(BoxConstraints, TextBaseline)? dryBaseline;
}

BaselineKind? _baseline(TextBaseline? value) => switch (value) {
  TextBaseline.alphabetic => BaselineKind.alphabetic,
  TextBaseline.ideographic => BaselineKind.ideographic,
  null => null,
};
TextBaseline? _nativeBaseline(BaselineKind? value) => switch (value) {
  BaselineKind.alphabetic => TextBaseline.alphabetic,
  BaselineKind.ideographic => TextBaseline.ideographic,
  null => null,
};

/// Shared layout box. Track sizes, runs and overflow refer to the last live layout.
class RenderLayoutBox extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, LayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, LayoutParentData> {
  RenderLayoutBox(this._config);
  LayoutConfig _config;

  set config(LayoutConfig value) {
    final previous = _config;
    _config = value;
    // Rebuilding an unchanged flex in a retained, offscreen list item should
    // not invalidate that item's layout or its semantics.
    final before = previous.style, after = value.style;
    if (before is FlexStyle &&
        after is FlexStyle &&
        previous.expandWidth == value.expandWidth &&
        previous.expandHeight == value.expandHeight &&
        previous.baseline == value.baseline &&
        previous.clip == value.clip &&
        previous.gapBetween == null &&
        value.gapBetween == null &&
        before.axis == after.axis &&
        before.expandMain == after.expandMain &&
        before.direction == after.direction &&
        before.reverse == after.reverse &&
        before.wrap == after.wrap &&
        before.gap == after.gap &&
        before.lineGap == after.lineGap &&
        before.justify == after.justify &&
        before.align == after.align &&
        before.alignContent == after.alignContent) {
      return;
    }
    markNeedsLayout();
    if (previous.clip != value.clip) markNeedsSemanticsUpdate();
  }

  NodeLayout? _geometry;
  // Each stretching ancestor may need a different cross size. Only cache
  // natural sizes requested by a containing Flex, never offsets or children.
  Map<BoxConstraints, Size>? _natural;

  void _rememberNaturalSize(BoxConstraints bounds) {
    final sizes = _natural ??= {};
    // Bound retained offers by the nesting depth even during continuous drags.
    if (sizes.isNotEmpty && sizes.length >= depth && !sizes.containsKey(bounds)) {
      sizes.remove(sizes.keys.first);
    }
    sizes[bounds] = size;
  }

  @override
  void markNeedsLayout() {
    _natural = null;
    super.markNeedsLayout();
  }

  List<double> get resolvedColumns => _geometry?.columns ?? const [];
  List<double> get resolvedRows => _geometry?.rows ?? const [];

  /// Grid children in source order, relative to this box at the last live layout.
  List<GridItemPlacement> get resolvedPlacements => _geometry?.placements ?? const [];

  /// Visible Wrap rows in logical order with physical bounds relative to this box.
  List<LayoutRun> get resolvedRuns => _geometry?.runs ?? const [];
  Rect get overflowBounds {
    final r = _geometry?.overflow;
    return r == null ? Rect.zero : Rect.fromLTWH(r.x, r.y, r.width, r.height);
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! LayoutParentData) child.parentData = LayoutParentData();
  }

  LayoutResult _solve(
    BoxConstraints bounds,
    _Host host, {
    TextBaseline? baseline,
    IntrinsicSize width = IntrinsicSize.none,
    IntrinsicSize height = IntrinsicSize.none,
  }) {
    AxisOffer axis(double min, double max, bool expand, IntrinsicSize intrinsic) {
      final low = expand && max.isFinite && intrinsic == IntrinsicSize.none ? max : min;
      return AxisOffer(min: low, max: max, basis: low == max && max.isFinite ? max : null, intrinsic: intrinsic);
    }

    return computeLayout(
      host,
      this,
      LayoutInput(
        x: axis(bounds.minWidth, bounds.maxWidth, _config.expandWidth, width),
        y: axis(bounds.minHeight, bounds.maxHeight, _config.expandHeight, height),
        query: host.query,
        baseline: _baseline(baseline ?? _config.baseline),
      ),
    );
  }

  @override
  void performLayout() {
    if (_config.style case WrapStyle(columns: final int _)) {
      if (!constraints.hasBoundedWidth && firstChild != null) {
        throw FlutterError('Wrap.columns requires a bounded width.');
      }
    }
    final layout = _solve(constraints, _Host(this, QueryKind.live));
    final geometry = _geometry = layout[this];
    size = Size(geometry.rect.width, geometry.rect.height);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final item = layout[child];
      final data = child.parentData! as LayoutParentData;
      if (data.visible != item.visible) markNeedsSemanticsUpdate();
      data.visible = item.visible;
      data.offset = Offset(item.rect.x, item.rect.y);
    }
    _config.onLayout?.call(geometry);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final size = _prediction(constraints);
    return size == null ? constraints.smallest : Size(size.width, size.height);
  }

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      _prediction(constraints, baseline: baseline)?.baseline;

  Measurement _measureDry(
    BoxConstraints bounds, {
    TextBaseline? baseline,
    IntrinsicSize width = IntrinsicSize.none,
    IntrinsicSize height = IntrinsicSize.none,
    _DrySizes? cache,
  }) {
    final host = _Host(this, QueryKind.dry, cache);
    final otherGridBaseline =
        _config.style is GridStyle && baseline != null && baseline != (_config.baseline ?? TextBaseline.alphabetic);
    // A different requested baseline must use the cell's position from the
    // configured alignment. Switching the alignment itself can move that cell.
    final layout = _solve(bounds, host, baseline: otherGridBaseline ? null : baseline, width: width, height: height);
    final box = layout[this], source = box.baselineChild;
    var distance = baseline == null ? null : box.baseline;
    if (otherGridBaseline && source != null) {
      final cell = layout[source];
      final request = LayoutInput(
        x: cell.offer.x,
        y: cell.offer.y,
        query: QueryKind.dry,
        baseline: _baseline(baseline),
      );
      distance = cell.rect.y + (host.measure(source, request).baseline ?? cell.rect.height);
    }
    return Measurement(box.rect.width, box.rect.height, baseline: distance);
  }

  Measurement? _prediction(
    BoxConstraints bounds, {
    TextBaseline? baseline,
    IntrinsicSize width = IntrinsicSize.none,
    IntrinsicSize height = IntrinsicSize.none,
  }) {
    try {
      return _measureDry(bounds, baseline: baseline, width: width, height: height);
    } on UnsupportedMeasurement catch (error) {
      // Let RenderBox finish its dry-query bookkeeping before another live
      // layout. Deliver the SDK diagnostic through Flutter's error channel.
      assert(() {
        try {
          return debugCannotComputeDryLayout(reason: error.message);
        } on FlutterError catch (diagnostic, stack) {
          FlutterError.reportError(FlutterErrorDetails(exception: diagnostic, stack: stack, library: 'any_layout'));
          return true;
        }
      }());
      return null;
    }
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    if (baseline == _config.baseline && _geometry?.baseline != null) return _geometry!.baseline;
    final child = _geometry?.baselineChild as RenderBox?;
    if (child != null) {
      final distance =
          child.getDistanceToActualBaseline(baseline) ?? (_config.style is GridStyle ? child.size.height : null);
      if (distance != null) return distance + (child.parentData! as LayoutParentData).offset.dy;
    }
    if (_config.style is! WrapStyle) return defaultComputeDistanceToFirstActualBaseline(baseline);
    for (var item = firstChild; item != null; item = childAfter(item)) {
      final data = item.parentData! as LayoutParentData;
      if (!data.visible) continue;
      final distance = item.getDistanceToActualBaseline(baseline);
      if (distance != null) return data.offset.dy + distance;
    }
    return null;
  }

  double _intrinsic(bool horizontal, double other, IntrinsicSize type) {
    final b = horizontal ? BoxConstraints.tightForFinite(height: other) : BoxConstraints.tightForFinite(width: other);
    final r = _prediction(
      b,
      width: horizontal ? type : IntrinsicSize.none,
      height: horizontal ? IntrinsicSize.none : type,
    );
    return (horizontal ? r?.width : r?.height) ?? 0;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _intrinsic(true, height, IntrinsicSize.minContent);
  @override
  double computeMaxIntrinsicWidth(double height) => _intrinsic(true, height, IntrinsicSize.maxContent);
  @override
  double computeMinIntrinsicHeight(double width) => _intrinsic(false, width, IntrinsicSize.minContent);
  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsic(false, width, IntrinsicSize.maxContent);

  final LayerHandle<ClipRectLayer> _clipLayer = LayerHandle<ClipRectLayer>();
  bool get _canHide => _config.style is WrapStyle;
  void _paintChildren(PaintingContext context, Offset offset) {
    if (!_canHide) return defaultPaint(context, offset);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as LayoutParentData;
      if (data.visible) context.paintChild(child, offset + data.offset);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_config.clip == Clip.none) {
      _clipLayer.layer = null;
      _paintChildren(context, offset);
      return;
    }
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      _paintChildren,
      clipBehavior: _config.clip,
      oldLayer: _clipLayer.layer,
    );
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _config.clip == Clip.none ? null : Offset.zero & size;
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!_canHide) return defaultHitTestChildren(result, position: position);
    for (var child = lastChild; child != null; child = childBefore(child)) {
      final target = child, data = child.parentData! as LayoutParentData;
      if (data.visible &&
          result.addWithPaintOffset(
            offset: data.offset,
            position: position,
            hitTest: (result, point) => target.hitTest(result, position: point),
          )) {
        return true;
      }
    }
    return false;
  }

  @override
  bool paintsChild(RenderObject child) => (child.parentData! as LayoutParentData).visible;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (!_canHide) return super.visitChildrenForSemantics(visitor);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if ((child.parentData! as LayoutParentData).visible) visitor(child);
    }
  }

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}

// Nested boxes call _measureDry directly so UnsupportedMeasurement can cross
// the whole tree. Share predictions for this solve in place of getDryLayout's
// cache, including when an ancestor retries with a narrower allocation.
typedef _DrySizes = Map<(RenderLayoutBox, BoxConstraints, TextBaseline?, IntrinsicSize, IntrinsicSize), Measurement>;

BoxConstraints _constraints(LayoutInput input) =>
    BoxConstraints(minWidth: input.x.min, maxWidth: input.x.max, minHeight: input.y.min, maxHeight: input.y.max);

class _Host implements LayoutHost {
  _Host(this.parent, this.query, [this._drySizes]) : _layout = parent._config.style {
    final style = _layout;
    int? previous;
    for (var child = parent.firstChild; child != null; child = parent.childAfter(child)) {
      final data = child.parentData! as LayoutParentData;
      final index = ordered.length;
      if (style is! WrapStyle && data.wrap != null) throw FlutterError('WrapItem requires a Wrap.columns parent.');
      if (style is GridStyle) {
        if (data.flexStyle != null) throw FlutterError('Grid accepts ordinary children and GridPlacement.');
        styles[child] = NodeStyle(cell: data.cell);
      } else if (style is FlexStyle) {
        if (data.cell != null) throw FlutterError('GridPlacement requires a Grid parent.');
        final gapBetween = parent._config.gapBetween;
        final double? gap = gapBetween == null
            ? null
            : previous == null || data.isSpacer
            ? 0
            : gapBetween(previous, index);
        if (!data.isSpacer) previous = index;
        styles[child] =
            data.flexStyle?.call(style.axis == LayoutAxis.horizontal, gap) ??
            NodeStyle(flex: FlexChild(gapBefore: gap));
      } else if (style is WrapStyle) {
        final item = data.wrap;
        if (data.cell != null || data.flexStyle != null && (style.columns == null || data.expandedFlex == null)) {
          throw FlutterError('Wrap accepts ordinary children. Wrap.columns also accepts WrapItem and Expanded.');
        }
        if (style.columns == null && item != null && !item.isOverflow) {
          throw FlutterError('WrapItem requires a Wrap.columns parent.');
        }
        if (style.columns != null && (item?.span ?? 1) > style.columns!) {
          throw FlutterError('WrapItem.span exceeds the number of columns.');
        }
        final gap = index == 0 || item != null ? null : parent._config.gapBetween?.call(index - 1, index);
        styles[child] = NodeStyle(
          wrap: item ?? WrapChild(flex: data.expandedFlex ?? 1, gapBefore: gap),
        );
      }
      ordered.add(child);
    }
  }
  final RenderLayoutBox parent;
  final QueryKind query;
  _DrySizes? _drySizes;
  final _looseChildren = <RenderBox>{};
  final ContainerStyle _layout;
  final ordered = <RenderBox>[];
  final styles = <Object, NodeStyle>{};
  @override
  NodeStyle style(Object node) => node == parent ? const NodeStyle() : styles[node]!;
  @override
  ContainerStyle? containerStyle(Object node) => node == parent ? _layout : null;
  @override
  List<Object> children(Object node) => node == parent ? ordered : const [];

  // Intrinsic queries and Grid contributions can encounter a live-only
  // descendant behind a proxy. Flex basis measurements never need this walk.
  bool _hasLayoutOnlyDescendant(RenderObject object) {
    if (object is RenderAbstractLayoutBuilderMixin || object is RenderAbstractViewport) return true;
    var found = false;
    object.visitChildren((child) {
      if (!found) found = _hasLayoutOnlyDescendant(child);
    });
    return found;
  }

  @override
  Measurement measure(Object node, LayoutInput input) {
    final child = node as RenderBox;
    final constraints = _constraints(input);
    final baseline = input.preferredAxis == null ? _nativeBaseline(input.baseline) : null;
    if (input.query == QueryKind.live) {
      if (child is RenderLayoutBox &&
          _layout is FlexStyle &&
          (_layout.axis == LayoutAxis.horizontal ? !constraints.hasBoundedWidth : !constraints.hasBoundedHeight)) {
        // On a bounded line an unbounded measurement is only a preliminary
        // size. The final allocation always lays out the actual child. On
        // an unbounded line this may be the final layout, so never skip it.
        final bounded = _layout.axis == LayoutAxis.horizontal
            ? parent.constraints.hasBoundedWidth
            : parent.constraints.hasBoundedHeight;
        final cached = child._natural?[constraints];
        if (bounded && cached != null && constraints != child.constraints) {
          _looseChildren.add(child);
          return Measurement(cached.width, cached.height);
        }
        child.layout(constraints, parentUsesSize: true);
        child._rememberNaturalSize(constraints);
      } else {
        child.layout(constraints, parentUsesSize: true);
      }
      // A final allocation or stretch can tighten a previously loose offer.
      // Register the geometry dependency so a child-only change reaches the
      // parent even across that relayout boundary. A null baseline counts.
      if (_layout is FlexStyle && !constraints.isTight) _looseChildren.add(child);
      final needsGeometry = baseline != null || constraints.isTight && _looseChildren.contains(child);
      final distance = needsGeometry
          ? child.getDistanceToBaseline(baseline ?? TextBaseline.alphabetic, onlyReal: true)
          : null;
      return Measurement(child.size.width, child.size.height, baseline: baseline == null ? null : distance);
    }
    final data = child.parentData! as LayoutParentData;
    final flex = styles[child]!.flex;
    if (flex.remainingMin == null && flex.shrink == FlexShrink.auto && flex.adaptive != null) {
      final row = (parent._config.style as FlexStyle).axis == LayoutAxis.horizontal;
      final main = row ? input.x : input.y, cross = row ? input.y : input.x;
      final spec = flex.adaptive!, compact = main.max < spec.threshold;
      final c = (compact ? data.compactCross : data.expandedCross) ?? cross.exact;
      if (c != null && (baseline == null || data.dryBaseline != null)) {
        final m = main.constrain(compact ? spec.compact : spec.expanded);
        return Measurement(
          row ? m : cross.constrain(c),
          row ? cross.constrain(c) : m,
          baseline: baseline == null ? null : data.dryBaseline!(constraints, baseline),
        );
      }
    }
    if (input.preferredAxis != null && query == QueryKind.live) {
      // An automatic content minimum is an intrinsic query, independent of
      // the live measurements of the natural and allocated sizes.
      final horizontal = input.preferredAxis == LayoutAxis.horizontal;
      final axis = horizontal ? input.x : input.y;
      if (axis.intrinsic != IntrinsicSize.none && !_hasLayoutOnlyDescendant(child)) {
        final min = axis.intrinsic == IntrinsicSize.minContent;
        if (horizontal) {
          return Measurement(
            axis.constrain(min ? child.getMinIntrinsicWidth(input.y.max) : child.getMaxIntrinsicWidth(input.y.max)),
            input.y.min,
          );
        }
        return Measurement(
          input.x.min,
          axis.constrain(min ? child.getMinIntrinsicHeight(input.x.max) : child.getMaxIntrinsicHeight(input.x.max)),
        );
      }
      throw UnsupportedMeasurement('Measure this child during live layout.');
    }
    // During track sizing a proxy can hide a live-only child from Grid.
    // Let the solver retry this contribution with the resolved span width.
    if (_layout is GridStyle && query == QueryKind.live && _hasLayoutOnlyDescendant(child)) {
      throw UnsupportedMeasurement('Grid contribution requires live layout.');
    }
    if (child is RenderAbstractLayoutBuilderMixin<BoxConstraints, RenderBox>) {
      throw UnsupportedMeasurement('LayoutBuilder requires live layout or declared size and baseline metrics.');
    }
    if (child is RenderLayoutBox) {
      final sizes = _drySizes ??= {};
      final width = input.x.intrinsic, height = input.y.intrinsic;
      return sizes.putIfAbsent((
        child,
        constraints,
        baseline,
        width,
        height,
      ), () => child._measureDry(constraints, baseline: baseline, width: width, height: height, cache: sizes));
    }
    var probe = constraints;
    if (input.x.intrinsic != IntrinsicSize.none && !probe.hasTightWidth) {
      final w = input.x.intrinsic == IntrinsicSize.minContent
          ? child.getMinIntrinsicWidth(probe.maxHeight)
          : child.getMaxIntrinsicWidth(probe.maxHeight);
      probe = probe.tighten(width: w);
    }
    if (input.y.intrinsic != IntrinsicSize.none && !probe.hasTightHeight) {
      final h = input.y.intrinsic == IntrinsicSize.minContent
          ? child.getMinIntrinsicHeight(probe.maxWidth)
          : child.getMaxIntrinsicHeight(probe.maxWidth);
      probe = probe.tighten(height: h);
    }
    // Intrinsic contribution queries can reach an expanding box before its
    // grid area exists. Supply its natural opposite dimension on that axis.
    if (input.x.intrinsic != IntrinsicSize.none && !probe.hasBoundedHeight) {
      probe = probe.tighten(height: child.getMaxIntrinsicHeight(probe.maxWidth));
    }
    if (input.y.intrinsic != IntrinsicSize.none && !probe.hasBoundedWidth) {
      probe = probe.tighten(width: child.getMaxIntrinsicWidth(probe.maxHeight));
    }
    final size = probe.isTight ? probe.smallest : child.getDryLayout(probe);
    return Measurement(
      size.width,
      size.height,
      baseline: baseline == null ? null : child.getDryBaseline(probe, baseline),
    );
  }
}
