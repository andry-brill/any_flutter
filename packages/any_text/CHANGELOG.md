# Changelog

## Unreleased

## 1.0.0

### Adaptive text

- Added `Text` and `TextContent` for plain text, rich spans and stretched pairs
  with ordered compact alternatives. Each endpoint can have its own content,
  style and modifiers.
- Added `TextSource` and `TextSource.builder` for context-dependent labels
  in primary, compact and stretched content.
- Added grapheme-safe start and middle ellipses for single lines, including
  styled runs. Multiline text supports native layout, text scaling and accessible labels.

### Modifiers

- Apply modifiers once per label and independently to each stretched endpoint.
  Text and style edits preserve embedded widgets, protected glyphs and silent padding.
- Order modifiers by descending `priority` using `ModifierPriority` constants
  or custom integers. Equal priorities preserve declaration order.
- Control spacing with `WhitespaceModifier.collapse` and `WhitespaceModifier.preserve`.
  Casing and padding modifiers accept an optional priority.
