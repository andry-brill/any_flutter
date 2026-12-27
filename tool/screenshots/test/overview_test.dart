import 'dart:io';
import 'dart:ui' as ui;

import 'package:any_borders_example/main.dart' as borders;
import 'package:any_compact_format_example/main.dart' as numbers;
import 'package:any_layout_example/main.dart' as layout;
import 'package:any_sparklines_example/main.dart' as sparklines;
import 'package:any_text/any_text.dart' as adaptive;
import 'package:any_timeago_example/main.dart' as time;
import 'package:any_treemap_example/demo_palette.dart';
import 'package:any_treemap_example/showcase/spending.dart' as spending;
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
    'any_compact_format': formatGallery,
    'any_layout': layoutExamples,
    'any_sparklines': sparklineGallery,
    'any_text': typeSpecimen,
    'any_timeago': timeGallery,
    'any_treemap': treemapGallery,
  }.entries) {
    testWidgets(entry.key, (tester) async {
      await tester.binding.setSurfaceSize(const Size.square(800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(RepaintBoundary(key: boundary, child: entry.value()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final target = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
      final bytes = await tester.runAsync(() async {
        final image = await target.toImage(pixelRatio: 1.5);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      });
      verify(entry.key, bytes!);
    });
  }
}
