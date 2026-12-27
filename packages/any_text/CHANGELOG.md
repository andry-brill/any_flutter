# Changelog

## 1.0.0

- Resolve context-dependent labels with `TextSource` and `TextSource.builder` in primary, compact and stretched content.
- Render plain text, rich spans and stretched pairs with ordered compact alternatives. Each endpoint can be plain or rich with its own style and modifiers.
- Fit single-line text with grapheme-safe start and middle ellipsis, including styled runs.
- Support native multiline layout, text scaling, accessible labels and whitespace normalization.
- Order modifiers by descending `priority` using `ModifierPriority` constants or custom integers. Equal priorities preserve declaration order. Casing and padding modifiers accept an optional `priority`.
- Run each label's modifier list once, independently for each stretched endpoint. Edit text and styles at any priority while preserving embedded widgets, protected glyphs and silent padding.
- Use `WhitespaceModifier.collapse` or `WhitespaceModifier.preserve` for spacing. This replaces the widget's `normalizeSingleLine` option and `SingleLineNormalizer`.
