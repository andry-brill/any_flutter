import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef Gallery = Widget Function(int columns, List<(String, Widget)> cards);

const _gray = Color(0xFF5F6878);
const _ink = Color(0xFF343943);

Widget _gallery(int columns, List<(String, Widget)> cards) {
  assert(cards.length % columns == 0);
  Widget tile(String label, Widget child) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          spacing: 14,
          children: [
            Expanded(child: Center(child: child)),
            if (label.isNotEmpty)
              Text(
                label,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _gray),
              ),
          ],
        ),
      ),
    ),
  );
  return Column(
    spacing: 14,
    children: [
      for (var i = 0; i < cards.length; i += columns)
        Expanded(
          child: Row(
            spacing: 14,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final (name, child) in cards.skip(i).take(columns)) tile(name, child)],
          ),
        ),
    ],
  );
}

Future<void> _font(String family, String path) async {
  final font = FontLoader(family)..addFont(File(path).readAsBytes().then(ByteData.sublistView));
  await font.load();
}

void capture(FutureOr<Map<String, Widget>> Function(BuildContext, Gallery) scenes) {
  const root = String.fromEnvironment('SCREENSHOT_ROOT');
  const output = String.fromEnvironment('SCREENSHOT_OUTPUT');
  const dartBin = String.fromEnvironment('DART_BIN');
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = '$root/packages/any_treemap/example/assets/fonts/Inter.ttf';
    await _font('Roboto', inter);
    await _font('Inter', inter);
    await _font('Noto Sans', '$root/packages/any_compact_format/example/assets/fonts/NotoSans-VF.ttf');
    await _font('Noto Sans JP', '$root/tool/fonts/NotoSansJP-subset.ttf');
    if (dartBin.isNotEmpty) {
      await _font('Roboto Mono', '$dartBin/resources/devtools/assets/fonts/Roboto_Mono/RobotoMono-Medium.ttf');
    } else {
      final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });

  testWidgets('Render package screenshots', (tester) async {
    await tester.binding.setSurfaceSize(const Size.square(800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const boundary = ValueKey('capture');
    final theme = ThemeData(
      platform: TargetPlatform.android,
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Noto Sans', 'Noto Sans JP'],
      scaffoldBackgroundColor: const Color(0xFFF3F5FD),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF355CDE),
        primary: const Color(0xFF355CDE),
        onSurface: _ink,
      ),
      cardTheme: const CardThemeData(
        color: Colors.white,
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
          side: BorderSide(color: Color(0x295F6878)),
        ),
      ),
    );
    Widget frame(Widget child) => RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('en', 'US'),
        theme: theme,
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(32), child: child),
        ),
      ),
    );
    await tester.pumpWidget(frame(const SizedBox()));
    final context = tester.element(find.byType(Scaffold));
    final images = await tester.runAsync(() async => scenes(context, _gallery));
    for (final entry in images!.entries) {
      expect(entry.key, isIn(['screenshot', 'overview', 'overview_2']));
      final file = File('$output/${entry.key}.png');
      await tester.pumpWidget(frame(KeyedSubtree(key: ValueKey(entry.key), child: entry.value)));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      final target = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
      await tester.runAsync(() async {
        final image = await target.toImage(pixelRatio: 1.5);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          file.createSync(exclusive: true);
          file.writeAsBytesSync(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      expect(tester.takeException(), isNull, reason: entry.key);
    }
  });
}
