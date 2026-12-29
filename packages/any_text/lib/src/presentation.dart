import 'package:flutter/widgets.dart';

import 'content.dart';
import 'ellipsis.dart';
import 'modifiers.dart';

const stretchedSeparator = '  ';

/// Fully resolved inputs to the single-line fitting algorithm.
typedef MeasuredText = ({
  TextSpan start,
  TextSpan? end,
  TextStyle style,
  TextEllipsis type,
  TextAlign textAlign,
  TextDirection direction,
  TextScaler scaler,
  Locale? locale,
});

/// Resolve and transform each eligible occurrence once. Only ordinary labels
/// can defer default style resolution to Flutter's Text widget.
List<T> prepareText<T>(
  TextSource content, {
  required BuildContext? context,
  required List<TextSource> compacts,
  required TextStyle? style,
  required int? maxLines,
  required TextEllipsis? ellipsis,
  required TextOverflow? overflow,
  required TextAlign? textAlign,
  required TextDirection? textDirection,
  required TextScaler? textScaler,
  required Locale? locale,
  required List<TextModifier> modifiers,
  required List<TextModifier> requiredModifiers,
  required T Function(TextSpan span, TextStyle? style, TextOverflow? overflow) native,
  required T Function(MeasuredText text) measured,
}) {
  if (maxLines != null && maxLines <= 0) throw ArgumentError.value(maxLines, 'maxLines');

  TextContent resolve(TextSource source) {
    if (context != null) return source.resolve(context);
    if (source is TextContent) return source;
    throw ArgumentError('A deferred TextSource requires a BuildContext. Pass context or use TextContent directly.');
  }

  T prepare(TextSource source) {
    final value = resolve(source);
    final base = style?.merge(value.style) ?? value.style;
    final placement = value.ellipsis ?? ellipsis;
    final pair = value is StretchedContent ? value : null;
    final inherited = pair?.modifiers ?? modifiers;
    final adapters = pair == null ? requiredModifiers : _combine(requiredModifiers, pair.requiredModifiers);

    TextSpan transform(TextContent label) {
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

    final first = pair == null ? value : resolve(pair.start);
    final last = pair == null ? null : resolve(pair.end);
    final span = transform(first);
    if (pair == null && (placement == null || placement == TextEllipsis.end)) {
      return native(span, base, value.overflow ?? overflow ?? (maxLines == null ? null : TextOverflow.ellipsis));
    }
    if (maxLines != 1) throw UnsupportedError('Stretched pairs and custom ellipsis require maxLines: 1.');
    final defaults = context == null ? null : DefaultTextStyle.of(context);
    final resolved = (defaults?.style ?? const TextStyle()).merge(base);
    final resolvedStyle = pair == null ? resolved.merge(span.style) : resolved;
    TextSpan endpoint(TextSpan run, TextStyle? endpointStyle) {
      validateMeasured(run);
      return TextSpan(style: resolved.merge(endpointStyle), children: [run]);
    }

    return measured((
      start: endpoint(span, pair == null ? null : first.style),
      end: last == null ? null : endpoint(transform(last), last.style),
      style: resolvedStyle,
      type: placement ?? TextEllipsis.middle,
      textAlign: pair == null ? textAlign ?? defaults?.textAlign ?? TextAlign.start : TextAlign.start,
      direction: textDirection ?? (context == null ? TextDirection.ltr : Directionality.of(context)),
      scaler: textScaler ?? (context == null ? TextScaler.noScaling : MediaQuery.textScalerOf(context)),
      locale: locale ?? resolvedStyle.locale ?? (context == null ? null : Localizations.maybeLocaleOf(context)),
    ));
  }

  return [
    prepare(content),
    if (maxLines == 1)
      for (final alternative in compacts) prepare(alternative),
  ];
}

List<TextModifier> _combine(List<TextModifier> outer, List<TextModifier> inner) {
  if (outer.isEmpty) return inner;
  if (inner.isEmpty) return outer;
  return [...outer, ...inner];
}

void validateMeasured(InlineSpan span) {
  if (span is! TextSpan || span.recognizer != null || span.onEnter != null || span.onExit != null) {
    throw UnsupportedError('Text measurement requires non-interactive TextSpan trees without embedded widgets.');
  }
  for (final child in span.children ?? const <InlineSpan>[]) {
    validateMeasured(child);
  }
}

/// The last candidate is the fallback even if it needs truncation.
T choosePresentation<T>(Iterable<T> candidates, double width, double Function(T) naturalWidth) {
  final iterator = candidates.iterator..moveNext();
  var current = iterator.current;
  while (iterator.moveNext() && naturalWidth(current) > width) {
    current = iterator.current;
  }
  return current;
}

abstract interface class ParagraphLayout {
  double get naturalWidth;
  Size layout(BoxConstraints constraints);
  double baseline(TextBaseline baseline);
  bool get didExceedMaxLines;
  String get plainText;
  void paint(Canvas canvas, Offset offset);
  void dispose();
}
