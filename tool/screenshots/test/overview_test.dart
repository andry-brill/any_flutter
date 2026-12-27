import 'dart:io';
import 'dart:ui' as ui;

import 'package:any_borders_example/main.dart' as borders;
import 'package:any_compact_format_example/main.dart' as numbers;
import 'package:any_layout_engine/any_layout_engine.dart' as engine;
import 'package:any_layout_example/main.dart' as layout;
import 'package:any_sparklines_example/main.dart' as sparklines;
import 'package:any_text/any_text.dart' as adaptive;
import 'package:any_timeago_example/main.dart' as time;
import 'package:any_treemap_example/demo_palette.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

part 'specimens.dart';

const update = bool.fromEnvironment('UPDATE_OVERVIEWS');
const boundary = ValueKey('overview');
const packagesPath = '../../packages';

Future<void> font(String family, String path) async {
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(File('$packagesPath/$path').readAsBytesSync())));
  await loader.load();
}

void verify(String name, Uint8List bytes) {
  final file = File('$packagesPath/$name/screenshots/overview.png');
  if (update) {
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
  } else if (!file.existsSync() || !listEquals(file.readAsBytesSync(), bytes)) {
    final actual = File('build/previews/$name.png');
    actual.parent.createSync(recursive: true);
    actual.writeAsBytesSync(bytes);
    fail('Review ${actual.path}, then regenerate $name if the difference is expected.');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await font('Roboto', 'any_treemap/example/assets/fonts/Inter.ttf');
    await font('Inter', 'any_treemap/example/assets/fonts/Inter.ttf');
    await font('Noto Sans', 'any_compact_format/example/assets/fonts/NotoSans-VF.ttf');
    final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final entry in <String, Widget Function()>{
    'any_borders': bordersGallery,
    'any_compact_format': () => const numbers.CompactExampleApp(),
    'any_layout': accountComparison,
    'any_layout_engine': gridDiagram,
    'any_sparklines': () => const sparklines.MyApp(),
    'any_text': typeSpecimen,
    'any_timeago': () => sheet(
      'Relative time',
      'One interval, four ways to display it.',
      const Expanded(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(width: 810, child: time.FormatShowcase()),
        ),
      ),
    ),
  }.entries) {
    testWidgets(entry.key, (tester) async {
      final compact = entry.key == 'any_compact_format';
      await tester.binding.setSurfaceSize(compact ? const Size(1120, 1260) : const Size.square(800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(RepaintBoundary(key: boundary, child: entry.value()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final target = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(compact ? const ValueKey('feature-showcase') : boundary),
      );
      final bytes = await tester.runAsync(() async {
        final image = await target.toImage(pixelRatio: compact ? 1 : 1.5);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });
      verify(entry.key, bytes!);
    });
  }

  test('any_treemap', () {
    // The default, real-font Spending golden is also the documentation view.
    verify(
      'any_treemap',
      File('$packagesPath/any_treemap/example/test/goldens/spending-material.png').readAsBytesSync(),
    );
  });
}
