# Any Flutter

[![CI](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/andry-brill/any_flutter/actions/workflows/ci.yml)

Build responsive interfaces, draw charts and custom shapes, and format labels
for small spaces. Each package has its own quick start, example and release history.
The layout engine also runs in pure Dart.

[Charts](#charts) · [Layout](#layout) · [Text and shapes](#text-and-shapes) · [Numbers and time](#numbers-and-time) · [Development](#development)

Select a package name for its guide or an image for the full-size preview.
The [Borders guide](packages/any_borders/README.md) covers the upcoming 4.0.0 API.
See [Borders 3.3.0](https://pub.dev/packages/any_borders/versions/3.3.0) for the published version.

## Charts

| [any_sparklines](packages/any_sparklines/README.md) | [any_treemap](packages/any_treemap/README.md) |
| --- | --- |
| Draw and animate compact line, scatter, bar and pie charts in Flutter with shared coordinate systems and customizable rendering. | Explore hierarchical data in Flutter with eight treemap layouts, drill-down navigation, legends, tooltips and replaceable visual layers. |
| [![Line, area, pie, bar and scatter charts with custom point markers](packages/any_sparklines/screenshots/overview.png)](packages/any_sparklines/screenshots/overview.png) | [![Monthly spending by category, with group totals and each category’s share of $4,020](packages/any_treemap/screenshots/overview.png)](packages/any_treemap/screenshots/overview.png) |
| [pub.dev](https://pub.dev/packages/any_sparklines) · [Example](packages/any_sparklines/example/lib/main.dart) · [Playground](packages/any_sparklines/site/README.md) | [pub.dev](https://pub.dev/packages/any_treemap) · [Example](packages/any_treemap/example/lib/main.dart) |

## Layout

| [any_layout](packages/any_layout/README.md) | [any_layout_engine](packages/any_layout_engine/README.md) |
| --- | --- |
| Build responsive Flutter rows, columns, grids and wraps with adaptive sizing, measured overflow and drag reordering. | Calculate Flexbox, Grid and Wrap geometry in pure Dart using measured content, adaptive sizing and fractional coordinates. |
| [![Shrinkable Flex rows with middle ellipses and compact labels above five named grid areas](packages/any_layout/screenshots/overview.png)](packages/any_layout/screenshots/overview.png) | [![Shrinkable Flex rows in a console with abbreviated labels and icons above a grid with shared borders](packages/any_layout_engine/screenshots/overview.png)](packages/any_layout_engine/screenshots/overview.png) |
| [Install from source](packages/any_layout/README.md#quick-start) · [Example](packages/any_layout/example/lib/main.dart) | [Install from source](packages/any_layout_engine/README.md#quick-start) · [Example](packages/any_layout_engine/example/main.dart) |

## Text and shapes

| [any_text](packages/any_text/README.md) | [any_borders](packages/any_borders/README.md) |
| --- | --- |
| Fit Flutter text to available space with ordered compact alternatives, stretched pairs and rich start or middle ellipses. | Draw custom Flutter shapes with per-side borders, curved edges, dashes, gradients, shadows and clipping. |
| [![One stretched file row at six widths, with a shorter path, compact size and middle ellipsis](packages/any_text/screenshots/overview.png)](packages/any_text/screenshots/overview.png) | [![Mixed corners, gradients, shadows, dashed curves and three custom shapes](packages/any_borders/screenshots/overview.png)](packages/any_borders/screenshots/overview.png) |
| [Install from source](packages/any_text/README.md#quick-start) · [Example](packages/any_text/example/lib/main.dart) | [pub.dev](https://pub.dev/packages/any_borders) · [Example](packages/any_borders/example/lib/main.dart) |

## Numbers and time

| [any_compact_format](packages/any_compact_format/README.md) | [any_timeago](packages/any_timeago/README.md) |
| --- | --- |
| Format compact numbers, scientific notation, file sizes and metric units in Flutter with exact decimal scaling and localized patterns. | Format relative times in 197 locales with custom rounding, calendar labels and synchronized live updates in Flutter. |
| [![Compact numbers, scientific notation and measurement conversions alongside their inputs](packages/any_compact_format/screenshots/overview.png)](packages/any_compact_format/screenshots/overview.png) | [![Relative times in several languages across the long, short, narrow and mini formats](packages/any_timeago/screenshots/overview.png)](packages/any_timeago/screenshots/overview.png) |
| [pub.dev](https://pub.dev/packages/any_compact_format) · [Example](packages/any_compact_format/example/lib/main.dart) | [pub.dev](https://pub.dev/packages/any_timeago) · [Example](packages/any_timeago/example/lib/main.dart) |

## Development

The libraries in this checkout require Dart 3.13.7 or later in the 3.x series.
Flutter libraries also require Flutter 3.47.9 or later. The layout engine works
with Dart alone. Each library is versioned and installed independently. See
its Quick start for installation in your own app.

The [Pub workspace](https://dart.dev/tools/pub/workspaces) shares one
[lockfile](pubspec.lock) across all libraries, demos and tools. Use
[FVM](https://fvm.app/) to install [Flutter 3.50.3](.fvmrc) with Dart 3.14.3.
Run these commands once from the repository root.

```sh
fvm install
fvm flutter pub get --enforce-lockfile
fvm dart pub workspace list
```

In IntelliJ IDEA, open `any_flutter` as one project with the Dart and Flutter
plugins enabled. Set the Flutter SDK path to `.fvm/flutter_sdk` inside the
checkout. Choose the demo's `lib/main.dart` as the run configuration entrypoint.
To run the chart gallery from the terminal, start at the repository root.

```sh
cd packages/any_sparklines/example
fvm flutter run --no-pub -d chrome
```

Read the [contributor guide](AGENTS.md) before changing a package. It covers
[validation](AGENTS.md#commands), [screenshots](AGENTS.md#package-screenshots),
[SDK compatibility](AGENTS.md#dependency-compatibility) and [releases](AGENTS.md#release-checklist).
Include the package name and SDK version when reporting a problem in the
[shared issue tracker](https://github.com/andry-brill/any_flutter/issues).

## License

The [Community License](LICENSE) permits non-commercial use. Commercial use
requires an active paid monthly [GitHub Sponsors subscription](https://github.com/sponsors/andry-brill).
Third-party components and fonts retain their own licenses.
