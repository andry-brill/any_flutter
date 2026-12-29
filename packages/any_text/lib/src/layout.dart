import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'content.dart';
import 'ellipsis.dart';
import 'measured.dart';
import 'modifiers.dart';
import 'presentation.dart';

/// Prepares adaptive text for measurement and painting without a widget tree.
///
/// Call [layout] with the available space, then [paint] any number of times.
/// Changing constraints reuses the prepared spans and their natural widths.
/// Create a new layout when inputs, inherited settings or fonts change, and
/// [dispose] the previous one.
///
/// Use non-interactive text spans. Embedded widgets and gesture handlers
/// require the ordinary text widget.
final class TextLayout {
  /// Prepares [content] and its eligible [compacts] synchronously.
  ///
  /// Without [context], use concrete [TextContent] throughout. The defaults
  /// are an empty [TextStyle], left-to-right direction, start alignment and
  /// no scaling. Supply [context] during build to resolve deferred sources and
  /// inherit typography, direction, scaling and locale. It is not retained.
  ///
  /// [softWrap] controls automatic line breaks for ordinary text. It defaults
  /// to [DefaultTextStyle.softWrap] with a [context] and true without one.
  TextLayout(
    TextSource content, {
    BuildContext? context,
    List<TextSource> compacts = const [],
    TextStyle? style,
    bool? softWrap,
    int? maxLines = 1,
    TextEllipsis? ellipsis,
    TextOverflow? overflow,
    TextAlign? textAlign,
    TextDirection? textDirection,
    TextScaler? textScaler,
    Locale? locale,
    List<TextModifier> modifiers = const [],
    List<TextModifier> requiredModifiers = const [],
  }) : _paragraphs = prepareText<ParagraphLayout>(
         content,
         context: context,
         compacts: compacts,
         style: style,
         maxLines: maxLines,
         ellipsis: ellipsis,
         overflow: overflow,
         textAlign: textAlign,
         textDirection: textDirection,
         textScaler: textScaler,
         locale: locale,
         modifiers: modifiers,
         requiredModifiers: requiredModifiers,
         measured: MeasuredLayout.new,
         native: (span, base, overflow) {
           validateMeasured(span);
           final defaults = context == null ? null : DefaultTextStyle.of(context);
           var resolved = (defaults?.style ?? const TextStyle()).merge(base);
           if (context != null && MediaQuery.boldTextOf(context)) {
             resolved = resolved.copyWith(fontWeight: FontWeight.bold);
           }
           final policy = overflow ?? resolved.overflow ?? defaults?.overflow ?? TextOverflow.clip;
           final root = TextSpan(style: resolved, locale: locale, children: [span]);
           return _NativeLayout(
             (
               text: context == null ? root : _applySpacing(context, root),
               textAlign: textAlign ?? defaults?.textAlign ?? TextAlign.start,
               textDirection: textDirection ?? (context == null ? TextDirection.ltr : Directionality.of(context)),
               textScaler: textScaler ?? (context == null ? TextScaler.noScaling : MediaQuery.textScalerOf(context)),
               locale: locale ?? (context == null ? null : Localizations.maybeLocaleOf(context)),
               maxLines: maxLines ?? defaults?.maxLines,
               textWidthBasis: defaults?.textWidthBasis ?? TextWidthBasis.parent,
               textHeightBehavior:
                   defaults?.textHeightBehavior ??
                   (context == null ? null : DefaultTextHeightBehavior.maybeOf(context)),
             ),
             policy,
             softWrap ?? defaults?.softWrap ?? true,
           );
         },
       );

  final List<ParagraphLayout> _paragraphs;
  BoxConstraints? _constraints;
  late int _index;
  late Size _size;

  void _checkAlive() {
    if (_paragraphs.isEmpty) throw StateError('TextLayout has been disposed.');
  }

  void _checkLayout() {
    _checkAlive();
    if (_constraints == null) throw StateError('Call TextLayout.layout first.');
  }

  /// Width of the complete primary presentation, before compact selection.
  /// Available even before [layout].
  double get naturalWidth {
    _checkAlive();
    return _paragraphs.first.naturalWidth;
  }

  /// Fits the text and returns its constrained size. The default is unbounded.
  ///
  /// Repeating the same constraints leaves the current layout intact.
  Size layout([BoxConstraints constraints = const BoxConstraints()]) {
    _checkAlive();
    if (_constraints == constraints) return _size;
    if (!constraints.isNormalized || !constraints.minWidth.isFinite || !constraints.minHeight.isFinite) {
      throw ArgumentError.value(constraints, 'constraints', 'Expected normalized constraints with finite minima.');
    }
    _constraints = null;
    final (index, paragraph) = choosePresentation(
      _paragraphs.indexed,
      constraints.maxWidth,
      (item) => item.$2.naturalWidth,
    );
    _size = paragraph.layout(constraints);
    _index = index;
    _constraints = constraints;
    return _size;
  }

  /// Size returned by the most recent [layout].
  Size get size {
    _checkLayout();
    return _size;
  }

  /// Zero for the primary presentation, one for the first compact, and so on.
  int get selectedIndex {
    _checkLayout();
    return _index;
  }

  ParagraphLayout get _selected => _paragraphs[selectedIndex];

  /// Selectable, modified text of the chosen presentation after [layout].
  ///
  /// Custom truncation includes its three literal periods. A stretched gap
  /// contributes two spaces. Native overflow retains the paragraph's full text.
  String get plainText => _selected.plainText;

  /// Whether the chosen text was abbreviated or exceeded its line limit.
  /// Clipping to a shorter box alone does not set this flag.
  bool get didExceedMaxLines => _selected.didExceedMaxLines;

  /// Distance from the top to the first baseline, using the first endpoint
  /// for a stretched pair.
  double baseline([TextBaseline baseline = TextBaseline.alphabetic]) => _selected.baseline(baseline);

  /// Paints the most recent [layout] with its top left at [offset].
  void paint(Canvas canvas, Offset offset) => _selected.paint(canvas, offset);

  /// Releases all owned painters. Further use requires a new [TextLayout].
  void dispose() {
    for (final paragraph in _paragraphs) {
      paragraph.dispose();
    }
    _paragraphs.clear();
  }
}

// Flutter's Text applies accessibility spacing to ordinary TextSpan runs,
// leaving specialized span subclasses in control of their own typography.
TextSpan _applySpacing(BuildContext context, TextSpan root) {
  final height = MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
  final letter = MediaQuery.maybeLetterSpacingOverrideOf(context);
  final word = MediaQuery.maybeWordSpacingOverrideOf(context);
  if (height == null && letter == null && word == null) return root;
  final spacing = TextStyle(height: height, letterSpacing: letter, wordSpacing: word);
  TextSpan apply(TextSpan span) => TextSpan(
    text: span.text,
    style: span.style?.merge(spacing) ?? spacing,
    locale: span.locale,
    children: span.children?.map((s) => s is TextSpan && s.runtimeType == TextSpan ? apply(s) : s).toList(),
  );
  return apply(root);
}

final class _NativeLayout implements ParagraphLayout {
  _NativeLayout(this._config, this._overflow, this._softWrap);

  // Resolve inherited values up front, but allocate no painters for alternatives
  // we never reach or if preparing a later alternative throws.
  final ({
    TextSpan text,
    TextAlign textAlign,
    TextDirection textDirection,
    TextScaler textScaler,
    Locale? locale,
    int? maxLines,
    TextWidthBasis textWidthBasis,
    ui.TextHeightBehavior? textHeightBehavior,
  })
  _config;
  final TextOverflow _overflow;
  final bool _softWrap;
  TextPainter? _painter;
  TextPainter get _text => _painter ??= TextPainter(
    text: _config.text,
    textAlign: _config.textAlign,
    textDirection: _config.textDirection,
    textScaler: _config.textScaler,
    locale: _config.locale,
    maxLines: _config.maxLines,
    ellipsis: _overflow == TextOverflow.ellipsis ? '\u2026' : null,
    textWidthBasis: _config.textWidthBasis,
    textHeightBehavior: _config.textHeightBehavior,
  );
  Size? _size;
  bool _clip = false;
  ui.Shader? _fade;

  @override
  double get naturalWidth {
    if (_size == null) _text.layout();
    return _text.maxIntrinsicWidth;
  }

  @override
  Size layout(BoxConstraints constraints) {
    _text.layout(
      minWidth: constraints.minWidth,
      maxWidth: _softWrap || _overflow == TextOverflow.ellipsis ? constraints.maxWidth : double.infinity,
    );
    final size = _size = constraints.constrain(_text.size);
    final horizontal = size.width < _text.width;
    final overflow = horizontal || size.height < _text.height || _text.didExceedMaxLines;
    _clip = overflow && _overflow != TextOverflow.visible;
    _fade?.dispose();
    _fade = null;
    if (overflow && _overflow == TextOverflow.fade) _fade = _fadeShader(size, horizontal);
    return size;
  }

  // Match RenderParagraph's horizontal ellipsis width or half-line vertical fade.
  ui.Shader _fadeShader(Size size, bool horizontal) {
    final marker = TextPainter(
      text: TextSpan(text: '\u2026', style: _text.text!.style),
      textDirection: _text.textDirection,
      textScaler: _text.textScaler,
      locale: _text.locale,
    );
    try {
      marker.layout();
      final (start, end) = switch ((horizontal, _text.textDirection)) {
        (false, _) => (Offset(0, size.height - marker.height / 2), Offset(0, size.height)),
        (true, TextDirection.rtl) => (Offset(marker.width, 0), Offset.zero),
        _ => (Offset(size.width - marker.width, 0), Offset(size.width, 0)),
      };
      return ui.Gradient.linear(start, end, const [Color(0xffffffff), Color(0x00ffffff)]);
    } finally {
      marker.dispose();
    }
  }

  @override
  String get plainText => _text.plainText;

  @override
  bool get didExceedMaxLines => _text.didExceedMaxLines;

  // RenderParagraph currently uses the alphabetic baseline for both requests.
  @override
  double baseline(TextBaseline baseline) => _text.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  @override
  void paint(Canvas canvas, Offset offset) {
    if (!_clip) return _text.paint(canvas, offset);
    final bounds = offset & _size!;
    if (_fade == null) {
      canvas.save();
    } else {
      canvas.saveLayer(bounds, Paint());
    }
    try {
      canvas.clipRect(bounds);
      _text.paint(canvas, offset);
      if (_fade != null) {
        canvas.translate(offset.dx, offset.dy);
        canvas.drawRect(
          Offset.zero & _size!,
          Paint()
            ..blendMode = BlendMode.modulate
            ..shader = _fade,
        );
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  void dispose() {
    _fade?.dispose();
    _painter?.dispose();
  }
}
