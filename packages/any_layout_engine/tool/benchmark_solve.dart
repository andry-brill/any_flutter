import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:any_layout_engine/any_layout_engine.dart';

// Workloads adapted from Taffy v0.16.1 (see THIRD_PARTY_LICENSE_TAFFY).
// Reference times in milliseconds from the M1 Pro table for e747f6e:
// https://github.com/DioxusLabs/taffy/blob/v0.16.1/README.md#benchmarks-vs-yoga
enum _Shape {
  hugeNested('Nested Flex, fixed sizes', {1000: 0.25023, 10000: 2.6947, 100000: 32.871}),
  wide('Wide Flex', {1000: 0.47114, 10000: 4.8032, 100000: 58.111}),
  deepRandom('Deep Flex, random sizes', {4000: 1.8160, 10000: 4.5843, 100000: 69.952}),
  deepAuto('Deep Flex, auto width and height', {4000: 4.7357, 10000: 11.894, 100000: 164.24}),
  superDeep('Super-deep Flex', {150: 0.17902, 300: 0.36689}),
  grid('Wide Grid', {31: null, 100: null, 316: null});

  const _Shape(this.label, this.referenceMs);
  final String label;

  // Flex targets are node budgets. Grid targets count tracks on each axis.
  final Map<int, double?> referenceMs;
}

class _Sampling {
  const _Sampling(this.warmups, this.samples);
  final int warmups, samples;
  int get total => warmups + samples;
}

const _single = _Sampling(1, 5);
const _batched = _Sampling(3, 15);
const _batchSize = 2500;

// Keep the original tree first. Other seeds exercise different placements of
// fixed and percentage dimensions, including near the root of a deep tree.
const _seeds = [12345, 0, 1, 2, 5];

({LayoutTree tree, Object root, LayoutInput input}) _build(_Shape shape, int target, int seed) {
  final tree = LayoutTree();
  final random = Random(seed);
  Dimension dimension() {
    final roll = random.nextDouble();
    if (roll < .2) return auto;
    return roll < .8 ? Dimension.px(random.nextDouble() * 500) : Dimension.percent(random.nextDouble());
  }

  NodeStyle style() => switch (shape) {
    _Shape.hugeNested => const NodeStyle(width: Dimension.px(10), height: Dimension.px(10), flex: FlexChild(grow: 1)),
    _Shape.deepAuto ||
    _Shape.superDeep => const NodeStyle(margin: Edges.all(Dimension.px(10)), flex: FlexChild(grow: 1)),
    _Shape.wide || _Shape.deepRandom => NodeStyle(width: dimension(), height: dimension()),
    _Shape.grid => const NodeStyle(width: Dimension.px(20), height: Dimension.px(20)),
  };

  Object leaf() => tree.leaf(style: style());
  Object group(List<Object> children) => children.isEmpty ? leaf() : tree.flex(style: style(), children: children);

  // Upstream divides each subtree's remaining budget evenly and drops the remainder.
  List<Object> branches(int budget, int fanout) {
    if (budget <= fanout) return List.generate(budget, (_) => leaf());
    return List.generate(fanout, (_) => group(branches((budget - fanout) ~/ fanout, fanout)));
  }

  List<Object> children = [];
  switch (shape) {
    case _Shape.hugeNested || _Shape.deepRandom || _Shape.deepAuto:
      children = branches(target, shape == _Shape.hugeNested ? 10 : 2);
    case _Shape.wide:
      var total = 1; // Includes the root.
      while (total < target) {
        final count = 1 + random.nextInt(4);
        children.add(group(List.generate(count, (_) => leaf())));
        total += 1 + count;
      }
    case _Shape.superDeep:
      for (var level = 0; level < target ~/ 3; level++) {
        children = [group(children), leaf(), leaf()];
      }
    case _Shape.grid:
      Track track() => switch (random.nextDouble()) {
        < .1 => const Track.auto(),
        < .2 => const Track.minContent(),
        < .3 => const Track.maxContent(),
        < .5 => const Track.fr(1),
        < .6 => const Track.minmax(Track.px(0), Track.fr(1)),
        < .8 => const Track.px(40),
        _ => const Track.percent(.3),
      };
      final layout = GridStyle(
        columns: List.generate(target, (_) => track()),
        rows: List.generate(target, (_) => track()),
      );
      final root = tree.grid(layout: layout, children: List.generate(target * target, (_) => leaf()));
      return (tree: tree, root: root, input: LayoutInput.tight(width: 12000, height: 12000));
  }
  const maxContent = AxisOffer(intrinsic: IntrinsicSize.maxContent);
  return (tree: tree, root: tree.flex(children: children), input: const LayoutInput(x: maxContent, y: maxContent));
}

({int nodes, int depth}) _dimensions(LayoutTree tree, Object root) {
  var nodes = 0, depth = 0;
  void visit(Object node, int level) {
    nodes++;
    depth = max(depth, level);
    for (final child in tree.children(node)) {
      visit(child, level + 1);
    }
  }

  visit(root, 0);
  return (nodes: nodes, depth: depth);
}

int _timeSolve(LayoutTree tree, Object root, LayoutInput input, int nodes, {void Function(LayoutResult)? verify}) {
  final watch = Stopwatch()..start();
  final result = computeLayout(tree, root, input, round: true);
  watch.stop();
  final rect = result[root].rect;
  if (result.nodes.length != nodes || !rect.width.isFinite || !rect.height.isFinite) {
    throw StateError('Incomplete or nonfinite layout.');
  }
  verify?.call(result);
  return watch.elapsedMicroseconds;
}

void _measure(SendPort port, _Shape shape, int target, int seed) {
  final (:tree, :root, :input) = _build(shape, target, seed);
  final size = _dimensions(tree, root);
  port.send(size);
  for (var i = 0; i < _single.total; i++) {
    port.send((0, _timeSolve(tree, root, input, size.nodes)));
  }
}

const _toolbarWidths = [240, 100];

// The benchmark changes this one field between solves. Every node keeps its
// identity, style object and measurement callback for the entire comparison.
class _ButtonFlex extends FlexChild {
  _ButtonFlex() : super(basis: const Dimension.px(120), looseAllocation: true);
  double factor = 1;
  @override
  double get shrink => factor;
}

class _ToolbarTree extends LayoutTree {
  _ToolbarTree(int rows) {
    final buttonStyle = NodeStyle(minWidth: zero, flex: buttonFlex);
    root = flex(
      layout: const FlexStyle(axis: LayoutAxis.vertical),
      children: [
        for (var i = 0; i < rows; i++)
          flex(
            style: const NodeStyle(height: Dimension.px(rowHeight)),
            children: [
              leaf(
                style: const NodeStyle(
                  minWidth: Dimension.px(60),
                  flex: FlexChild(basis: Dimension.px(120)),
                ),
              ),
              leaf(style: buttonStyle, measure: _measureButton),
            ],
          ),
      ],
    );
  }

  static const rowHeight = 20.0;
  static Measurement _measureButton(LayoutInput input) =>
      Measurement(input.x.constrain(input.x.max < 90 ? 24 : 120), input.y.constrain(rowHeight));

  final buttonFlex = _ButtonFlex();
  late final Object root;

  void verify(LayoutResult result, {required bool compact}) {
    final titleWidth = compact ? (buttonFlex.shrink == FlexShrink.auto ? 76 : 60) : 120;
    final buttonWidth = compact ? 24 : 120;
    for (final row in children(root)) {
      final pair = children(row);
      final title = result[pair.first], button = result[pair.last];
      if (title.rect.width != titleWidth ||
          button.rect.x != titleWidth ||
          button.rect.width != buttonWidth ||
          button.offer.x.min != 0 ||
          button.offer.x.max != (compact ? 40 : 120)) {
        throw StateError(
          'Unexpected toolbar allocation: title ${title.rect}, button ${button.rect}, offer ${button.offer.x.min}..${button.offer.x.max}.',
        );
      }
    }
  }
}

void _measureToolbars(SendPort port, int rows) {
  final tree = _ToolbarTree(rows);
  final size = _dimensions(tree, tree.root);
  port.send(size);
  final inputs = [
    for (final width in _toolbarWidths)
      LayoutInput.tight(width: width.toDouble(), height: rows * _ToolbarTree.rowHeight),
  ];
  for (var sample = 0; sample < _single.total; sample++) {
    // Alternate which policy goes first. Both see the expanded and compact offers.
    final order = sample.isEven ? const [1.0, FlexShrink.auto] : const [FlexShrink.auto, 1.0];
    for (final shrink in order) {
      tree.buttonFlex.factor = shrink;
      for (final (index, input) in inputs.indexed) {
        final series = index * 2 + (shrink == FlexShrink.auto ? 1 : 0);
        final elapsed = _timeSolve(
          tree,
          tree.root,
          input,
          size.nodes,
          verify: (result) => tree.verify(result, compact: _toolbarWidths[index] == 100),
        );
        port.send((series, elapsed));
      }
    }
  }
}

enum _RemainingLayout {
  column('Scrolling column', LayoutInput(x: AxisOffer.tight(40), y: AxisOffer(min: 200))),
  row('Mixed row', LayoutInput(x: AxisOffer(min: 200, max: 220), y: AxisOffer.tight(40)));

  const _RemainingLayout(this.label, this.input);
  final String label;
  final LayoutInput input;
}

class _RemainingTree extends LayoutTree {
  _RemainingTree(this.layout, this.mode) {
    final style = NodeStyle(
      minWidth: row ? const Dimension.px(20) : auto,
      flex: FlexChild(remainingMin: mode),
    );
    body = _item(row ? 50 : 260, style);
    if (!row) {
      root = flex(
        layout: const FlexStyle(axis: LayoutAxis.vertical, gap: 10),
        children: [_item(40), body],
      );
      return;
    }

    // Equivalent to Expanded, Spacer, Flexible and Shrinkable, with a
    // 10-unit gap between content endpoints across the spacer.
    const basis = Dimension.percent(0);
    Object sibling(double width, FlexChild flex, {Dimension max = auto}) =>
        _item(width, NodeStyle(minWidth: zero, maxWidth: max, flex: flex));
    root = flex(
      layout: const FlexStyle(expandMain: true),
      children: [
        body,
        sibling(10, const FlexChild(basis: basis, grow: 1, gapBefore: 10), max: const Dimension.px(30)),
        sibling(0, const FlexChild(basis: zero, grow: 1, isSpacer: true, gapBefore: 0)),
        sibling(10, const FlexChild(basis: basis, grow: 1, looseAllocation: true, gapBefore: 10)),
        sibling(40, const FlexChild(shrink: FlexShrink.auto, gapBefore: 10)),
      ],
    );
  }

  final _RemainingLayout layout;
  final RemainingMin mode;
  late final Object root, body;
  final _calls = <int>[];
  bool get row => layout == _RemainingLayout.row;

  Object _item(double extent, [NodeStyle style = const NodeStyle()]) {
    final index = _calls.length;
    _calls.add(0);
    final width = row ? extent : 40.0, height = row ? 40.0 : extent;
    return leaf(
      style: style,
      measure: (input) {
        _calls[index]++;
        return Measurement(input.x.constrain(width), input.y.constrain(height));
      },
    );
  }

  // These individual solves are too short to time in whole microseconds.
  int timeBatch() {
    _calls.fillRange(0, _calls.length, 0);
    late LayoutResult result;
    final watch = Stopwatch()..start();
    for (var i = 0; i < _batchSize; i++) {
      result = computeLayout(this, root, layout.input, round: true);
    }
    watch.stop();

    final item = result[body], container = result[root].rect;
    final offer = row ? item.offer.x : item.offer.y;
    // Main-axis minimum, maximum, child extent and container extent.
    final (double, double, double, double) expected = switch ((layout, mode)) {
      (_RemainingLayout.column, RemainingMin.fixed) => (150, 150, 150, 200),
      (_RemainingLayout.column, RemainingMin.grow) => (150, double.infinity, 260, 310),
      (_RemainingLayout.row, RemainingMin.fixed) => (40, 40, 40, 220),
      (_RemainingLayout.row, RemainingMin.grow) => (40, 60, 50, 220),
    };
    final actual = row
        ? (offer.min, offer.max, item.rect.width, container.width)
        : (offer.min, offer.max, item.rect.height, container.height);
    if (result.nodes.length != _calls.length + 1 || _calls.any((n) => n != _batchSize) || actual != expected) {
      throw StateError(
        '${layout.label} ${mode.name} expected $expected, got $actual '
        'with $_calls measurements for $_batchSize solves.',
      );
    }
    return watch.elapsedMicroseconds;
  }
}

void _measureRemaining(SendPort port, _RemainingLayout layout) {
  final trees = [for (final mode in RemainingMin.values) _RemainingTree(layout, mode)];
  port.send(_dimensions(trees.first, trees.first.root));
  for (var sample = 0; sample < _batched.total; sample++) {
    for (final tree in sample.isEven ? trees : trees.reversed) {
      port.send((tree.mode.index, tree.timeBatch()));
    }
  }
}

String _count(int n) => n.toString().replaceAllMapped(RegExp(r'\d(?=(?:\d{3})+$)'), (m) => '${m[0]},');

class _Samples {
  _Samples(this.sampling);
  final _Sampling sampling;
  final micros = <int>[];

  double? _median(int divisor) {
    if (micros.length != sampling.total) return null;
    final measured = micros.skip(sampling.warmups).toList()..sort();
    return measured[sampling.samples ~/ 2] / divisor;
  }

  double? get medianMs => _median(1000);

  String display(Duration limit, {int? batchSize}) {
    final time = batchSize == null ? medianMs : _median(batchSize);
    if (time != null) return time.toStringAsFixed(3);
    final next = micros.length - sampling.warmups + 1;
    return 'timeout (${limit.inSeconds}s, ${next <= 0 ? 'warm-up' : 'sample $next'})';
  }
}

Future<({int nodes, int depth, List<_Samples> samples})> _collect(
  String name,
  void Function(SendPort) run,
  Duration limit, {
  int seriesCount = 1,
  _Sampling sampling = _single,
}) async {
  final events = ReceivePort(), exited = ReceivePort();
  final worker = await Isolate.spawn(run, events.sendPort, onError: events.sendPort, onExit: exited.sendPort);
  final samples = List.generate(seriesCount, (_) => _Samples(sampling));
  var nodes = 0, depth = 0, received = 0;
  try {
    // Timing out the receiver alone would leave a synchronous solve running in the background.
    await for (final event in events.timeout(limit)) {
      if (event case (nodes: int count, depth: int levels)) {
        nodes = count;
        depth = levels;
      } else if (event case (int series, int micros)) {
        samples[series].micros.add(micros);
        if (++received == seriesCount * sampling.total) break;
      } else {
        throw StateError('Benchmark worker failed: $event');
      }
    }
  } on TimeoutException {
    if (nodes == 0) throw StateError('Tree construction timed out for $name.');
  } finally {
    worker.kill(priority: Isolate.immediate);
    await exited.first;
    events.close();
    exited.close();
  }
  return (nodes: nodes, depth: depth, samples: samples);
}

String _ratio(double? timeMs, double? referenceMs) =>
    timeMs == null || referenceMs == null || referenceMs == 0 ? '—' : '${(timeMs / referenceMs).toStringAsFixed(2)}×';

Future<void> _report(_Shape shape, int target, int? seed, double? referenceMs, Duration limit) async {
  final name = seed == null ? shape.label : '${shape.label} (seed $seed)';
  final (:nodes, :depth, :samples) = await _collect(
    '$name $target',
    (port) => _measure(port, shape, target, seed ?? _seeds.first),
    limit,
  );
  final size = shape == _Shape.grid ? '$target × $target' : _count(target);
  final time = samples.single;
  stdout.writeln(
    '| $name | $size | ${_count(nodes)} | $depth | ${time.display(limit)} | ${referenceMs ?? '—'} | ${_ratio(time.medianMs, referenceMs)} |',
  );
}

Future<void> _reportToolbars(int rows, Duration limit) async {
  final result = await _collect(
    '$rows toolbars',
    (port) => _measureToolbars(port, rows),
    limit,
    seriesCount: _toolbarWidths.length * 2,
  );
  for (final (index, width) in _toolbarWidths.indexed) {
    final numeric = result.samples[index * 2], autoShrink = result.samples[index * 2 + 1];
    stdout.writeln(
      '| ${_count(rows)} | ${_count(result.nodes)} | $width | ${numeric.display(limit)} | ${autoShrink.display(limit)} | ${_ratio(autoShrink.medianMs, numeric.medianMs)} |',
    );
  }
}

Future<void> _reportLargeTrees(Duration limit) async {
  stderr.writeln('One warm-up, ${_single.samples} measured layouts, ${limit.inSeconds}s per solve.');
  stdout.writeln('| Workload | Target | Actual nodes | Depth | Dart median (ms) | Taffy (ms) | Dart / Taffy |');
  stdout.writeln('| --- | ---: | ---: | ---: | ---: | ---: | ---: |');
  for (final seed in _seeds) {
    for (final shape in _Shape.values) {
      final randomized = switch (shape) {
        _Shape.wide || _Shape.deepRandom || _Shape.grid => true,
        _Shape.hugeNested || _Shape.deepAuto || _Shape.superDeep => false,
      };
      if (!randomized && seed != _seeds.first) continue;
      for (final entry in shape.referenceMs.entries) {
        final reference = seed == _seeds.first ? entry.value : null;
        await _report(shape, entry.key, randomized ? seed : null, reference, limit);
      }
    }
  }
  stdout.writeln();
  stdout.writeln(
    '| Toolbar rows | Nodes | Row width (px) | `shrink: 1` (ms) | `FlexShrink.auto` (ms) | Auto / numeric |',
  );
  stdout.writeln('| ---: | ---: | ---: | ---: | ---: | ---: |');
  for (final rows in [333, 3333, 33333]) {
    await _reportToolbars(rows, limit);
  }
}

Future<void> _reportRemaining(Duration limit) async {
  stderr.writeln(
    '${_batched.warmups} warm-up and ${_batched.samples} measured batches of $_batchSize solves per mode, '
    '${limit.inSeconds}s per batch.',
  );
  stdout.writeln('| `remainingMin` layout | Nodes | `fixed` (µs/solve) | `grow` (µs/solve) |');
  stdout.writeln('| --- | ---: | ---: | ---: |');
  for (final layout in _RemainingLayout.values) {
    final result = await _collect(
      layout.label,
      (port) => _measureRemaining(port, layout),
      limit,
      seriesCount: RemainingMin.values.length,
      sampling: _batched,
    );
    String time(RemainingMin mode) => result.samples[mode.index].display(limit, batchSize: _batchSize);
    stdout.writeln('| ${layout.label} | ${result.nodes} | ${time(RemainingMin.fixed)} | ${time(RemainingMin.grow)} |');
  }
}

Future<void> main(List<String> args) async {
  const usage = 'Usage: benchmark_solve [--remaining-min] [timeout-seconds] (default 30)';
  if (args.length == 1 && args.first == '--help') {
    stdout.writeln(usage);
    return;
  }
  final remainingOnly = args.firstOrNull == '--remaining-min';
  final options = remainingOnly ? args.skip(1) : args;
  final seconds = options.isEmpty ? 30 : int.tryParse(options.first);
  if (options.length > 1 || seconds == null || seconds < 1) {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }
  final limit = Duration(seconds: seconds);
  stderr.writeln('Dart ${Platform.version}.');
  if (!remainingOnly) {
    await _reportLargeTrees(limit);
    stdout.writeln();
  }
  await _reportRemaining(limit);
}
