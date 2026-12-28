part of 'layout.dart';

AlignmentMode _wrapAlignment(WrapAlignment value) => switch (value) {
  WrapAlignment.start => AlignmentMode.start,
  WrapAlignment.end => AlignmentMode.end,
  WrapAlignment.center => AlignmentMode.center,
  WrapAlignment.spaceBetween => AlignmentMode.spaceBetween,
  WrapAlignment.spaceAround => AlignmentMode.spaceAround,
  WrapAlignment.spaceEvenly => AlignmentMode.spaceEvenly,
};

/// Horizontal runs. Each child gets the available width as a loose limit.
/// Use [Wrap.columns] to divide each row into independently weighted tracks.
class Wrap extends StatefulWidget {
  const Wrap({
    super.key,
    this.children = const [],
    this.spacing = 0,
    this.runSpacing = 0,
    this.gapBetween,
    this.alignment = WrapAlignment.start,
    this.overflowAlignment,
    this.runAlignment = WrapAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.textDirection,
    this.textBaseline,
    this.clipBehavior = Clip.none,
    this.maxRuns,
    this.expanded = false,
    this.overflowBuilder,
    this.onVisibleLayoutChanged,
  }) : columns = null,
       assert(maxRuns == null || maxRuns > 0),
       assert(overflowBuilder == null || maxRuns != null);

  /// Fills the bounded width. Empty columns retain their shares in the last row.
  const Wrap.columns({
    super.key,
    required int columns,
    this.children = const [],
    this.spacing = 0,
    this.runSpacing = 0,
    this.alignment = WrapAlignment.start,
    this.overflowAlignment,
    this.runAlignment = WrapAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.textDirection,
    this.textBaseline,
    this.clipBehavior = Clip.none,
  }) : assert(columns > 0),
       columns = columns,
       gapBetween = null,
       maxRuns = null,
       expanded = false,
       overflowBuilder = null,
       onVisibleLayoutChanged = null;

  final List<Widget> children;
  final int? columns;
  final double spacing, runSpacing;

  /// Distributes extra width within each run, following [textDirection].
  /// In a partial [Wrap.columns] row, child widths keep their allocated shares.
  final WrapAlignment alignment;

  /// Overrides [alignment] for every run when more than one run is visible.
  /// A Wrap collapsed to a single run still uses [alignment].
  final WrapAlignment? overflowAlignment;

  /// Distributes extra height among the visible runs, from top to bottom.
  final WrapAlignment runAlignment;

  /// Positions children vertically within a run. Defaults to start for
  /// natural runs and center for [Wrap.columns].
  final CrossAxisAlignment crossAxisAlignment;
  final TextDirection? textDirection;
  final TextBaseline? textBaseline;
  final Clip clipBehavior;

  /// Source indices of an adjacent content pair. A new run has no leading gap.
  final double Function(int previous, int next)? gapBetween;
  final int? maxRuns;
  final bool expanded;

  /// A measured trailing action. When expanded, the hidden count is zero.
  final Widget Function(BuildContext context, int hiddenCount)? overflowBuilder;

  /// Delivered after layout when the visible content count or overflow changes.
  final void Function(({int visibleCount, bool collapsible}) value)? onVisibleLayoutChanged;

  @override
  State<Wrap> createState() => _WrapState();
}

class _WrapState extends State<Wrap> {
  late int _visible = widget.children.length;
  late int _hidden = widget.children.isEmpty ? 0 : 1;
  bool _collapsible = false;
  ({int visibleCount, bool collapsible})? _reported;
  NodeLayout? _pending;
  final _measuredWidths = <int, double>{};
  double _reserved = 0;
  double? _lastWidth;

  @override
  void didUpdateWidget(Wrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pending = null;
    _measuredWidths.clear();
    _reserved = 0;
    if (!_collapsible || widget.expanded || widget.maxRuns == null) _visible = widget.children.length;
    if (oldWidget.children.length != widget.children.length || oldWidget.expanded != widget.expanded) {
      _hidden = widget.children.isEmpty ? 0 : 1;
    }
  }

  // Layout can run multiple times before paint. Only the last allocation
  // determines the label and focus exclusions that should survive the frame.
  void _schedule(NodeLayout result) {
    final scheduled = _pending != null;
    _pending = result;
    if (scheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final layout = _pending;
      _pending = null;
      if (!mounted || layout == null) return;
      final count = widget.children.length - layout.visibleCount;
      final width = layout.offer.x.max;
      final grew = _lastWidth != null && width > _lastWidth!;
      _lastWidth = width;
      // On widening, a previous +10 can itself prevent the narrower +9 and
      // one more child from fitting. Probe the smaller count once.
      final retry = grew && count > 1 && count == _hidden;
      final nextCount = retry ? count - 1 : count;
      final labelChanged =
          widget.overflowBuilder != null && layout.collapsible && !widget.expanded && nextCount != _hidden;
      if (labelChanged) {
        final action = layout.runs.last.children.last;
        if (retry) {
          _measuredWidths.clear();
          _reserved = 0;
        } else {
          _measuredWidths[_hidden] = action.bounds.width;
        }
        // A custom label can get narrower as its count grows. Break cycles
        // by retaining the widest measured action for this configuration.
        if (_measuredWidths.containsKey(nextCount)) _reserved = _measuredWidths.values.reduce(math.max);
      } else {
        _measuredWidths.clear();
      }
      if (widget.maxRuns != null &&
          (labelChanged || _visible != layout.visibleCount || _collapsible != layout.collapsible)) {
        setState(() {
          _visible = layout.visibleCount;
          _hidden = nextCount;
          _collapsible = layout.collapsible;
        });
      }
      final next = (visibleCount: layout.visibleCount, collapsible: layout.collapsible);
      if (!labelChanged && next != _reported) {
        _reported = next;
        widget.onVisibleLayoutChanged?.call(next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.overflowBuilder;
    final overflowAlignment = widget.overflowAlignment;
    final limited = widget.maxRuns != null;
    final style = WrapStyle(
      columns: widget.columns,
      direction: _direction(context, widget.textDirection),
      gap: widget.spacing,
      runGap: widget.runSpacing,
      justify: _wrapAlignment(widget.alignment),
      overflowAlignment: overflowAlignment == null ? null : _wrapAlignment(overflowAlignment),
      align: _cross(widget.crossAxisAlignment),
      alignContent: _wrapAlignment(widget.runAlignment),
      maxRuns: widget.maxRuns,
      expanded: widget.expanded,
    );
    return _Layout(
      style: style,
      expandWidth: false,
      expandHeight: false,
      baseline: widget.textBaseline,
      clip: widget.clipBehavior,
      gapBetween: widget.gapBetween,
      onLayout: limited || widget.onVisibleLayoutChanged != null ? _schedule : null,
      children: !limited
          ? widget.children
          : [
              for (final (index, child) in widget.children.indexed)
                ExcludeFocus(
                  key: child.key == null ? null : ValueKey(child.key),
                  excluding: !widget.expanded && index >= _visible,
                  child: child,
                ),
              if (builder != null)
                WrapItem._overflow(
                  child: ExcludeFocus(
                    excluding: !_collapsible,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: _reserved),
                      child: builder(context, widget.expanded ? 0 : _hidden),
                    ),
                  ),
                ),
            ],
    );
  }
}

/// A child of [Wrap.columns]. [flex] weights the first column and each
/// remaining column in the span contributes one additional unit.
class WrapItem extends _Metadata {
  const WrapItem({super.key, required super.child, this.span = 1, this.flex = 1})
    : assert(span > 0),
      assert(flex > 0 && flex < double.infinity),
      _overflow = false;
  const WrapItem._overflow({required super.child})
    : span = 1,
      flex = 1,
      _overflow = true,
      super(key: const ValueKey(#wrapOverflow));
  final int span;
  final double flex;
  final bool _overflow;
  WrapChild get _placement => WrapChild(span: span, flex: flex, isOverflow: _overflow);
  @override
  Object get settings => (span, flex, _overflow);
  @override
  Type get debugTypicalAncestorWidgetClass => Wrap;
}
