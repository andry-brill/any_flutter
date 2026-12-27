# Development and releases

Install FVM and run these commands from the repository root.

```sh
fvm install
fvm dart pub get --enforce-lockfile
fvm dart run tool/check.dart
fvm dart run tool/check.dart any_text
```

The first check covers the repository. The second checks one library and
its apps. Replace the name with `--all` for the full matrix. Include
`any_layout` whenever you change `any_layout_engine`. Use the pinned Windows
environment for pixel-exact goldens. CI also tests Text in Chrome on Linux.

The repository check validates the files in the Git index. Stage new sources,
images and app locks before running it. To refresh the gallery, edit each
package's introduction and image caption, then run
`fvm dart run tool/update_readme.dart`. The group order and list of
source-only packages live in [catalogue.dart](../tool/src/catalogue.dart).
The first Dart block under Quick start is compiled in a temporary consumer.

Run the Text browser suites on Linux with `fvm flutter test --no-pub --platform chrome`
in each of the two owners. The Windows test server in Flutter 3.47.9 can
return HTTP 404 for the local CanvasKit module during startup. Browser tests
load Ahem from the Flutter test server to match native font measurements.

## Working on a demo

From `packages/<name>/example` or `packages/any_sparklines/site`, run
`fvm flutter pub get --enforce-lockfile` and `fvm flutter run -d chrome`.
To change dependencies, resolve without the lockfile check and review the
new app lock. For the standalone engine example use
`fvm dart run --enable-asserts example/main.dart` from the engine directory.

Run `fvm flutter analyze --no-pub` and `fvm flutter test --no-pub` in the
library and app after resolving each independently. Rebuild the app with
`fvm flutter build web --no-pub`. The engine uses `dart analyze`, `dart test`
and `dart run tool/import_taffy.dart --verify`. Keep fixture line endings
and the third-party notices intact.

## Package overviews

Edit the shared color values in `tool/palette.dart` and run
`fvm dart run tool/palette.dart` from the root. The generated files keep each
app runnable outside the repository. Leave chart data colors, deliberate
contrast examples and visual regression fixtures intact.

Use Windows with the pinned SDK. In `tool/screenshots`, run

```sh
fvm flutter pub get --enforce-lockfile
fvm flutter test --no-pub --dart-define=UPDATE_OVERVIEWS=true
fvm flutter test --no-pub
```

The first test command writes the eight package overviews. The second
compares fresh renders with the files on disk and saves differences in
`build/previews/`. Review changed PNGs at full size and in the root gallery.
Check labels, alignment, contrast and small widths. Match the first image
caption in each README with its pubspec description.

The renderer uses the apps' bundled fonts, fixed viewports and sample data.
The engine diagram uses calculated track positions. Treemap uses the reviewed
Spending golden, verified independently by its example tests. Do not update
that fixture just to refresh documentation.

## CI checks

- [CI](../.github/workflows/ci.yml) discovers every library under `packages/`.
  It checks source formatting, analysis, tests, API documentation, apps,
  fresh consumers and publication archives. Treemap also runs the core in
  JIT and native AOT modes and verifies its layout budgets. Download golden
  failure images from the job and review them before changing a baseline.
- [SDK compatibility](../.github/workflows/compatibility.yml) runs weekly
  and on demand. Minimum-SDK jobs compile a fresh consumer without the
  library's development dependencies. Stable jobs upgrade dependencies and
  exercise lower-bound consumer resolution. Use a disposable checkout for
  local `--upgrade` runs because they rewrite application locks.
- [Release check](../.github/workflows/release-check.yml) runs on manual
  selection or a package version tag. It checks the proposed version against
  pub.dev. It has no publishing credentials or publishing step.

## Release checklist

1. Confirm the API, supported SDK ranges, dependency constraints, example,
   screenshots, README and migration guidance. Confirm the version has a
   matching changelog heading and that it has not been published.
2. Check the package and its dependents from a clean checkout. Inspect generated
   API documentation under the package's `doc/api/`. Confirm Windows and Chrome
   checks for Text and the [performance policy](../packages/any_treemap/benchmark/performance.md)
   for Treemap. Review UI changes before accepting golden updates.
3. After resolving dependencies, recheck all eight package archives with
   `fvm dart run tool/check.dart --archives` from a clean working tree.
   Run `fvm dart run tool/check.dart <package> --release` with the package
   name substituted. Inspect the dry-run file list, license notices, assets
   and compressed size. Verify sources, badges and screenshots on the public
   main branch before releasing.
4. For Layout, first make the matching engine available on pub.dev. A hosted
   consumer and a separate clean copy without the development overrides
   must pass. A local path resolution proves only local integration.
5. Obtain explicit authorization for any version change, tag, push or publication.
   Release packages independently. After an authorized release, verify the
   hosted example, screenshot, links and installation instructions and update
   the catalogue's source-only status where applicable.
