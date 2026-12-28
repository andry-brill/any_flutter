import 'package:any_layout_engine/any_layout_engine.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer, kPrimaryButton;
// SDK Material descendants in existing apps need their own Theme and ink ancestor in the overlay.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show Material, MaterialType, Theme;
import 'package:flutter/widgets.dart';

import 'layout.dart' as layout;
import 'render.dart' show RenderLayoutBox;

/// A single move in the list of movable items, excluding fixed children.
///
/// [finalIndex] is the item's index after the move. For example, moving the
/// first of three items to the end has indices 0 and 2, and [insertionIndex] 3.
@immutable
final class ReorderMove {
  const ReorderMove({required this.oldIndex, required this.finalIndex})
    : assert(oldIndex >= 0),
      assert(finalIndex >= 0);

  /// Converts a boundary in the original list to a move. Either boundary
  /// immediately beside the original item produces the same no-op.
  const ReorderMove.fromInsertionIndex({required int oldIndex, required int insertionIndex})
    : this(oldIndex: oldIndex, finalIndex: insertionIndex > oldIndex ? insertionIndex - 1 : insertionIndex);

  /// The index at pickup, before any drag previews.
  final int oldIndex;

  /// Where to insert the item after removing it from [oldIndex].
  final int finalIndex;

  /// The equivalent boundary before removal. A no-op uses [oldIndex].
  int get insertionIndex => isForward ? finalIndex + 1 : finalIndex;

  /// Whether the item stays in its original position.
  bool get isNoOp => oldIndex == finalIndex;

  /// Whether the item moves toward the end of the list.
  bool get isForward => finalIndex > oldIndex;

  /// Whether the item moves toward the start of the list.
  bool get isBackward => finalIndex < oldIndex;

  /// Moves the item in place, preserving the relative order of other items.
  ///
  /// [items] may have a fixed length. Both indices must be valid element
  /// indices or a [RangeError] is thrown before the list is changed.
  void applyTo<T>(List<T> items) {
    RangeError.checkValidIndex(oldIndex, items, 'oldIndex');
    RangeError.checkValidIndex(finalIndex, items, 'finalIndex');
    if (isNoOp) return;
    final item = items[oldIndex];
    if (isForward) {
      items.setRange(oldIndex, finalIndex, items, oldIndex + 1);
    } else {
      items.setRange(finalIndex + 1, oldIndex + 1, items, finalIndex);
    }
    items[finalIndex] = item;
  }

  @override
  bool operator ==(Object other) =>
      other is ReorderMove && oldIndex == other.oldIndex && finalIndex == other.finalIndex;

  @override
  int get hashCode => Object.hash(oldIndex, finalIndex);

  @override
  String toString() => 'ReorderMove(oldIndex: $oldIndex, finalIndex: $finalIndex)';
}

/// Builds a passive drag copy. [index] counts only movable items at pickup.
typedef ReorderProxyBuilder = Widget Function(BuildContext context, Widget child, int index);

/// Marks a keyed, movable child. Place slot metadata such as [layout.GridPlacement]
/// outside this widget so the destination retains its span during a drag.
class ReorderableItem extends StatelessWidget {
  const ReorderableItem({required Key key, required this.child}) : super(key: key);
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Starts a drag on pointer down for the nearest [ReorderableItem].
/// Outside a reorderable collection or when disabled, this just builds [child].
class ReorderableDragStartListener extends StatelessWidget {
  const ReorderableDragStartListener({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_HandleScope>();
    final owner = scope?.owner;
    if (!enabled || owner == null) return child;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.buttons == kPrimaryButton) owner._start(scope!.slot, event);
      },
      onPointerMove: owner._update,
      onPointerUp: (event) => owner._finish(event.pointer),
      onPointerCancel: (event) => owner._finish(event.pointer, cancelled: true),
      child: child,
    );
  }
}

class _HandleScope extends InheritedWidget {
  const _HandleScope({this.owner, this.slot = -1, required super.child});
  final _CollectionState? owner;
  final int slot;
  @override
  bool updateShouldNotify(_HandleScope oldWidget) => owner != oldWidget.owner || slot != oldWidget.slot;
}

/// Natural or fixed-column wrapping with movable and fixed children.
class ReorderableWrap extends _ReorderableCollection {
  const ReorderableWrap({
    super.key,
    required super.onMove,
    super.canDrag,
    super.canMove,
    super.onReorderStart,
    super.onReorderEnd,
    super.dragEnabled,
    super.dragMembership,
    super.proxyBuilder,
    super.padding,
    super.textDirection,
    super.clipBehavior,
    super.children,
    this.spacing = 0,
    this.runSpacing = 0,
    this.gapBetween,
    this.alignment = WrapAlignment.start,
    this.overflowAlignment,
    this.runAlignment = WrapAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.textBaseline,
  }) : columns = null;

  /// Fixed slots accept [layout.WrapItem] spans and [layout.Expanded] weights.
  const ReorderableWrap.columns({
    super.key,
    required int columns,
    required super.onMove,
    super.canDrag,
    super.canMove,
    super.onReorderStart,
    super.onReorderEnd,
    super.dragEnabled,
    super.dragMembership,
    super.proxyBuilder,
    super.padding,
    super.textDirection,
    super.clipBehavior,
    super.children,
    this.spacing = 0,
    this.runSpacing = 0,
    this.alignment = WrapAlignment.start,
    this.overflowAlignment,
    this.runAlignment = WrapAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.textBaseline,
  }) : assert(columns > 0),
       columns = columns,
       gapBetween = null;

  final int? columns;
  final double spacing, runSpacing;
  final double Function(int previous, int next)? gapBetween;

  /// Distributes extra width within each run as in [layout.Wrap.alignment].
  final WrapAlignment alignment;

  /// Overrides [alignment] for multiple visible runs as in [layout.Wrap.overflowAlignment].
  final WrapAlignment? overflowAlignment;

  /// Distributes extra height among runs as in [layout.Wrap.runAlignment].
  final WrapAlignment runAlignment;

  final CrossAxisAlignment crossAxisAlignment;
  final TextBaseline? textBaseline;

  @override
  Widget _layout(Key key, List<Widget> entries) => columns == null
      ? layout.Wrap(
          key: key,
          spacing: spacing,
          runSpacing: runSpacing,
          gapBetween: gapBetween,
          alignment: alignment,
          overflowAlignment: overflowAlignment,
          runAlignment: runAlignment,
          crossAxisAlignment: crossAxisAlignment,
          textDirection: textDirection,
          textBaseline: textBaseline,
          clipBehavior: clipBehavior,
          children: entries,
        )
      : layout.Wrap.columns(
          key: key,
          columns: columns!,
          spacing: spacing,
          runSpacing: runSpacing,
          alignment: alignment,
          overflowAlignment: overflowAlignment,
          runAlignment: runAlignment,
          crossAxisAlignment: crossAxisAlignment,
          textDirection: textDirection,
          textBaseline: textBaseline,
          clipBehavior: clipBehavior,
          children: entries,
        );

  @override
  Widget _place(Widget slot, Widget source, Key key, Widget content) {
    if (columns == null) return KeyedSubtree(key: key, child: content);
    final flex = switch (source) {
      layout.Expanded() => source.flex,
      layout.WrapItem() => source.flex,
      _ => 1.0,
    };
    return layout.WrapItem(key: key, span: slot is layout.WrapItem ? slot.span : 1, flex: flex, child: content);
  }
}

/// A row-flow Grid. Movable slots must occur in source order. Ordinary children
/// and placements without a [ReorderableItem] remain fixed.
class ReorderableGrid extends _ReorderableCollection {
  const ReorderableGrid({
    super.key,
    required super.onMove,
    super.canDrag,
    super.canMove,
    super.onReorderStart,
    super.onReorderEnd,
    super.dragEnabled,
    super.dragMembership,
    super.proxyBuilder,
    super.padding,
    super.textDirection,
    super.clipBehavior,
    super.children,
    this.columns = const [],
    this.rows = const [],
    this.autoColumns = const Track.auto(),
    this.autoRows = const Track.auto(),
    this.areas = const [],
    this.flow = GridFlow.row,
    this.columnGap = 0,
    this.rowGap = 0,
    this.expandWidth = true,
    this.expandHeight = false,
    this.justifyContent = AlignmentMode.stretch,
    this.alignContent = AlignmentMode.stretch,
    this.justifyItems = AlignmentMode.stretch,
    this.alignItems = AlignmentMode.stretch,
    this.textBaseline,
  });
  final List<Track> columns, rows;
  final Track autoColumns, autoRows;
  final List<String> areas;
  final GridFlow flow;
  final double columnGap, rowGap;
  final bool expandWidth, expandHeight;
  final AlignmentMode justifyContent, alignContent, justifyItems, alignItems;
  final TextBaseline? textBaseline;

  @override
  Widget _layout(Key key, List<Widget> entries) {
    if (flow != GridFlow.row) {
      throw FlutterError(
        'ReorderableGrid requires GridFlow.row. Dense and column flows can change the visual insertion order.',
      );
    }
    return layout.Grid(
      key: key,
      columns: columns,
      rows: rows,
      autoColumns: autoColumns,
      autoRows: autoRows,
      areas: areas,
      columnGap: columnGap,
      rowGap: rowGap,
      justifyContent: justifyContent,
      alignContent: alignContent,
      justifyItems: justifyItems,
      alignItems: alignItems,
      textDirection: textDirection,
      textBaseline: textBaseline,
      expandWidth: expandWidth,
      expandHeight: expandHeight,
      clipBehavior: clipBehavior,
      children: entries,
    );
  }

  @override
  Widget _place(Widget slot, Widget source, Key key, Widget content) {
    final cell = slot is layout.GridPlacement ? slot : null;
    return layout.GridPlacement(
      key: key,
      rowStart: cell?.rowStart,
      columnStart: cell?.columnStart,
      rowSpan: cell?.rowSpan ?? 1,
      columnSpan: cell?.columnSpan ?? 1,
      area: cell?.area,
      alignSelf: cell?.alignSelf,
      justifySelf: cell?.justifySelf,
      child: content,
    );
  }
}

abstract class _ReorderableCollection extends StatefulWidget {
  const _ReorderableCollection({
    super.key,
    required this.onMove,
    this.canDrag,
    this.canMove,
    this.onReorderStart,
    this.onReorderEnd,
    this.dragEnabled = true,
    this.dragMembership,
    this.proxyBuilder,
    this.padding = EdgeInsets.zero,
    this.textDirection,
    this.clipBehavior = Clip.none,
    this.children = const [],
  });

  /// Whether a movable item can be picked up. Checked again before committing.
  /// A denied pickup leaves the pointer available for other gestures.
  final bool Function(int index)? canDrag;

  /// Whether to preview a move from the original index. Checked again at drop.
  /// A rejected destination can be crossed without ending the drag.
  final bool Function(ReorderMove move)? canMove;

  /// Called once on pickup with the index among movable items.
  final ValueChanged<int>? onReorderStart;

  /// Commits a changed, accepted drop before [onReorderEnd]. Use
  /// [ReorderMove.applyTo] to update the list of movable items.
  final ValueChanged<ReorderMove> onMove;

  /// Called with the final movable index, or the pickup index if the drag
  /// was cancelled, rejected or unchanged.
  final ValueChanged<int>? onReorderEnd;

  final bool dragEnabled;

  /// Extra identity values, for example the members represented by a group.
  /// A change during a drag cancels the pending move.
  final List<Object?>? dragMembership;
  final ReorderProxyBuilder? proxyBuilder;
  final EdgeInsetsGeometry padding;
  final TextDirection? textDirection;
  final Clip clipBehavior;
  final List<Widget> children;

  Widget _layout(Key key, List<Widget> entries);
  Widget _place(Widget slot, Widget source, Key key, Widget content);

  @override
  State<_ReorderableCollection> createState() => _CollectionState();
}

ReorderableItem? _item(Widget slot) {
  final child = switch (slot) {
    layout.GridPlacement() => slot.child,
    layout.WrapItem() => slot.child,
    layout.Expanded() => slot.child,
    _ => slot,
  };
  return child is ReorderableItem ? child : null;
}

// Keep the reconciliation key on the direct layout child. Slot metadata can
// change without replacing the subtree or moving the item's focus resources.
class _ItemKey extends ValueKey<Key> {
  const _ItemKey(super.value);
}

typedef _Target = ({int slot, LayoutRect bounds, LayoutRect cell, EdgeInsets padding});

class _Drag {
  _Drag(PointerDownEvent event, this.source, this.start, this.size, this.padding, this.overlayBox, Offset topLeft)
    : pointer = event.pointer,
      origin = ValueNotifier(overlayBox.globalToLocal(topLeft)),
      anchor = event.position - topLeft {
    // Only an admitted drag should claim the pointer from taps and scrolls.
    _recognizer.addPointer(event);
  }
  final _recognizer = EagerGestureRecognizer();
  final int pointer, source, start;
  final Size size;
  final EdgeInsets padding;
  final RenderBox overlayBox;
  final Offset anchor;
  final ValueNotifier<Offset> origin;
  late final OverlayEntry overlay;
  Duration? lastMove;
  late int previewIndex = start;
  ReorderMove? proposal;

  void preview(List<int> order, int index) {
    ReorderMove(oldIndex: previewIndex, finalIndex: index).applyTo(order);
    previewIndex = index;
  }

  void dispose() {
    _recognizer.dispose();
    overlay.remove();
    overlay.dispose();
    origin.dispose();
  }
}

// Only the order of the movable entries is speculative. The caller owns the
// committed list, and fixed widgets stay in their original slots throughout.
class _CollectionState extends State<_ReorderableCollection> {
  final _layoutKey = GlobalKey();
  final _positions = <int, int>{};
  final _order = <int>[];
  List<Object?>? _membership;
  _Drag? _drag;
  TextDirection get _direction => widget.textDirection ?? Directionality.maybeOf(context) ?? TextDirection.ltr;
  RenderLayoutBox? get _box => _layoutKey.currentContext?.findRenderObject() as RenderLayoutBox?;

  @override
  void initState() {
    super.initState();
    _readEntries();
  }

  void _readEntries() {
    _positions.clear();
    _order.clear();
    _membership = widget.dragMembership?.toList();
    final seen = <Key>{};
    for (final (i, slot) in widget.children.indexed) {
      final item = _item(slot);
      if (item == null) continue;
      if (!seen.add(item.key!)) throw FlutterError('ReorderableItem keys must be unique. Duplicate key ${item.key}.');
      final valid = switch (widget) {
        ReorderableGrid() => slot is layout.GridPlacement,
        ReorderableWrap(columns: final count?) => count > 0 && (slot is layout.Expanded || slot is layout.WrapItem),
        _ => false,
      };
      if (slot != item && !valid ||
          item.child is layout.GridPlacement ||
          item.child is layout.WrapItem ||
          item.child is layout.Expanded) {
        throw FlutterError(
          'Use GridPlacement around a ReorderableItem in ReorderableGrid, or WrapItem or Expanded in ReorderableWrap.columns.',
        );
      }
      _positions[i] = _order.length;
      _order.add(i);
    }
  }

  bool _sameSlots(_ReorderableCollection previous) {
    if (previous.children.length != widget.children.length || !listEquals(_membership, widget.dragMembership)) {
      return false;
    }
    for (final (i, before) in previous.children.indexed) {
      final after = widget.children[i];
      if (_item(before)?.key != _item(after)?.key || before.key != after.key) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(_ReorderableCollection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final drag = _drag;
    if (drag != null && (!widget.dragEnabled || !_sameSlots(oldWidget))) {
      _drag = null;
      drag.dispose();
      // An owner can update its own state in response to cancellation. Wait
      // until the parent that changed the membership has finished building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) oldWidget.onReorderEnd?.call(drag.start);
      });
    }
    if (_drag == null) _readEntries();
    _refreshProxy();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Theme.of(context);
    MediaQuery.maybeOf(context);
    Directionality.maybeOf(context);
    _refreshProxy();
  }

  void _refreshProxy() {
    final drag = _drag;
    if (drag != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _drag == drag) drag.overlay.markNeedsBuild();
      });
    }
  }

  // A span starting on a previous row can still occupy a column in this row.
  // Validate the committed placements on pickup, outside the pointer hot path.
  void _checkGridOrder(List<GridItemPlacement> placements) {
    final occupiedUntil = <int, int>{};
    GridItemPlacement? previous;
    for (final cell in placements) {
      if (!_positions.containsKey(cell.index)) continue;
      if (previous != null && (cell.row < previous.row || cell.row == previous.row && cell.column < previous.column)) {
        throw FlutterError(
          'ReorderableGrid requires movable cells in source order. Check the placement of child ${cell.index}.',
        );
      }
      for (var column = cell.column; column < cell.column + cell.columnSpan; column++) {
        if ((occupiedUntil[column] ?? 0) > cell.row) {
          throw FlutterError(
            'ReorderableGrid movable cells cannot overlap. Check the placement of child ${cell.index}.',
          );
        }
        occupiedUntil[column] = cell.row + cell.rowSpan;
      }
      previous = cell;
    }
  }

  // Both placement lists use source indices, including fixed children.
  Iterable<_Target> _targets(RenderLayoutBox box) sync* {
    final rtl = _direction == TextDirection.rtl;
    final p = widget.padding.resolve(_direction);
    EdgeInsets edges(bool first, bool last, bool top, bool bottom) => EdgeInsets.only(
      left: (rtl ? last : first) ? p.left : 0,
      right: (rtl ? first : last) ? p.right : 0,
      top: top ? p.top : 0,
      bottom: bottom ? p.bottom : 0,
    );
    if (widget is ReorderableGrid) {
      for (final cell in box.resolvedPlacements) {
        yield (
          slot: cell.index,
          bounds: cell.bounds,
          cell: cell.cellBounds,
          padding: edges(
            cell.column == 1,
            cell.column + cell.columnSpan - 1 == box.resolvedColumns.length,
            cell.row == 1,
            cell.row + cell.rowSpan - 1 == box.resolvedRows.length,
          ),
        );
      }
    } else {
      final runs = box.resolvedRuns;
      for (final run in runs) {
        for (final item in run.children) {
          yield (
            slot: item.index,
            bounds: item.bounds,
            cell: LayoutRect(item.bounds.x, run.bounds.y, item.bounds.width, run.bounds.height),
            padding: edges(item == run.children.first, item == run.children.last, run == runs.first, run == runs.last),
          );
        }
      }
    }
  }

  bool _canDrag(int index) => widget.dragEnabled && (widget.canDrag?.call(index) ?? true);
  bool _canMove(ReorderMove move) => widget.canMove?.call(move) ?? true;

  void _start(int slot, PointerDownEvent event) {
    final box = _box;
    final start = _positions[slot];
    if (_drag != null || box == null || !box.hasSize || start == null || !_canDrag(start)) return;
    if (widget is ReorderableGrid) _checkGridOrder(box.resolvedPlacements);
    final target = _targets(box).firstWhere((item) => item.slot == slot);
    final overlay = Overlay.of(context, rootOverlay: true);
    final rect = target.bounds;
    final origin = box.localToGlobal(Offset(rect.x, rect.y)) - target.padding.topLeft;
    final overlayBox = overlay.context.findRenderObject()! as RenderBox;
    final drag = _Drag(event, slot, start, Size(rect.width, rect.height), target.padding, overlayBox, origin);
    drag.overlay = OverlayEntry(builder: (_) => _proxy(drag));
    overlay.insert(drag.overlay);
    setState(() => _drag = drag);
    widget.onReorderStart?.call(start);
  }

  Widget _proxy(_Drag drag) {
    if (!mounted || _drag != drag) return const SizedBox.shrink();
    final source = _item(widget.children[drag.source])!.child;
    final copy = widget.proxyBuilder?.call(context, source, drag.start) ?? source;
    final media = MediaQuery.maybeOf(context);
    Widget presentation = Directionality(
      textDirection: _direction,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: ExcludeFocus(
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: drag.padding,
                child: SizedBox(width: drag.size.width, child: copy),
              ),
            ),
          ),
        ),
      ),
    );
    if (media != null) presentation = MediaQuery(data: media, child: presentation);
    return ValueListenableBuilder<Offset>(
      valueListenable: drag.origin,
      builder: (_, origin, child) => Positioned(left: origin.dx, top: origin.dy, child: child!),
      child: InheritedTheme.captureAll(context, presentation, to: Overlay.of(context, rootOverlay: true).context),
    );
  }

  int _destination(RenderLayoutBox box, Offset center, int current) {
    final padding = widget.padding.resolve(_direction);
    if (center.dx < -padding.left || center.dx >= box.size.width + padding.right) return current;
    final rtl = _direction == TextDirection.rtl;
    var boundary = current;
    var found = false;
    for (final target in _targets(box)) {
      final cell = target.cell;
      if (center.dy < cell.y || center.dy >= cell.bottom) continue;
      final position = _positions[target.slot];
      if (position == null) {
        if (center.dx >= cell.x && center.dx < cell.right) return current;
        continue;
      }
      if (position == current || found) continue;
      final middle = cell.x + cell.width / 2;
      found = rtl ? center.dx >= middle : center.dx < middle;
      boundary = found ? position : position + 1;
    }
    // Hit testing uses the displayed order, which still includes the preview.
    return ReorderMove.fromInsertionIndex(oldIndex: current, insertionIndex: boundary).finalIndex;
  }

  void _update(PointerMoveEvent event) {
    final drag = _drag;
    final box = _box;
    if (drag == null || event.pointer != drag.pointer || box == null || !box.hasSize) return;
    final origin = event.position - drag.anchor;
    drag.origin.value = drag.overlayBox.globalToLocal(origin);
    final center = box.globalToLocal(origin + drag.padding.topLeft + drag.size.center(Offset.zero));
    final target = _destination(box, center, drag.previewIndex);
    final move = ReorderMove(oldIndex: drag.start, finalIndex: target);
    // The release follows the latest proposal, even when the visible preview
    // lags behind it. A veto must also discard any earlier accepted proposal.
    drag.proposal = null;
    if (!move.isNoOp) {
      if (!_canMove(move)) return;
      drag.proposal = move;
    }
    if (drag.previewIndex == target) return;
    if (drag.lastMove != null && event.timeStamp - drag.lastMove! < const Duration(milliseconds: 80)) return;
    drag.lastMove = event.timeStamp;
    setState(() => drag.preview(_order, target));
  }

  void _finish(int pointer, {bool cancelled = false}) {
    final drag = _drag;
    if (drag == null || pointer != drag.pointer) return;
    drag.dispose();
    setState(() {
      _drag = null;
      drag.preview(_order, drag.start);
    });
    final move = drag.proposal;
    final accepted = !cancelled && move != null && _canDrag(drag.start) && _canMove(move);
    if (accepted) widget.onMove(move);
    widget.onReorderEnd?.call(accepted ? move.finalIndex : drag.start);
  }

  @override
  void dispose() {
    _drag?.dispose();
    _drag = null;
    super.dispose();
  }

  Widget _entry(int index, Widget slot) {
    final position = _positions[index];
    if (position == null) return slot;
    final source = _order[position];
    final entry = widget.children[source];
    final item = _item(entry)!;
    final content = _HandleScope(
      owner: widget.dragEnabled ? this : null,
      slot: index,
      child: Opacity(opacity: _drag?.source == source ? .5 : 1, child: item),
    );
    return widget._place(slot, entry, _ItemKey(item.key!), content);
  }

  @override
  Widget build(BuildContext context) {
    final entries = [for (final (i, slot) in widget.children.indexed) _entry(i, slot)];
    return _HandleScope(
      child: Padding(
        padding: entries.isEmpty ? EdgeInsets.zero : widget.padding.resolve(_direction),
        child: widget._layout(_layoutKey, entries),
      ),
    );
  }
}
