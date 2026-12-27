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

const _samples = 5;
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
  for (var i = 0; i <= _samples; i++) {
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
  for (var sample = 0; sample <= _samples; sample++) {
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

String _count(int n) => n.toString().replaceAllMapped(RegExp(r'\d(?=(?:\d{3})+$)'), (m) => '${m[0]},');

class _Samples {
  final micros = <int>[];

  double? get medianMs {
    if (micros.length != _samples + 1) return null;
    final measured = micros.skip(1).toList()..sort();
    return measured[_samples ~/ 2] / 1000;
  }

  String display(Duration limit) =>
      medianMs?.toStringAsFixed(3) ??
      'timeout (${limit.inSeconds}s, ${micros.isEmpty ? 'warm-up' : 'sample ${micros.length}'})';
}

Future<({int nodes, int depth, List<_Samples> samples})> _collect(
  String name,
  void Function(SendPort) run,
  Duration limit, {
  int seriesCount = 1,
}) async {
  final events = ReceivePort(), exited = ReceivePort();
  final worker = await Isolate.spawn(run, events.sendPort, onError: events.sendPort, onExit: exited.sendPort);
  final samples = List.generate(seriesCount, (_) => _Samples());
  var nodes = 0, depth = 0, received = 0;
  try {
    // Timing out the receiver alone would leave a synchronous solve running in the background.
    await for (final event in events.timeout(limit)) {
      if (event case (nodes: int count, depth: int levels)) {
        nodes = count;
        depth = levels;
      } else if (event case (int series, int micros)) {
        samples[series].micros.add(micros);
        if (++received == seriesCount * (_samples + 1)) break;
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

Future<void> main(List<String> args) async {
  const usage = 'Usage: benchmark_solve [seconds-per-solve] (default 30)';
  if (args.length == 1 && args.first == '--help') {
    stdout.writeln(usage);
    return;
  }
  final seconds = args.isEmpty ? 30 : int.tryParse(args.first);
  if (args.length > 1 || seconds == null || seconds < 1) {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }
  final limit = Duration(seconds: seconds);
  stderr.writeln('Dart ${Platform.version}. One warm-up, $_samples measured layouts, ${limit.inSeconds}s per solve.');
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
