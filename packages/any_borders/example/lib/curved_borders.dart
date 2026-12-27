import 'package:any_borders/any_borders.dart';
import 'package:material_ui/material_ui.dart' hide Border, BoxBorder, BoxDecoration, Decoration;

import 'demo_palette.dart';

enum _Edge { line, arc, biarc }

enum _End { straight, slanted, zigzag, wave, round, notch }

enum _Symbol { slash, doubleSlash, tripleSlash, zigzag, dot }

const _paper = Background(color: DemoColors.blueTint);
const _corner = RoundedCorner(radius: 18);
const _accent = Side(color: DemoColors.green);

Decoration curvedBox(Segment top, Side side, SideEnd end, Marker? marker) => BoxDecoration(
  background: _paper,
  border: BoxBorder(
    sides: side,
    profiles: BoxBorderProfiles(top: SegmentProfile(top)),
    corners: _corner,
    breaks: [BoxBreak.horizontal(ends: end, marker: marker)],
  ),
);

/// A custom marker can size itself to the local stroke.
class DotMarker extends Marker {
  const DotMarker({super.fill});

  @override
  Path buildPath(SideFrame frame) => Path()..addOval(Rect.fromCircle(center: frame.center, radius: frame.width * .4));

  @override
  bool operator ==(Object other) => other is DotMarker && other.fill == fill;
  @override
  int get hashCode => Object.hash(runtimeType, fill);
}

/// The point of the notch always faces the remaining paint.
class NotchedSideEnd extends SideEnd {
  const NotchedSideEnd({required super.trim});

  @override
  NotchedSideEnd copyWith({double? trim}) => NotchedSideEnd(trim: trim ?? this.trim);

  @override
  List<CornerSegment> buildSegments(SideFrame frame) {
    final depth = frame.width * .4;
    final tip = frame.at(frame.isStart ? depth : -depth, 0);
    return [CornerSegment.line(frame.outer, tip), CornerSegment.line(tip, frame.inner)];
  }

  @override
  bool operator ==(Object other) => other is NotchedSideEnd && other.trim == trim;
  @override
  int get hashCode => Object.hash(runtimeType, trim);
}

/// The two vertical sides each have an extra point. Its marker stays put
/// as the incoming and outgoing paint trims change independently.
class _PointSplit extends Decoration {
  final Segment top;
  final SideEnd before, after;
  final Marker? marker;

  _PointSplit(Side side, this.top, this.before, this.after, this.marker)
    : super(
        border: Border(sides: side, corners: _corner),
        background: _paper,
      );

  @override
  List<Point> buildPoints(Rect bounds, TextDirection? direction, Border border, List<double> sideOffsets) {
    final entering = border.sides.copyWith(end: before);
    final leaving = border.sides.copyWith(start: after);
    Point split(Offset position) =>
        point(position, border: border, shape: const RoundedCorner(), marker: marker, side: leaving);
    return [
      point(bounds.topLeft, border: border, segment: top),
      point(bounds.topRight, border: border, side: entering),
      split(bounds.centerRight),
      point(bounds.bottomRight, border: border),
      point(bounds.bottomLeft, border: border, side: entering),
      split(bounds.centerLeft),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is _PointSplit &&
      super == other &&
      top == other.top &&
      before == other.before &&
      after == other.after &&
      marker == other.marker;
  @override
  int get hashCode => Object.hash(super.hashCode, top, before, after, marker);
}

/// Edit a single logical side while keeping the other three in place.
class CurvedBorders extends StatefulWidget {
  const CurvedBorders({super.key});

  @override
  State<CurvedBorders> createState() => _CurvedBordersState();
}

class _CurvedBordersState extends State<CurvedBorders> {
  _Edge edge = _Edge.biarc;
  DashFlow flow = DashFlow.continuous;
  Set<DashResize> resizing = const {DashResize.dashes};
  double bend = .24, phase = 0, gap = 32;
  double before = 16, after = 16;
  bool dashed = true, markers = true, round = false, pointTrims = false;
  bool flipSlashes = false;
  _End end = _End.zigzag;
  _Symbol symbol = _Symbol.doubleSlash;

  SideEnd cut(double trim) => switch (end) {
    _End.straight => StraightSideEnd(trim: trim),
    _End.slanted => SlantedSideEnd(trim: trim),
    _End.zigzag => ZigZagSideEnd(trim: trim),
    _End.wave => ZigZagSideEnd.wave(trim: trim, depth: 5),
    _End.round => RoundedSideEnd(trim: trim),
    _End.notch => NotchedSideEnd(trim: trim),
  };

  Marker? get marker {
    if (!markers) return null;
    SlashMarker slashes(int count) =>
        SlashMarker(count: count, flip: flipSlashes, overhang: 5, width: 2.5, fill: _accent);
    return switch (symbol) {
      _Symbol.slash => slashes(1),
      _Symbol.doubleSlash => slashes(2),
      _Symbol.tripleSlash => slashes(3),
      _Symbol.zigzag => const ZigZagMarker(overhang: 5, width: 2.5, fill: _accent),
      _Symbol.dot => const DotMarker(fill: _accent),
    };
  }

  Decoration get decoration {
    final tangent = Offset(1, bend * 5);
    final segment = switch (edge) {
      _Edge.line => const Line(),
      _Edge.arc => Arc(bulge: bend),
      _Edge.biarc => Biarc(startTangent: tangent, endTangent: tangent),
    };
    final side = Side(
      color: DemoColors.blue,
      width: 10,
      align: Side.alignCenter,
      dash: dashed
          ? Dash(
              pattern: const [18, 14],
              phase: phase,
              flow: flow,
              resizing: resizing,
              cap: round ? DashCap.round : DashCap.flat,
            )
          : null,
    );
    if (pointTrims) {
      return _PointSplit(side, segment, cut(before), cut(after), marker);
    }
    return curvedBox(segment, side, cut(gap / 2), marker);
  }

  void _changeFlow(DashFlow? next) {
    if (next == null) return;
    setState(() {
      flow = next;
      if (!flow.usesPhase && resizing.isEmpty) {
        resizing = const {DashResize.dashes};
      }
    });
  }

  Widget _resizeChip(DashResize target, String label) {
    final available = target != DashResize.corners || !flow.usesPhase;
    final selected = available && resizing.contains(target);
    final required = !flow.usesPhase && selected && resizing.length == 1;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: !dashed || !available || required
          ? null
          : (value) => setState(() {
              resizing = value ? {...resizing, target} : ({...resizing}..remove(target));
            }),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget slider(String name, double value, double a, double b, ValueChanged<double>? change) => Row(
      children: [
        SizedBox(width: 64, child: Text(name)),
        Expanded(
          child: Slider(value: value, min: a, max: b, onChanged: change),
        ),
        SizedBox(
          width: 46,
          child: Text(change == null ? '—' : value.toStringAsFixed(b < 1 ? 2 : 1), textAlign: TextAlign.end),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Curves and breaks')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 78, 24, 34),
                  child: DecoratedBox(
                    key: const ValueKey('border-preview'),
                    decoration: decoration,
                    child: const SizedBox(
                      width: 340,
                      height: 188,
                      child: Center(
                        child: Text(
                          'Same shape and clip',
                          style: TextStyle(color: DemoColors.blue, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
                SegmentedButton<_Edge>(
                  segments: const [
                    ButtonSegment(value: _Edge.line, label: Text('Line')),
                    ButtonSegment(value: _Edge.arc, label: Text('Arc')),
                    ButtonSegment(value: _Edge.biarc, label: Text('Biarc')),
                  ],
                  selected: {edge},
                  onSelectionChanged: (v) => setState(() => edge = v.single),
                ),
                const SizedBox(height: 12),
                slider('Bend', bend, -.35, .35, edge == _Edge.line ? null : (v) => setState(() => bend = v)),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('Flow')),
                    Expanded(
                      child: DropdownButton<DashFlow>(
                        value: flow,
                        isExpanded: true,
                        items: [
                          for (final mode in DashFlow.values)
                            DropdownMenuItem(
                              value: mode,
                              child: Text(switch (mode) {
                                DashFlow.continuous => 'Continuous',
                                DashFlow.restartPerSide => 'Restart per side',
                                DashFlow.fitCorners => 'Fit corners',
                                DashFlow.solidCorners => 'Solid corners',
                              }),
                            ),
                        ],
                        onChanged: dashed ? _changeFlow : null,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('Resize')),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        children: [
                          _resizeChip(DashResize.dashes, 'Dash length'),
                          _resizeChip(DashResize.gaps, 'Gap length'),
                          _resizeChip(DashResize.corners, 'Corners'),
                        ],
                      ),
                    ),
                  ],
                ),
                slider('Phase', phase, 0, 32, dashed && flow.usesPhase ? (v) => setState(() => phase = v) : null),
                const SizedBox(height: 6),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Box break')),
                    ButtonSegment(value: true, label: Text('Point trims')),
                  ],
                  selected: {pointTrims},
                  onSelectionChanged: (v) => setState(() => pointTrims = v.single),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('Ends')),
                    Expanded(
                      child: DropdownButton<_End>(
                        value: end,
                        isExpanded: true,
                        items: [
                          for (final style in _End.values)
                            DropdownMenuItem(
                              value: style,
                              child: Text(switch (style) {
                                _End.straight => 'Straight',
                                _End.slanted => 'Slanted',
                                _End.zigzag => 'Zigzag',
                                _End.wave => 'Wave',
                                _End.round => 'Round',
                                _End.notch => 'Notch',
                              }),
                            ),
                        ],
                        onChanged: (v) => setState(() => end = v!),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: DropdownButton<_Symbol>(
                        value: symbol,
                        isExpanded: true,
                        items: [
                          for (final style in _Symbol.values)
                            DropdownMenuItem(
                              value: style,
                              child: Text(switch (style) {
                                _Symbol.slash => 'Slash',
                                _Symbol.doubleSlash => 'Double slash',
                                _Symbol.zigzag => 'Zigzag mark',
                                _Symbol.dot => 'Dot',
                                _Symbol.tripleSlash => 'Triple slash',
                              }, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: markers ? (v) => setState(() => symbol = v!) : null,
                      ),
                    ),
                  ],
                ),
                if (pointTrims) ...[
                  slider('Before', before, 0, 36, (v) => setState(() => before = v)),
                  slider('After', after, 0, 36, (v) => setState(() => after = v)),
                ] else
                  slider('Break', gap, 0, 72, (v) => setState(() => gap = v)),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    FilterChip(
                      label: const Text('Dashes'),
                      selected: dashed,
                      onSelected: (v) => setState(() => dashed = v),
                    ),
                    FilterChip(
                      label: const Text('Round caps'),
                      selected: round,
                      onSelected: dashed ? (v) => setState(() => round = v) : null,
                    ),
                    FilterChip(
                      label: const Text('Markers'),
                      selected: markers,
                      onSelected: (v) => setState(() => markers = v),
                    ),
                    FilterChip(
                      label: const Text('Flip slashes'),
                      selected: flipSlashes,
                      onSelected: marker is SlashMarker ? (v) => setState(() => flipSlashes = v) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
