import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Text;
import 'package:flutter/widgets.dart' as flutter show Text;

import 'content.dart';
import 'ellipsis.dart';
import 'modifiers.dart';

/// Displays the first presentation that fits, or abbreviates the last one.
///
/// The primary presentation is always tried first. Use [compacts] in descending
/// order of preference. Only the visible alternative contributes semantics.
/// Set [maxLines] to null to wrap ordinary text without a line limit.
class Text extends StatelessWidget {
  /// Displays [content] with optional [compacts] in order of preference.
  ///
  /// Each [TextSource] can resolve to [TextContent.plain], [TextContent.rich]
  /// or [TextContent.stretched]. All eligible alternatives resolve during build.
  const Text(
    this.content, {
    super.key,
    this.compacts = const [],
    this.style,
    this.maxLines = 1,
    this.ellipsis,
    this.overflow,
    this.textAlign,
    this.textDirection,
    this.textScaler,
    this.locale,
    this.modifiers = const [],
    this.requiredModifiers = const [],
    this.semanticsLabel,
  });

  /// The primary presentation before fitting.
  final TextSource content;

  /// Complete alternatives in preference order, used only for one line.
  final List<TextSource> compacts;

  /// Base typography shared by all alternatives.
  final TextStyle? style;

  /// Positive line limit, or null for ordinary, unlimited text.
  final int? maxLines;

  /// Placement for overflow. Defaults to end for labels and middle for pairs.
  final TextEllipsis? ellipsis;

  /// Native overflow for ordinary text. Defaults to ellipsis for finite limits.
  final TextOverflow? overflow;

  /// Paragraph alignment for ordinary labels.
  final TextAlign? textAlign;

  /// Base direction for text shaping. Defaults to the surrounding direction.
  final TextDirection? textDirection;

  /// Text scaling, inherited from MediaQuery by default.
  final TextScaler? textScaler;

  /// Locale used for font selection.
  final Locale? locale;

  /// Transformations applied in descending priority order before fitting.
  /// Each presentation can replace this list with [TextContent.modifiers].
  final List<TextModifier> modifiers;

  /// Adapter transformations retained when a presentation replaces [modifiers].
  /// An explicit [WhitespaceModifier] overrides the adapter's whitespace default.
  final List<TextModifier> requiredModifiers;

  /// Accessible label in place of the selected presentation's full text.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (maxLines != null && maxLines! <= 0) throw ArgumentError.value(maxLines, 'maxLines');
    final primary = _presentation(context, content);
    if (maxLines != 1 || compacts.isEmpty) return primary;
    return _CompactText(children: [primary, for (final alternative in compacts) _presentation(context, alternative)]);
  }

  Widget _presentation(BuildContext context, TextSource source) {
    final value = source.resolve(context);
    final base = style?.merge(value.style) ?? value.style;
    final placement = value.ellipsis ?? ellipsis;
    final pair = value is StretchedContent ? value : null;
    final inherited = pair?.modifiers ?? modifiers;
    final adapters = pair == null ? requiredModifiers : _combine(requiredModifiers, pair.requiredModifiers);

    TextSpan prepare(TextContent label) {
      final input = switch (label) {
        PlainContent() => TextSpan(text: label.text),
        RichContent() => label.span,
        StretchedContent() => throw UnsupportedError(
          'Stretched pairs cannot be nested. Use plain or rich text for each endpoint.',
        ),
      };
      return applySpanModifiers(
        input,
        label.modifiers ?? inherited,
        _combine(adapters, label.requiredModifiers),
        singleLine: maxLines == 1,
      );
    }

    final first = pair?.start.resolve(context) ?? value;
    final last = pair?.end.resolve(context);
    final span = prepare(first);
    if (pair == null && (placement == null || placement == TextEllipsis.end)) {
      return flutter.Text.rich(
        span,
        style: base,
        textAlign: textAlign,
        textDirection: textDirection,
        textScaler: textScaler,
        locale: locale,
        overflow: value.overflow ?? overflow ?? (maxLines == null ? null : TextOverflow.ellipsis),
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
      );
    }
    if (maxLines != 1) throw UnsupportedError('Stretched pairs and custom ellipsis require maxLines: 1.');
    final defaults = DefaultTextStyle.of(context);
    final resolved = defaults.style.merge(base);
    final resolvedStyle = pair == null ? resolved.merge(span.style) : resolved;
    TextSpan measured(TextSpan run, TextStyle? endpointStyle) {
      _validateMeasured(run);
      return TextSpan(style: resolved.merge(endpointStyle), children: [run]);
    }

    return _EllipsizedText(
      start: measured(span, pair == null ? null : first.style),
      end: last == null ? null : measured(prepare(last), last.style),
      style: resolvedStyle,
      type: placement ?? TextEllipsis.middle,
      textAlign: pair == null ? textAlign ?? defaults.textAlign ?? TextAlign.start : TextAlign.start,
      direction: textDirection ?? Directionality.of(context),
      scaler: textScaler ?? MediaQuery.textScalerOf(context),
      locale: locale ?? resolvedStyle.locale ?? Localizations.maybeLocaleOf(context),
      semanticsLabel: semanticsLabel,
    );
  }
}

List<TextModifier> _combine(List<TextModifier> outer, List<TextModifier> inner) {
  if (outer.isEmpty) return inner;
  if (inner.isEmpty) return outer;
  return [...outer, ...inner];
}

void _validateMeasured(InlineSpan span) {
  if (span is! TextSpan || span.recognizer != null || span.onEnter != null || span.onExit != null) {
    throw UnsupportedError('Measured ellipsis requires non-interactive TextSpan trees without embedded widgets.');
  }
  for (final child in span.children ?? const <InlineSpan>[]) {
    _validateMeasured(child);
  }
}

/// Selects complete text presentations already resolved and normalized to one line.
class _CompactText extends MultiChildRenderObjectWidget {
  const _CompactText({required super.children}) : assert(children.length > 0);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCompactText();
}

class _CompactParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCompactText extends RenderBox with ContainerRenderObjectMixin<RenderBox, _CompactParentData> {
  RenderBox? _selected;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CompactParentData) child.parentData = _CompactParentData();
  }

  RenderBox _choose(double width) {
    var child = firstChild!;
    while (true) {
      if (child.getMaxIntrinsicWidth(double.infinity) <= width) return child;
      final next = childAfter(child);
      if (next == null) return child;
      child = next;
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    var width = double.infinity;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      width = math.min(width, child.getMinIntrinsicWidth(height));
    }
    return width;
  }

  @override
  double computeMaxIntrinsicWidth(double height) => firstChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) => _choose(width).getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _choose(width).getMaxIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _choose(constraints.maxWidth).getDryLayout(constraints);

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) =>
      _choose(constraints.maxWidth).getDryBaseline(constraints, baseline);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _selected?.getDistanceToActualBaseline(baseline);

  @override
  void performLayout() {
    final selected = _choose(constraints.maxWidth);
    selected.layout(constraints, parentUsesSize: true);
    size = selected.size;
    if (_selected != selected) {
      _selected = selected;
      markNeedsSemanticsUpdate();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) => context.paintChild(_selected!, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _selected!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_selected != null) visitor(_selected!);
  }
}

const _ellipsis = '...';
const _stretchedSeparator = '  ';

class _EllipsizedText extends LeafRenderObjectWidget {
  const _EllipsizedText({
    required this.start,
    required this.end,
    required this.style,
    required this.type,
    required this.direction,
    required this.scaler,
    required this.locale,
    required this.textAlign,
    required this.semanticsLabel,
  });

  final TextSpan start;
  final TextSpan? end;
  final TextEllipsis type;
  final TextStyle style;
  final TextAlign textAlign;
  final TextDirection direction;
  final TextScaler scaler;
  final Locale? locale;
  final String? semanticsLabel;

  @override
  _RenderEllipsizedText createRenderObject(BuildContext context) => _RenderEllipsizedText(this);

  @override
  void updateRenderObject(BuildContext context, _RenderEllipsizedText renderObject) => renderObject.update(this);
}

class _RenderEllipsizedText extends RenderBox {
  _RenderEllipsizedText(this._widget);
  _EllipsizedText _widget;
  _EllipsizedLayout? _layout;

  void update(_EllipsizedText widget) {
    final old = _widget;
    _widget = widget;
    if (old.start != widget.start ||
        old.end != widget.end ||
        old.style != widget.style ||
        old.type != widget.type ||
        old.textAlign != widget.textAlign ||
        old.scaler != widget.scaler ||
        old.direction != widget.direction ||
        old.locale != widget.locale) {
      markNeedsLayout();
    }
    if (old.start != widget.start ||
        old.end != widget.end ||
        old.direction != widget.direction ||
        old.semanticsLabel != widget.semanticsLabel) {
      markNeedsSemanticsUpdate();
    }
  }

  T _measure<T>(T Function(_EllipsizedLayout layout) measure) {
    final layout = _EllipsizedLayout(_widget);
    try {
      return measure(layout);
    } finally {
      layout.dispose();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => _measure((layout) => layout.naturalWidth);

  @override
  double computeMinIntrinsicHeight(double width) => computeDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _measure((layout) => layout.layout(constraints));

  @override
  double computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => _measure((layout) {
    layout.layout(constraints);
    return layout.baseline(baseline);
  });

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _layout?.baseline(baseline);

  @override
  void performLayout() {
    _layout?.dispose();
    _layout = _EllipsizedLayout(_widget);
    size = _layout!.layout(constraints);
  }

  @override
  void paint(PaintingContext context, Offset offset) => _layout!.paint(context.canvas, offset, size.width);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
    final end = _widget.end;
    config.label =
        _widget.semanticsLabel ??
        (_widget.start.toPlainText() + (end == null ? '' : _stretchedSeparator + end.toPlainText()));
    config.textDirection = _widget.direction;
  }

  @override
  void dispose() {
    _layout?.dispose();
    super.dispose();
  }
}

/// Each speculative measurement owns its painters and leaves painted state alone.
class _EllipsizedLayout {
  final _EllipsizedText widget;
  final TextPainter _text;
  TextPainter? _start, _end;
  bool _stretched = false;

  _EllipsizedLayout(this.widget) : _text = _painter(widget, widget.textAlign);

  static TextPainter _painter(_EllipsizedText widget, TextAlign align) => TextPainter(
    textDirection: widget.direction,
    textScaler: widget.scaler,
    locale: widget.locale,
    maxLines: 1,
    textAlign: align,
  );

  double _measure(TextSpan span) {
    _text.text = span;
    _text.layout();
    return _text.width;
  }

  double get naturalWidth {
    final end = widget.end;
    if (end == null) return _measure(widget.start);
    _start = _painter(widget, TextAlign.start)
      ..text = widget.start
      ..layout();
    _end = _painter(widget, TextAlign.start)
      ..text = end
      ..layout();
    return _start!.width + _measure(TextSpan(text: _stretchedSeparator, style: widget.style)) + _end!.width;
  }

  Size layout(BoxConstraints constraints) {
    final end = widget.end;
    if (end != null && naturalWidth <= constraints.maxWidth) {
      _stretched = true;
      return constraints.constrain(
        Size(
          constraints.hasBoundedWidth ? constraints.maxWidth : _start!.width + _text.width + _end!.width,
          math.max(_start!.height, _end!.height),
        ),
      );
    }
    final source = end == null
        ? widget.start
        : TextSpan(
            style: widget.style,
            children: [
              widget.start,
              const TextSpan(text: _stretchedSeparator),
              end,
            ],
          );
    var chosen = source;
    if (_measure(source) > constraints.maxWidth) {
      // Grapheme boundaries can cross span boundaries. Slice by UTF-16 offset
      // only after segmenting the entire visible string, without semantic labels.
      final offsets = [0];
      for (final cluster in source.toPlainText(includeSemanticsLabels: false).characters) {
        offsets.add(offsets.last + cluster.length);
      }
      TextSpan abbreviated(int length) {
        final prefix = switch (widget.type) {
          TextEllipsis.start => 0,
          TextEllipsis.end => length,
          TextEllipsis.middle => (length + 1) ~/ 2,
        };
        final suffix = length - prefix;
        return TextSpan(
          style: widget.style,
          children: [
            if (prefix > 0) _sliceText(source, 0, offsets[prefix]),
            const TextSpan(text: _ellipsis),
            if (suffix > 0) _sliceText(source, offsets[offsets.length - 1 - suffix], offsets.last),
          ],
        );
      }

      final dots = TextSpan(text: _ellipsis, style: widget.style);
      chosen = _measure(dots) <= constraints.maxWidth ? dots : TextSpan(text: '', style: widget.style);
      var low = 1;
      var high = offsets.length - 2;
      while (low <= high) {
        final length = (low + high) ~/ 2;
        final candidate = abbreviated(length);
        if (_measure(candidate) <= constraints.maxWidth) {
          chosen = candidate;
          low = length + 1;
        } else {
          high = length - 1;
        }
      }
    }
    _text.text = chosen;
    _text.layout(minWidth: end != null && constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth);
    return constraints.constrain(Size(_text.width, _text.height));
  }

  double baseline(TextBaseline baseline) => (_stretched ? _start! : _text).computeDistanceToActualBaseline(baseline);

  void paint(Canvas canvas, Offset offset, double width) {
    if (_stretched) {
      _start!.paint(canvas, offset);
      _end!.paint(canvas, offset + Offset(width - _end!.width, 0));
    } else {
      _text.paint(canvas, offset);
    }
  }

  void dispose() {
    _text.dispose();
    _start?.dispose();
    _end?.dispose();
  }
}

TextSpan _sliceText(TextSpan source, int start, int end) {
  var offset = 0;
  TextSpan slice(TextSpan span) {
    final text = span.text ?? '';
    final from = (start - offset).clamp(0, text.length), to = (end - offset).clamp(0, text.length);
    offset += text.length;
    final children = [for (final child in span.children ?? const <InlineSpan>[]) slice(child as TextSpan)];
    return TextSpan(style: span.style, locale: span.locale, text: text.substring(from, to), children: children);
  }

  return slice(source);
}
