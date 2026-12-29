import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ellipsis.dart';
import 'presentation.dart';

const _ellipsis = '...';

/// The same fitted runs supply the canvas and Flutter's selectable paragraphs.
typedef FittedLine = ({TextSpan start, TextSpan? end, double startWidth, double endOffset, double height});

final class MeasuredLayout implements ParagraphLayout {
  MeasuredLayout(this.text);

  final MeasuredText text;
  TextPainter? _line, _start, _end;
  bool _stretched = false;
  bool _abbreviated = false;
  late double _width;

  TextPainter _painter(TextAlign align) => TextPainter(
    textDirection: text.direction,
    textScaler: text.scaler,
    locale: text.locale,
    maxLines: 1,
    textAlign: align,
  );

  TextPainter get _text => _line ??= _painter(text.textAlign);

  double _measure(TextSpan span) {
    _text.text = span;
    _text.layout();
    return _text.width;
  }

  @override
  late final double naturalWidth = _naturalWidth();

  double _naturalWidth() {
    final end = text.end;
    if (end == null) return _measure(text.start);
    _start = _painter(TextAlign.start);
    _end = _painter(TextAlign.start);
    _start!
      ..text = text.start
      ..layout();
    _end!
      ..text = end
      ..layout();
    return _start!.width + _measure(TextSpan(text: stretchedSeparator, style: text.style)) + _end!.width;
  }

  late final _source = text.end == null
      ? text.start
      : TextSpan(
          style: text.style,
          children: [
            text.start,
            const TextSpan(text: stretchedSeparator),
            text.end!,
          ],
        );
  late final _sourceWidth = text.end == null ? naturalWidth : _measure(_source);

  // A cluster can cross span boundaries. Segment the complete label once,
  // ignoring spoken substitutions, and slice only at these UTF-16 offsets.
  late final _offsets = _graphemeOffsets(_source);

  static List<int> _graphemeOffsets(TextSpan source) {
    final offsets = [0];
    for (final cluster in source.toPlainText(includeSemanticsLabels: false).characters) {
      offsets.add(offsets.last + cluster.length);
    }
    return offsets;
  }

  TextSpan _abbreviate(double width) {
    final dots = TextSpan(text: _ellipsis, style: text.style);
    var chosen = _measure(dots) <= width ? dots : TextSpan(text: '', style: text.style);
    var low = 1;
    var high = _offsets.length - 2;
    while (low <= high) {
      final length = (low + high) ~/ 2;
      final prefix = switch (text.type) {
        TextEllipsis.start => 0,
        TextEllipsis.end => length,
        TextEllipsis.middle => (length + 1) ~/ 2,
      };
      final suffix = length - prefix;
      final candidate = TextSpan(
        style: text.style,
        children: [
          if (prefix > 0) _sliceText(_source, 0, _offsets[prefix]),
          const TextSpan(text: _ellipsis),
          if (suffix > 0) _sliceText(_source, _offsets[_offsets.length - 1 - suffix], _offsets.last),
        ],
      );
      if (_measure(candidate) <= width) {
        chosen = candidate;
        low = length + 1;
      } else {
        high = length - 1;
      }
    }
    return chosen;
  }

  @override
  Size layout(BoxConstraints constraints) {
    final pair = text.end != null;
    _stretched = pair && naturalWidth <= constraints.maxWidth;
    _abbreviated = !_stretched && _sourceWidth > constraints.maxWidth;
    if (_stretched) {
      _width = constraints.constrainWidth(constraints.hasBoundedWidth ? constraints.maxWidth : naturalWidth);
      return constraints.constrain(Size(_width, _height));
    }
    _text.text = _abbreviated ? _abbreviate(constraints.maxWidth) : _source;
    _text.layout(minWidth: pair && constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth);
    final size = constraints.constrain(_text.size);
    _width = size.width;
    return size;
  }

  TextPainter get _first => _stretched ? _start! : _text;
  double get _endOffset => _width - _end!.width;
  double get _height => _stretched ? math.max(_start!.height, _end!.height) : _text.height;

  FittedLine get line => (
    start: _first.text! as TextSpan,
    end: _stretched ? text.end : null,
    startWidth: _first.width,
    endOffset: _stretched ? _endOffset : _width,
    height: _height,
  );

  @override
  String get plainText => _stretched ? _start!.plainText + stretchedSeparator + _end!.plainText : _text.plainText;

  @override
  bool get didExceedMaxLines => _abbreviated || _first.didExceedMaxLines || (_stretched && _end!.didExceedMaxLines);

  @override
  double baseline(TextBaseline baseline) => _first.computeDistanceToActualBaseline(baseline);

  @override
  void paint(Canvas canvas, Offset offset) {
    _first.paint(canvas, offset);
    if (_stretched) _end!.paint(canvas, offset + Offset(_endOffset, 0));
  }

  @override
  void dispose() {
    _line?.dispose();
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
