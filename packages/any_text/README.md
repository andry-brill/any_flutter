# any_text

[![pub package](https://img.shields.io/pub/v/any_text.svg)](https://pub.dev/packages/any_text) [![CI](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml)

Give Flutter several ways to display the same information. As a file row narrows, it can drop folders from the path, abbreviate the size and finally shorten the filename in the middle. Use the same presentations in selectable widgets and on a canvas.

**Beyond [`Text`](https://api.flutter.dev/flutter/widgets/Text-class.html)** · `Start & middle ellipsis` · `Compact alternatives` · `Stretched pairs` · `Text modifiers` · `Canvas layout`

![One stretched file row at six widths, with a shorter path, compact size and middle ellipsis](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_text/screenshots/overview.png)

**Any packages** · [any_borders](https://pub.dev/packages/any_borders) · [any_compact_format](https://pub.dev/packages/any_compact_format) · [any_layout](https://pub.dev/packages/any_layout) · [any_sparklines](https://pub.dev/packages/any_sparklines) · [any_text](https://pub.dev/packages/any_text) · [any_timeago](https://pub.dev/packages/any_timeago) · [any_treemap](https://pub.dev/packages/any_treemap)

**License** · [Full terms](https://pub.dev/packages/any_text/license) · Free for non-commercial use. For commercial use, please become a [sponsor](https://github.com/sponsors/andry-brill).

[Quick start](#quick-start) · [Example](#example) · [Choose a presentation](#choose-a-presentation) · [Selection](#selection) · [Canvas layout](#canvas-layout)

## Quick start

This version of `any_text` requires Flutter 3.47.9 or later and Dart `>=3.13.7 <4.0.0`.

Run this command in your Flutter application.

```sh
flutter pub add any_text
```

Import `any_text` as `text` to use `text.Text` alongside Flutter's `Text` in the same file.

```dart
import 'package:any_text/any_text.dart' as text;
import 'package:flutter/material.dart';

const progress = text.Text(
  text.TextContent.stretched(
    text.TextContent.plain('Completed tasks'),
    text.TextContent.rich(TextSpan(text: '128 of 150', style: TextStyle(fontWeight: FontWeight.bold))),
  ),
  compacts: [
    text.TextContent.stretched(text.TextContent.plain('Done'), text.TextContent.plain('128/150')),
    text.TextContent.plain('85%'),
  ],
);
```

## Example

Change the width, text scale and reading direction. As you narrow the samples, the paragraph wraps and the train details stay on two lines. Drag across the text to copy a selection. The last two samples combine uppercase and padding modifiers and paint three calendar cells with one custom painter.

![Start, middle and end ellipsis on the same filename, styled spans, combined modifiers and multiline text](https://raw.githubusercontent.com/andry-brill/any_flutter/main/packages/any_text/screenshots/overview_2.png)

From the repository root, run the [example](https://github.com/andry-brill/any_flutter/blob/main/packages/any_text/example/lib/main.dart) with the following commands.

```sh
fvm install
fvm flutter pub get --enforce-lockfile
cd packages/any_text/example
fvm flutter run --no-pub -d chrome
```

## Choose a presentation

The primary label, each entry in `compacts` and both stretched endpoints accept a `TextSource`. Every `TextContent` is already a source and returns itself when resolved.

| Content | Use |
| --- | --- |
| `text.TextContent.plain('Title')` | A plain label |
| `text.TextContent.rich(span)` | A Flutter `TextSpan` tree |
| `text.TextContent.stretched(start, end)` | Two sources at opposite edges, each resolving to plain or rich text |

List compact alternatives in order of preference. A stretched pair stays together when the widget chooses which presentation fits. Each endpoint inherits the widget and pair styles, then applies its own style. Nested spans can style individual runs. A stretched pair cannot be an endpoint.

```dart
const title = text.Text(text.TextContent.plain('Title'));

const distance = text.Text(
  text.TextContent.plain('Distance this week was 42.195 km'),
  compacts: [
    text.TextContent.stretched(
      text.TextContent.plain('Distance', modifiers: [text.UppercaseModifier()]),
      text.TextContent.plain('42 km', style: TextStyle(fontWeight: FontWeight.bold)),
    ),
    text.TextContent.rich(TextSpan(text: '42 km', style: TextStyle(fontSize: 12))),
  ],
);
```

### Deferred text

Use `TextSource.builder` to look up translations, format values or choose a presentation in the consuming widget's context. Implement `TextSource` for a reusable value.

```dart
final class CancelLabel implements text.TextSource {
  const CancelLabel();

  @override
  text.TextContent resolve(BuildContext context) {
    return text.TextContent.plain(MaterialLocalizations.of(context).cancelButtonLabel);
  }
}

final actions = text.Text(
  text.TextContent.stretched(
    const CancelLabel(),
    text.TextSource.builder((context) {
      return text.TextContent.plain(MaterialLocalizations.of(context).okButtonLabel);
    }),
  ),
);
```

Read inherited values during synchronous resolution so locale or theme changes update the presentation. Keep sources free of stored contexts and side effects. The example's deferred direction label responds to the RTL switch.

During each build, the widget resolves the primary source and all eligible single-line alternatives, including both endpoints of each pair. Repeated uses of one source resolve separately. Multiline text ignores alternatives. Normalization and modifiers run on the resolved labels before fitting. Measurement, painting and semantics reuse the prepared result.

### Ordered modifiers

```dart
const action = text.Text(
  text.TextContent.plain('Go'),
  modifiers: [
    text.UppercaseModifier(),
    text.PadModifier(minCharacters: 4),
  ],
  compacts: [
    text.TextContent.plain('Go', modifiers: [text.LowercaseModifier()]),
    text.TextContent.plain('G', modifiers: []),
  ],
);
```

The primary label displays `  GO  ` and reads aloud as “GO”. The alternatives display `go` and `G`. Each candidate inherits the widget's list unless it supplies its own. An empty list clears the inherited modifiers. Each modifier sees the preceding result. All modifiers finish before fitting.

`PadModifier(minCharacters: 4, character: '·', start: 2, end: 1)` displays `····Go··` for `Go`. Each missing grapheme adds `start` copies before and `end` copies after the label in logical order. Both counts default to one and the character defaults to an ordinary space. Supply nonnegative counts and one Unicode grapheme. Padding affects measurement, stays silent in semantics and skips empty labels.

Each stretched endpoint inherits the pair's full modifier list, or the widget's list if the pair omits it. `PadModifier` counts each endpoint separately. Set `modifiers` on an endpoint to replace its list or use `modifiers: []` to clear it. This example displays “STATUS” and “·OK·” and announces “STATUS” and “OK”.

```dart
const status = text.Text(
  text.TextContent.stretched(
    text.TextContent.plain('Status'),
    text.TextContent.plain('Ok'),
    modifiers: [
      text.UppercaseModifier(),
      text.PadModifier(minCharacters: 3, character: '·'),
    ],
  ),
);
```

Extend `TextModifier` to add a transformation. The runner gives each label or endpoint a fresh `ModifierText`. Edit it during `apply` and keep the modifier itself immutable.

```dart
final class ReplaceDashes extends text.TextModifier {
  const ReplaceDashes();

  @override
  void apply(text.ModifierText value) {
    value.mapText((run) => run.replaceAll('--', '—'));
  }
}
```

Use `mapText` for individual text runs, `retainGraphemes` to select complete graphemes across styled runs, and `surround` to insert silent decorations. A later `mapText` also sees earlier decorations. Attach a custom modifier directly to the endpoint it should transform.

### Editable runs and priority

Each occurrence of a span has its own `TextRun`. Iterate `value.editableRuns` to edit its `text` or local Flutter `style`. Its `index` counts protected objects in document order. A `WidgetSpan` or `text.ProtectedTextSpan` keeps its original position, glyph and style. Neither appears in `editableRuns`. Silent decorations are separate from the authored runs. Editing a parent’s direct text leaves the child styles, gestures and explicit accessibility labels intact.

```dart
final class HighlightNumbers extends text.TextModifier {
  const HighlightNumbers({super.priority = text.ModifierPriority.styling});

  @override
  void apply(text.ModifierText value) {
    for (final run in value.editableRuns) {
      if (num.tryParse(run.text) != null) {
        run.style = run.style.copyWith(fontWeight: FontWeight.bold);
      }
    }
  }
}
```

Higher `priority` values run first. Ties preserve declaration order, including repeated instances. `TextModifier` defaults to `ModifierPriority.content`. Expose `super.priority` to let callers control ordering. An enum that implements `TextModifier` supplies its own `priority` getter.

| Reference priority | Value | Purpose |
| --- | ---: | --- |
| `ModifierPriority.normalization` | 1000 | Apply the whitespace policy to the resolved source. |
| `ModifierPriority.content` | 0 | Change characters, case, length or padding. |
| `ModifierPriority.typography` | -1000 | Select fonts for the text at this point in the list. |
| `ModifierPriority.styling` | -2000 | Adjust the final styles before measurement. |

`WhitespaceModifier` uses `ModifierPriority.normalization`. `UppercaseModifier`, `LowercaseModifier` and `PadModifier` accept a custom `priority`. For example, `[text.UppercaseModifier(), text.PadModifier(minCharacters: 3, character: 'x', priority: 1)]` pads `Go` before converting it to `XGOX`.

Each label runs its modifier list once. In a stretched pair, the start label completes its list before the end label runs its own. Each modifier sees only its current label. Both text and styles can change at any priority during `apply`. Editing a retained run after execution throws `StateError`.

Priorities control ordering. An earlier modifier never reruns in response to later edits. For example, use `ModifierPriority.typography + 1` when font selection should see your text change. A change at `ModifierPriority.typography - 1` still affects measurement and rendering but keeps the earlier font choice.

Adapters can provide `requiredModifiers` on `Text` and any `TextContent`. These run even when the label clears its inherited list. Within a tie the widget's required modifiers come first, followed by those on the pair, the individual label and finally the effective user list. Whitespace has one effective policy per label.

### Fitting and measurement

Give the widget a finite width, for example with `Expanded` inside a Flutter `Row`. The first presentation whose maximum intrinsic width fits wins. The last one handles overflow when none fit. With unbounded width the primary presentation uses its natural size.

Stretched pairs reserve at least two spaces between endpoints. The first endpoint paints on the left and the second on the right, with each shaped using the text direction. The pair fills all available bounded width, including when abbreviated. Ordinary labels can shrink under loose constraints.

Only the selected alternative paints, receives hits and contributes its full spoken label. Set `semanticsLabel` for one announcement across all alternatives. Maximum intrinsic width comes from the primary presentation. Minimum intrinsic width is the smallest minimum among all candidates. Height and baseline follow the selection at the requested width. Speculative measurement does not alter painted text.

### Ellipsis

```dart
const file = text.Text(
  text.TextContent.rich(TextSpan(children: [
    TextSpan(text: 'Annual report', style: TextStyle(fontWeight: FontWeight.bold)),
    TextSpan(text: ' — supporting material'),
    TextSpan(text: '.pdf', style: TextStyle(color: Colors.teal)),
  ])),
  ellipsis: text.TextEllipsis.middle,
);
```

- Ordinary labels use native end overflow by default. Set `overflow` for a different native policy, such as `TextOverflow.visible`.
- Use `text.TextEllipsis.start` to preserve the suffix or `middle` to retain both ends. Stretched pairs use the pair's `ellipsis`, then the widget's, and default to middle. An endpoint's own `ellipsis` and `overflow` only apply when it is used as a standalone label.
- Custom truncation measures whole grapheme clusters across styled runs. It inserts three periods and prefers the leading side for an odd count in the middle case. If even the periods cannot fit, the visible line is empty.
- Custom truncation and stretched pairs require non-interactive `TextSpan` trees. Use `text.TextContent.rich` with native end overflow for embedded widgets or gesture recognizers. The caller owns any recognizers.

### Lines, spacing and typography

`maxLines` defaults to 1. Set it to a larger positive integer or null for native multiline rendering. Multiline ignores alternatives and preserves authored line breaks. A stretched primary or custom start/middle ellipsis requires a single line.

Use `softWrap` on `text.Text` or `text.TextLayout` to control automatic line breaks. Both inherit `DefaultTextStyle.softWrap` when you omit it. A layout without a context defaults to wrapping. This example keeps each line at its natural width and clips the excess.

```dart
const trip = text.Text(
  text.TextContent.plain('London King’s Cross to Edinburgh Waverley\nPlatform 6 · Departs at 14:35'),
  softWrap: false,
  maxLines: null,
  overflow: TextOverflow.clip,
);
```

Disabling wrapping leaves the line limit and whitespace policy in place. With a finite line limit, ordinary text defaults to `TextOverflow.ellipsis`. Flutter still uses the available width for ellipsis even with `softWrap: false`. Choose `clip`, `fade` or `visible` for horizontal overflow.

Single-line labels default to `text.WhitespaceModifier.collapse`. This collapses adjacent ordinary spaces, CR, LF, U+2028 and U+2029 across runs, preserving tabs, nonbreaking spaces and one space at either edge. Multiline labels default to `text.WhitespaceModifier.preserve`. Use `modifiers: [text.WhitespaceModifier.preserve]` to keep authored spacing on a single line, or choose `collapse` for multiline text. The last explicit whitespace modifier wins, including over an adapter default. An empty list keeps the line-based default.

For non-widget consumers, `text.WhitespaceModifier.collapse.startSequence()` returns a function that accepts successive strings. Pass null at a protected object to start a new sequence. Use a fresh sequence per label.

Use `style`, `textAlign`, `textDirection`, `textScaler` and `locale` to override inherited values. Supply unscaled font sizes. Scaling applies once.

## Selection

Wrap neighboring widgets in one Flutter `SelectionArea` to let a drag cross their boundaries. Flutter provides the selection color, handles, keyboard shortcuts and copy action. Use `SelectionContainer.disabled` to exclude a subtree.

```dart
const files = SelectionArea(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Latest export'),
      text.Text(
        text.TextContent.plain('Reports/December/summary.pdf'),
        ellipsis: text.TextEllipsis.start,
      ),
      text.Text(text.TextContent.stretched(
        text.TextContent.plain('Downloaded'),
        text.TextContent.plain('12 MB'),
      )),
    ],
  ),
);
```

Only the displayed alternative participates. Copy uses the characters after normalization and modifiers, including visible padding. Spoken substitutions and `semanticsLabel` stay separate.

| Presentation | What a selection can copy |
| --- | --- |
| Ordinary text with native overflow | Flutter's paragraph text. Select all includes text hidden by native end overflow. |
| Start or middle ellipsis, or an abbreviated pair | The retained characters and the literal `...`. Each period is selectable. If the line is empty, it contributes nothing. |
| Stretched pair | Either endpoint, part of one, or both. The gap represents two spaces regardless of its width. |

## Canvas layout

`text.TextLayout` prepares a label without building widgets. Measure it before positioning it, then paint it as often as needed. This example centers a chart label beneath two matching plots. If even the shortest date is too wide, it fades at the trailing edge.

```dart
void paintLabels(Canvas canvas, double plotWidth) {
  final label = text.TextLayout(
    const text.TextContent.plain('Wednesday, 16 December'),
    compacts: const [
      text.TextContent.plain('Wed, 16 Dec'),
      text.TextContent.plain('16 Dec'),
    ],
    softWrap: false,
    overflow: TextOverflow.fade,
    style: const TextStyle(fontSize: 14, color: Color(0xff343943)),
  );
  try {
    final size = label.layout(BoxConstraints(maxWidth: plotWidth));
    final x = (plotWidth - size.width) / 2;
    label.paint(canvas, Offset(x, 120));
    label.paint(canvas, Offset(x, 260));
  } finally {
    label.dispose();
  }
}
```

- Use concrete `TextContent` for a standalone layout. Supply the same style, direction, text scaler and locale as the widget. Defaults are an empty `TextStyle`, left-to-right direction, start alignment and no scaling.
- Pass `context` during build or `didChangeDependencies` to inherit those settings and resolve `TextSource.builder` callbacks. The layout resolves each eligible source once and keeps the prepared spans without retaining the context. Use non-interactive spans throughout. Embedded widgets and gesture handlers require an ordinary text widget.
- Read `naturalWidth` for the primary label before fitting. Call `layout()` for unbounded measurement, or pass `BoxConstraints.tightFor(width: cellWidth)` to align text inside a fixed cell. The same rules for rich text, compact alternatives, modifiers, line limits and overflow apply.
- After layout, read `size`, `baseline()`, `didExceedMaxLines` and `plainText` (the selectable text described above). A `selectedIndex` of zero means the primary label won. The first compact has index one.
- Call `layout` again when constraints change. It replaces the current measurement and reuses prepared text. Keep one layout per label across frames, then call `dispose()` on replacement or removal. Recreate it when text, styles, fonts or inherited settings change. For canvas content, provide accessibility labels through the surrounding widget or painter.

---

[Changelog](https://github.com/andry-brill/any_flutter/blob/main/packages/any_text/CHANGELOG.md) · [Source](https://github.com/andry-brill/any_flutter/tree/main/packages/any_text) · [Report an issue](https://github.com/andry-brill/any_flutter/issues) · [Full collection](https://github.com/andry-brill/any_flutter)
