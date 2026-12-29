import 'package:flutter/widgets.dart';

import 'ellipsis.dart';
import 'modifiers.dart';

/// Produces a presentation in the context where the text is displayed.
///
/// Resolve synchronously and read inherited values here. Never retain the
/// context. Each occurrence is resolved during build or layout preparation,
/// before measurement.
abstract interface class TextSource {
  /// Defers a presentation to a callback in the consuming widget's context.
  const factory TextSource.builder(TextContent Function(BuildContext context) builder) = _BuilderSource;

  /// Returns this occurrence's presentation for the current build.
  TextContent resolve(BuildContext context);
}

final class _BuilderSource implements TextSource {
  const _BuilderSource(this.builder);

  final TextContent Function(BuildContext) builder;

  @override
  TextContent resolve(BuildContext context) => builder(context);
}

/// One complete presentation for a widget or canvas layout.
///
/// Give each alternative its own typography or let it inherit the widget's
/// style. A stretched pair competes as a unit, never as two separate labels.
@immutable
sealed class TextContent implements TextSource {
  const TextContent._({this.style, this.ellipsis, this.overflow, this.modifiers, this.requiredModifiers = const []});

  /// An existing presentation is its own source. A stretched presentation's
  /// endpoints are resolved independently when the pair is prepared.
  @override
  TextContent resolve(BuildContext context) => this;

  /// A string, optionally styled independently of the other alternatives.
  const factory TextContent.plain(
    String text, {
    TextStyle? style,
    TextEllipsis? ellipsis,
    TextOverflow? overflow,
    List<TextModifier>? modifiers,
    List<TextModifier> requiredModifiers,
  }) = PlainContent;

  /// A native span tree. Custom truncation supports non-interactive text runs.
  const factory TextContent.rich(
    TextSpan span, {
    TextStyle? style,
    TextEllipsis? ellipsis,
    TextOverflow? overflow,
    List<TextModifier>? modifiers,
    List<TextModifier> requiredModifiers,
  }) = RichContent;

  /// Two independently styled labels that share the available width.
  ///
  /// Each endpoint must resolve to [TextContent.plain] or [TextContent.rich] with
  /// non-interactive text spans. Pairs cannot be nested. The pair controls
  /// truncation, ignoring each endpoint's own [ellipsis] and [overflow].
  const factory TextContent.stretched(
    TextSource start,
    TextSource end, {
    TextStyle? style,
    TextEllipsis? ellipsis,
    List<TextModifier>? modifiers,
    List<TextModifier> requiredModifiers,
  }) = StretchedContent;

  /// Overrides the widget's base typography for this presentation.
  final TextStyle? style;

  /// Overrides the widget's ellipsis placement for this presentation.
  final TextEllipsis? ellipsis;

  /// Overrides native overflow, for example for an icon glyph.
  final TextOverflow? overflow;

  /// Replaces the enclosing widget's or pair's modifier list.
  ///
  /// Null inherits the full list and an empty list disables it.
  /// Each stretched endpoint applies its modifiers independently.
  final List<TextModifier>? modifiers;

  /// Adapter transformations retained alongside those on the enclosing widget
  /// and pair. Clearing [modifiers] leaves these in place.
  final List<TextModifier> requiredModifiers;
}

final class PlainContent extends TextContent {
  final String text;
  const PlainContent(this.text, {super.style, super.ellipsis, super.overflow, super.modifiers, super.requiredModifiers})
    : super._();
}

final class RichContent extends TextContent {
  final TextSpan span;
  const RichContent(this.span, {super.style, super.ellipsis, super.overflow, super.modifiers, super.requiredModifiers})
    : super._();
}

final class StretchedContent extends TextContent {
  final TextSource start, end;
  const StretchedContent(this.start, this.end, {super.style, super.ellipsis, super.modifiers, super.requiredModifiers})
    : super._();
}
