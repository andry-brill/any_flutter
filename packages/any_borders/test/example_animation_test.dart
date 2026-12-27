import 'dart:convert';
import 'dart:ui' as ui;
import 'package:any_borders/any_borders.dart';
import 'package:flutter/material.dart'
    hide BoxBorder, BoxDecoration, Decoration;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Exercise the example package from the root package test suite.
// ignore: avoid_relative_lib_imports
import '../example/lib/main.dart' as example;
// ignore: avoid_relative_lib_imports
import '../example/lib/curved_borders.dart' show NotchedSideEnd;
// Exercise the example package from the root package test suite.
// ignore: avoid_relative_lib_imports
import '../example/lib/repeated_borders.dart';

class _Images extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key == 'AssetManifest.bin.json') {
      // Flutter Web wraps the same binary manifest in a base64 JSON string.
      final bytes = await load('AssetManifest.bin');
      return const JSONMessageCodec()
          .encodeMessage(base64Encode(Uint8List.sublistView(bytes)))!;
    }
    // The gallery only needs a single decoded pixel for this test.
    return ByteData.sublistView(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII='));
  }
}

class _RotationCanvas extends Fake implements Canvas {
  final angles = <double>[];
  final pictures = <ui.Picture>[];

  @override
  void save() {}
  @override
  void restore() {}
  @override
  void translate(double dx, double dy) {}
  @override
  void rotate(double radians) => angles.add(radians);
  @override
  void drawPicture(ui.Picture picture) => pictures.add(picture);
}

void main() {
  testWidgets('curve example can change geometry, caps and marker visibility',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        DefaultAssetBundle(bundle: _Images(), child: const example.MyApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Curves and breaks'));
    await tester.pumpAndSettle();
    final preview = find.byKey(const ValueKey('border-preview'));
    Decoration decoration() =>
        tester.widget<DecoratedBox>(preview).decoration as Decoration;
    Contour contour() =>
        decoration().buildContour(const Size(340, 188), TextDirection.ltr);
    expect(contour().segmentAt(0).pieceCount, 2);
    for (final type in ['Line', 'Arc', 'Biarc']) {
      await tester.tap(find.text(type));
      await tester.pumpAndSettle();
      expect(contour().segmentAt(0).isLine, type == 'Line');
      expect(tester.takeException(), isNull);
    }
    for (final label in ['Round caps', 'Markers']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final c = contour();
    expect(c.sides.first.dash!.cap, DashCap.round);
    expect(c.regions(backgroundMerge: false).overlays, isEmpty);

    final menu = find.byType(DropdownButton<DashFlow>);
    Slider phase() => tester.widget<Slider>(find.byType(Slider).at(1));
    FilterChip chip(String label) =>
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, label));
    Future<void> toggle(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    expect(chip('Flip slashes').onSelected, isNull);
    expect(chip('Corners').onSelected, isNull);
    expect(chip('Dash length').selected, isTrue);
    await toggle('Dash length');
    expect(contour().sides.first.dash!.resizing, isEmpty);
    phase().onChanged!(14.1);
    await tester.pumpAndSettle();
    for (final (label, mode) in const [
      ('Fit corners', DashFlow.fitCorners),
      ('Solid corners', DashFlow.solidCorners),
      ('Restart per side', DashFlow.restartPerSide),
      ('Continuous', DashFlow.continuous),
    ]) {
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(contour().sides.first.dash!.flow, mode);
      expect(phase().onChanged != null, mode.usesPhase);
      expect(phase().value, 14.1);
      if (mode == DashFlow.fitCorners) {
        // Entering a corner flow with no targets restores the default.
        expect(chip('Dash length').selected, isTrue);
        expect(chip('Dash length').onSelected, isNull);
        await toggle('Gap length');
        await toggle('Corners');
        expect(contour().sides.first.dash!.resizing, DashResize.values.toSet());
        await toggle('Dash length');
        await toggle('Gap length');
        expect(contour().sides.first.dash!.resizing, {DashResize.corners});
        expect(chip('Corners').onSelected, isNull);
      } else if (mode == DashFlow.solidCorners) {
        expect(chip('Corners').selected, isTrue);
        await toggle('Gap length');
        expect(contour().sides.first.dash!.resizing,
            {DashResize.corners, DashResize.gaps});
      } else {
        expect(chip('Corners').selected, isFalse);
        expect(chip('Corners').onSelected, isNull);
        expect(chip('Gap length').selected, isTrue);
      }
      expect(tester.takeException(), isNull);
    }
    await tester.ensureVisible(find.text('Dashes'));
    await tester.tap(find.text('Dashes'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<DashFlow>>(menu).onChanged, isNull);
    expect(contour().sides.first.dash, isNull);
    expect(chip('Gap length').onSelected, isNull);

    await toggle('Markers');
    await toggle('Flip slashes');
    final flipped = (decoration().border as BoxBorder).breaks.single.marker;
    expect((flipped as SlashMarker).flip, isTrue);
    await toggle('Flip slashes');
    await toggle('Point trims');
    expect(contour().count, 6);
    expect(contour().regions(backgroundMerge: false).overlays, hasLength(2));
    await toggle('Zigzag');
    await toggle('Wave');
    await toggle('Double slash');
    await toggle('Dot');
    expect(chip('Flip slashes').onSelected, isNull);
    final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
    sliders[2].onChanged!(9);
    sliders[3].onChanged!(20);
    await tester.pumpAndSettle();
    final split = contour();
    expect(split.sides[1].end, const ZigZagSideEnd.wave(trim: 9, depth: 5));
    expect(split.sides[2].start, const ZigZagSideEnd.wave(trim: 20, depth: 5));
    final marker = split.regions(backgroundMerge: false).overlays.first.$2;
    expect(marker.getBounds().center, const Offset(340, 94));
    await toggle('Wave');
    await toggle('Notch');
    await toggle('Dot');
    await toggle('Triple slash');
    expect(contour().sides[1].end, const NotchedSideEnd(trim: 9));
    await toggle('Box break');
    final box = decoration().border as BoxBorder;
    expect(box.breaks.single.ends, isA<NotchedSideEnd>());
    expect(
        box.breaks.single.marker,
        const SlashMarker(
            count: 3,
            overhang: 5,
            width: 2.5,
            fill: Side(color: Color(0xffbb4624))));
    expect(contour().count, 4);
    expect(contour().regions(backgroundMerge: false).overlays, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeated borders fill a row and animate on its own tap',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        DefaultAssetBundle(bundle: _Images(), child: const example.MyApp()));
    await tester.pumpAndSettle();
    final demo = find.byType(RepeatedBordersExample);
    await tester.scrollUntilVisible(demo, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final expectedWidth =
        example.rowLimit * example.w + (example.rowLimit - 1) * example.spacing;
    expect(tester.getSize(demo).width, expectedWidth);
    final canvas =
        find.descendant(of: demo, matching: find.byType(CustomPaint));
    expect(tester.getSize(canvas), Size(expectedWidth, 300));
    expect(find.text('500 wave rectangles · green + blue at 5% opacity'),
        findsOneWidget);

    final painter = tester.widget<CustomPaint>(canvas).painter!;
    _RotationCanvas sample() {
      final recording = _RotationCanvas();
      painter.paint(recording, tester.getSize(canvas));
      return recording;
    }

    var repaints = 0;
    void onRepaint() => repaints++;
    painter.addListener(onRepaint);
    final begin = sample();
    expect(begin.angles, hasLength(500));
    expect(begin.pictures.toSet(), hasLength(1));
    await tester.ensureVisible(canvas);
    await tester.tap(canvas);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final quarter = sample();
    await tester.pump(const Duration(milliseconds: 250));
    final middle = sample();
    await tester.pumpAndSettle();
    final end = sample();
    expect(repaints, greaterThan(0));
    expect(end.angles, isNot(orderedEquals(begin.angles)));
    for (var i = 0; i < 500; i++) {
      final delta = end.angles[i] - begin.angles[i];
      expect(
          quarter.angles[i],
          closeTo(
              begin.angles[i] + delta * example.curve.transform(0.25), 1e-10));
      expect(middle.angles[i], closeTo(begin.angles[i] + delta * 0.5, 1e-10));
    }
    expect(quarter.pictures.toSet().single, same(begin.pictures.first));
    expect(end.pictures.toSet().single, same(begin.pictures.first));
    // The bottom padding of the list belongs to the final row.
    final scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final listBounds = tester.getRect(find.byType(ListView));
    final trailingPadding = Offset(listBounds.center.dx, listBounds.bottom - 2);
    expect(trailingPadding.dy, greaterThan(tester.getRect(canvas).bottom));
    await tester.tapAt(trailingPadding);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final reverse = sample();
    for (var i = 0; i < 500; i++) {
      expect(reverse.angles[i], closeTo(middle.angles[i], 1e-10));
    }
    await tester.pumpAndSettle();
    expect(sample().angles, orderedEquals(begin.angles));
    painter.removeListener(onRepaint);

    // Isolate the demo when checking narrower layouts: the existing gallery's
    // other rows intentionally retain their four fixed-width examples.
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: RepeatedBordersExample())));
    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pumpAndSettle();
    expect(tester.getSize(canvas), const Size(900, 300));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'gallery animates only the tapped row and restores it after scrolling',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 450));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        DefaultAssetBundle(bundle: _Images(), child: const example.MyApp()));
    await tester.pumpAndSettle();
    Finder tile(String title) =>
        find.byWidgetPredicate((w) => w is example.E && w.title == title);
    final first = tile('No horizontal');
    final peer = tile('Mixed corners');
    final otherRow = tile('Gradient steps');
    Decoration decoration(Finder e) => tester
        .widget<DecoratedBox>(
            find.descendant(of: e, matching: find.byType(DecoratedBox)).first)
        .decoration as Decoration;
    final widget = tester.widget<example.E>(first);
    final otherBegin = tester.widget<example.E>(otherRow).begin;
    expect(decoration(first), widget.begin);
    expect(find.byType(example.E).evaluate().length, lessThan(21));
    await tester.tap(find.text('BoxDecoration'));
    await tester.pumpAndSettle();
    expect(decoration(first), widget.begin);

    final title = tester.getRect(find.text('BoxDecoration'));
    final list = tester.getRect(find.byType(ListView));
    final a = tester.getRect(first), b = tester.getRect(otherRow);
    final gutter = (list.left + title.left) / 2;
    final rightGutter = list.right - (gutter - list.left);
    final betweenRows = (a.bottom + b.top) / 2;
    for (final (p, firstExpanded, secondExpanded) in [
      (Offset(gutter, list.top + 2), true, false),
      (Offset(gutter, title.center.dy), false, false),
      (Offset(a.center.dx, (title.bottom + a.top) / 2), true, false),
      (Offset(rightGutter, a.center.dy), false, false),
      (Offset(a.center.dx, betweenRows - .5), true, false),
      (Offset(gutter, betweenRows), true, true),
      (Offset(gutter, b.top - 1), true, false),
      (Offset(gutter, a.bottom + 1), false, false),
    ]) {
      await tester.tapAt(p);
      await tester.pumpAndSettle();
      expect(decoration(first), firstExpanded ? widget.end : widget.begin,
          reason: 'First row after tapping $p');
      expect(decoration(otherRow),
          secondExpanded ? tester.widget<example.E>(otherRow).end : otherBegin,
          reason: 'Second row after tapping $p');
    }
    await tester.tap(find.text('No horizontal'));
    await tester.pump();
    final widths = <double>[];
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 160));
      final d = decoration(first);
      expect(d.enableCache, isFalse);
      expect(decoration(peer).enableCache, isFalse);
      expect(decoration(otherRow), same(otherBegin));
      widths.add(d
          .buildContours(const Size(200, 100), TextDirection.ltr)
          .last
          .sides
          .last
          .width);
    }
    expect(widths.first, lessThan(30));
    expect(widths.last, greaterThan(10));
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], lessThan(widths[i - 1]));
    }
    await tester.pumpAndSettle();
    expect(decoration(first), widget.end);
    expect(decoration(peer), tester.widget<example.E>(peer).end);
    expect(decoration(otherRow), same(otherBegin));
    await tester.scrollUntilVisible(find.text('Crown'), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    final crown = tile('Crown');
    expect(decoration(crown), tester.widget<example.E>(crown).begin);
    await tester.tap(find.text('Crown'));
    await tester.pumpAndSettle();
    expect(decoration(crown), tester.widget<example.E>(crown).end);
    await tester.scrollUntilVisible(first, -400,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(decoration(first), widget.end);
    expect(decoration(otherRow), same(otherBegin));
    await tester.tap(find.text('No horizontal'));
    await tester.pumpAndSettle();
    expect(decoration(first), widget.begin);
    expect(tester.takeException(), isNull);
  });
}
