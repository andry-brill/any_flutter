# Changelog

## Unreleased

## 1.2.0

### Layout

- Added `softWrap` to `Text` and `TextLayout` to control automatic line breaks
  independently of line limits and whitespace handling. Omit it to keep the
  inherited setting, or use `softWrap: false` with `TextOverflow.clip` to clip
  each line at the available width.

## 1.1.0

### Selection

- Select, highlight and copy start and middle ellipses and stretched pairs
  alongside neighboring text in a Flutter `SelectionArea`. Only the displayed
  alternative participates. Full accessibility labels remain available.
- Copy the visible characters after modifiers, including the three periods
  of a custom ellipsis. A stretched gap copies as two spaces.

### Canvas

- Added `TextLayout` to measure and paint plain labels, rich spans and stretched
  pairs. Reuse prepared text across constraints and paints, inspect the chosen
  alternative and baseline, and dispose the layout when finished.

### Packaging

- Included the package's analysis options so the published sources use the
  same formatting settings as the workspace.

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
