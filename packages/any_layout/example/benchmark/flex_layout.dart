import 'package:any_layout/any_layout.dart' as layout;
import 'package:any_layout_example/main.dart' show PhotoToolbar;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

// Run from the example with flutter run --release -d chrome -t benchmark/flex_layout.dart.
// Add --wasm for Skwasm. Only layout of the mounted subtree is timed.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Widget nested(int depth, {bool stretch = false}) {
    Widget child = const SizedBox(width: 160, height: 20);
    for (var i = 0; i < depth; i++) {
      child = layout.Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          layout.Shrinkable(child: child),
          SizedBox(width: 4, height: stretch ? 21.0 + i : 20),
        ],
      );
    }
    return child;
  }

  final cases = <String, Widget>{
    'plain text': const layout.Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        layout.Shrinkable(child: Text('Save all selected photos', maxLines: 1)),
        layout.Spacer(),
        Text('Share'),
      ],
    ),
    'fixed boxes': layout.Row(children: List.filled(12, const SizedBox(width: 32, height: 20))),
    'builder': layout.Row(
      children: [
        const SizedBox(width: 60),
        layout.Shrinkable(
          child: LayoutBuilder(builder: (_, bounds) => SizedBox(width: bounds.maxWidth < 100 ? 24 : 120)),
        ),
      ],
    ),
    'ellipsis': const PhotoToolbar(compacts: false),
    'compact': const PhotoToolbar(compacts: true),
    for (final depth in [4, 8]) 'nested $depth': nested(depth),
    'stretch 8': nested(8, stretch: true),
  };
  for (final entry in cases.entries) {
    final toolbar = entry.value is PhotoToolbar;
    final key = GlobalKey();
    runApp(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 18),
          child: _Measure(key: key, narrow: toolbar ? 280 : 128, stretch: entry.key == 'stretch 8', child: entry.value),
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    final box = key.currentContext!.findRenderObject() as _MeasureBox;
    final samples = box.samples..sort();
    if (samples.length != 7) throw StateError('Incomplete measurements for ${entry.key}');
    print('${entry.key} median ${samples[3].toStringAsFixed(2)} us/resize');
  }
  print('Finished Flex benchmarks');
}

class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required super.key, required this.narrow, required this.stretch, required super.child});
  final double narrow;
  final bool stretch;

  @override
  RenderObject createRenderObject(BuildContext context) => _MeasureBox(narrow, stretch);
}

class _MeasureBox extends RenderProxyBox {
  _MeasureBox(this.narrow, this.stretch);
  final double narrow;
  final bool stretch;
  final samples = <double>[];

  @override
  void performLayout() {
    samples.clear();
    final wide = BoxConstraints.tightFor(width: 720, height: stretch ? null : 54);
    final small = BoxConstraints.tightFor(width: narrow, height: stretch ? null : 54);
    void resize() {
      child!.layout(wide, parentUsesSize: true);
      child!.layout(small, parentUsesSize: true);
    }

    for (var i = 0; i < 16; i++) {
      resize();
    }
    const pairs = 64;
    for (var sample = 0; sample < 7; sample++) {
      final watch = Stopwatch()..start();
      for (var i = 0; i < pairs; i++) {
        resize();
      }
      watch.stop();
      if (child!.size != Size(narrow, stretch ? 28 : 54)) throw StateError('Wrong size after resize: ${child!.size}');
      samples.add(watch.elapsedMicroseconds / (pairs * 2));
    }
    size = constraints.constrain(child!.size);
  }
}
