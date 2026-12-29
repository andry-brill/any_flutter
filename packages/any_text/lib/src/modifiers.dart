import 'package:flutter/widgets.dart';

/// A reusable transformation applied before measurement and fitting.
///
/// Implementations should be immutable. Edit only the supplied [ModifierText]
/// and do not retain it. Implement value equality for configurable modifiers.
@immutable
abstract class TextModifier {
  /// Defaults to [ModifierPriority.content].
  const TextModifier({this.priority = ModifierPriority.content});

  /// Higher numbers run first. Ties keep declaration order.
  /// Both text and style can change at any priority. Earlier modifiers do not rerun.
  final int priority;

  /// Updates the current presentation. The next modifier sees these edits.
  void apply(ModifierText text);
}

/// Reference priorities for transformations of a label or stretched endpoint.
abstract final class ModifierPriority {
  /// Normalize whitespace.
  static const int normalization = 1000;

  /// Edit characters, including decorative padding.
  static const int content = 0;

  /// Select fonts using the text available at this point.
  static const int typography = -1000;

  /// Apply visual adjustments before measurement.
  static const int styling = -2000;
}

/// Treatment of ordinary spaces, CR, LF and Unicode line/paragraph breaks.
/// Tabs and nonbreaking spaces are preserved in both modes.
enum WhitespaceModifier implements TextModifier {
  /// Collapse each group into one space, retaining a space at either edge.
  collapse,

  /// Keep authored whitespace, even when displaying a single line.
  preserve;

  @override
  int get priority => ModifierPriority.normalization;

  static final _spaces = RegExp(r'[ \r\n\u2028\u2029]+');

  /// Transforms successive fragments of one label outside a widget.
  /// Start a fresh sequence per label. Pass null at a protected object.
  String Function(String?) startSequence() {
    var trailingSpace = false;
    return (fragment) {
      if (fragment == null) {
        trailingSpace = false;
        return '';
      }
      if (fragment.isEmpty || this == preserve) return fragment;
      final value = fragment.replaceAll(_spaces, ' ');
      final joined = trailingSpace && value.startsWith(' ');
      trailingSpace = value.endsWith(' ');
      return joined ? value.substring(1) : value;
    };
  }

  @override
  void apply(ModifierText text) {
    if (this == preserve) return;
    final normalize = startSequence();
    for (final run in text._runs) {
      final value = normalize(run?.text);
      if (run != null) run.text = value;
    }
  }
}

/// A glyph with its own font that must survive text and style modifiers.
/// Like an embedded widget, it separates adjacent whitespace sequences.
final class ProtectedTextSpan extends TextSpan {
  /// Preserves [text] and its style when modifiers transform surrounding runs.
  const ProtectedTextSpan({required String text, super.style, super.semanticsLabel}) : super(text: text);
}

/// One occurrence of text in a label. Only edit it during [TextModifier.apply].
final class TextRun {
  TextRun._(this._owner, this.index, this._text, this._style);

  final ModifierText _owner;

  /// Position among authored runs, counting protected objects.
  final int index;
  String _text;
  TextStyle? _style;

  /// Characters in this run.
  String get text => _text;
  set text(String value) {
    _owner._checkActive();
    if (_text == value) return;
    _owner._changed = true;
    _text = value;
  }

  /// Local style. An empty style inherits from the enclosing span or widget.
  TextStyle get style => _style ?? const TextStyle();
  set style(TextStyle value) {
    _owner._checkActive();
    if (_style == value) return;
    _owner._changed = true;
    _style = value;
  }
}

/// Editable text for one label or endpoint. Protected objects occupy slots
/// in document order. Decorative text is kept outside the authored runs.
final class ModifierText {
  ModifierText._();

  final List<TextRun?> _runs = [];
  String _start = '', _end = '';
  bool _changed = false;
  bool _active = false;

  /// Editable authored fragments in document order, excluding decorations,
  /// embedded widgets and protected glyphs.
  Iterable<TextRun> get editableRuns => _runs.whereType<TextRun>();

  void _checkActive() {
    if (!_active) throw StateError('Only edit runs during TextModifier.apply.');
  }

  void _add(String? text, [TextStyle? style]) {
    _runs.add(text == null ? null : TextRun._(this, _runs.length, text, style));
  }

  /// Processes runs outside a widget, without an implicit line limit.
  /// Supply null per protected object. Use [runAt] to read edited strings.
  static ModifierText run(Iterable<String?> runs, List<TextModifier> modifiers) {
    final value = ModifierText._();
    for (final run in runs) {
      value._add(run);
    }
    value._apply(_ordered(modifiers, const [], false));
    return value;
  }

  void _apply(List<TextModifier> modifiers) {
    _active = true;
    try {
      for (final modifier in modifiers) {
        modifier.apply(this);
      }
    } finally {
      _active = false;
    }
  }

  /// The edited string at an original index, or null for a protected object.
  String? runAt(int index) => _runs[index]?.text;

  /// Current visible text, with an object replacement character per protected run.
  String get text => _start + _runs.map((run) => run?.text ?? '\uFFFC').join() + _end;

  /// Transforms nonempty editable runs, including earlier decorations.
  void mapText(String Function(String value) transform) {
    _checkActive();
    if (_start.isNotEmpty) _start = transform(_start);
    for (final run in editableRuns) {
      if (run.text.isNotEmpty) run.text = transform(run.text);
    }
    if (_end.isNotEmpty) _end = transform(_end);
  }

  /// Keeps selected graphemes across run boundaries, preserving protected runs.
  void retainGraphemes(bool Function(int index, String grapheme) keep) {
    _checkActive();
    final source = text;
    final retained = List<bool>.filled(source.length, true);
    var offset = 0, index = 0;
    for (final cluster in source.characters) {
      final end = offset + cluster.length;
      if (!keep(index++, cluster)) retained.fillRange(offset, end, false);
      offset = end;
    }
    offset = 0;
    String filter(String run) {
      final start = offset;
      offset += run.length;
      if (!retained.getRange(start, offset).contains(false)) return run;
      return String.fromCharCodes([
        for (var i = 0; i < run.length; i++)
          if (retained[start + i]) run.codeUnitAt(i),
      ]);
    }

    _start = filter(_start);
    for (final run in _runs) {
      if (run == null) {
        offset++;
      } else {
        run.text = filter(run.text);
      }
    }
    _end = filter(_end);
  }

  /// Adds decorative text in logical order without changing the spoken label.
  void surround({String start = '', String end = ''}) {
    _checkActive();
    _start = start + _start;
    _end += end;
  }

  /// Wraps a span only when a modifier supplied visible decorations.
  TextSpan decorate(TextSpan span) {
    if (_start.isEmpty && _end.isEmpty) return span;
    return TextSpan(
      style: span.style,
      children: [
        if (_start.isNotEmpty) TextSpan(text: _start, semanticsLabel: ''),
        span,
        if (_end.isNotEmpty) TextSpan(text: _end, semanticsLabel: ''),
      ],
    );
  }
}

// Stable insertion for the typically short lists. Pick one whitespace policy
// after inheritance, with an explicit label choice overriding the default.
List<TextModifier> _ordered(List<TextModifier> modifiers, List<TextModifier> requiredModifiers, bool singleLine) {
  if (modifiers.isEmpty && requiredModifiers.isEmpty) {
    return singleLine ? const [WhitespaceModifier.collapse] : const [];
  }
  final result = <TextModifier>[if (singleLine) WhitespaceModifier.collapse];
  for (final next in requiredModifiers.followedBy(modifiers)) {
    if (next is WhitespaceModifier) {
      result.remove(WhitespaceModifier.collapse);
      if (next == WhitespaceModifier.preserve) continue;
    }
    var index = result.length;
    while (index > 0 && result[index - 1].priority < next.priority) {
      index--;
    }
    result.insert(index, next);
  }
  return result;
}

// Apply one label's modifiers in order before handing the span to layout.
TextSpan applySpanModifiers(
  TextSpan span,
  List<TextModifier> modifiers,
  List<TextModifier> requiredModifiers, {
  required bool singleLine,
}) {
  if (span is ProtectedTextSpan) return span;
  final ordered = _ordered(modifiers, requiredModifiers, singleLine);
  if (ordered.isEmpty) return span;
  final value = ModifierText._();
  void collect(InlineSpan current) {
    if (current is! TextSpan || current is ProtectedTextSpan) {
      value._add(null);
      return;
    }
    if (current.text != null) value._add(current.text, current.style);
    current.children?.forEach(collect);
  }

  collect(span);
  value._apply(ordered);
  if (!value._changed) return value.decorate(span);
  var index = 0;
  InlineSpan rebuild(InlineSpan current) {
    if (current is! TextSpan || current is ProtectedTextSpan) {
      index++;
      return current;
    }
    final run = current.text == null ? null : value._runs[index++];
    final children = current.children;
    List<InlineSpan>? changed;
    if (children != null) {
      for (var i = 0; i < children.length; i++) {
        final child = rebuild(children[i]);
        if (!identical(child, children[i])) (changed ??= List.of(children))[i] = child;
      }
    }
    final text = run?.text ?? current.text;
    final style = run?._style ?? current.style;
    if (text == current.text && style == current.style && changed == null) return current;
    // A span may own both text and children. Keep its original style on the
    // parent so changes to the direct run cannot leak into those children.
    final split = style != current.style && children?.isNotEmpty == true;
    final edited = TextSpan(
      text: text,
      style: style,
      children: split ? null : changed ?? children,
      recognizer: current.recognizer,
      mouseCursor: current.mouseCursor,
      onEnter: current.onEnter,
      onExit: current.onExit,
      semanticsLabel: current.semanticsLabel,
      semanticsIdentifier: current.semanticsIdentifier,
      locale: current.locale,
      spellOut: current.spellOut,
    );
    if (!split) return edited;
    return TextSpan(style: current.style, locale: current.locale, children: [edited, ...(changed ?? children!)]);
  }

  return value.decorate(rebuild(span) as TextSpan);
}

/// Adds decorative characters to short, nonempty labels.
/// Counts the graphemes of each stretched endpoint independently.
final class PadModifier extends TextModifier {
  /// Adds one space on each side per missing grapheme by default.
  const PadModifier({required this.minCharacters, this.character = ' ', this.start = 1, this.end = 1, super.priority});

  /// Desired threshold in Unicode graphemes.
  final int minCharacters;

  /// One grapheme to repeat, such as an ordinary or thin space.
  final String character;

  /// Repetitions before the label per missing grapheme.
  final int start;

  /// Repetitions after the label per missing grapheme.
  final int end;

  @override
  void apply(ModifierText text) {
    if (minCharacters < 0) throw ArgumentError.value(minCharacters, 'minCharacters');
    if (start < 0) throw ArgumentError.value(start, 'start');
    if (end < 0) throw ArgumentError.value(end, 'end');
    if (character.characters.length != 1) throw ArgumentError.value(character, 'character', 'Expected one grapheme.');
    if (minCharacters == 0) return;
    final value = text.text;
    if (value.isEmpty) return;
    final missing = minCharacters - value.characters.length;
    if (missing > 0) text.surround(start: character * (start * missing), end: character * (end * missing));
  }

  @override
  bool operator ==(Object other) =>
      other is PadModifier &&
      minCharacters == other.minCharacters &&
      character == other.character &&
      start == other.start &&
      end == other.end &&
      priority == other.priority;

  @override
  int get hashCode => Object.hash(minCharacters, character, start, end, priority);
}

/// Converts editable text runs to uppercase.
final class UppercaseModifier extends TextModifier {
  /// Uses Dart's locale-independent uppercase conversion.
  const UppercaseModifier({super.priority});

  @override
  void apply(ModifierText text) => text.mapText((value) => value.toUpperCase());

  @override
  bool operator ==(Object other) => other is UppercaseModifier && priority == other.priority;

  @override
  int get hashCode => Object.hash(runtimeType, priority);
}

/// Converts editable text runs to lowercase.
final class LowercaseModifier extends TextModifier {
  /// Uses Dart's locale-independent lowercase conversion.
  const LowercaseModifier({super.priority});

  @override
  void apply(ModifierText text) => text.mapText((value) => value.toLowerCase());

  @override
  bool operator ==(Object other) => other is LowercaseModifier && priority == other.priority;

  @override
  int get hashCode => Object.hash(runtimeType, priority);
}
