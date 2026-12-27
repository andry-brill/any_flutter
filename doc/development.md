# Development and releases

Install FVM and run these commands from the repository root. The development
pin in [`.fvmrc`](../.fvmrc) selects Flutter 3.50.3 and Dart 3.14.3. The
private tools and demos follow that pin. Each library declares its own
minimum SDK in its pubspec.

```sh
fvm install
fvm dart pub get --enforce-lockfile
fvm dart run tool/check.dart
fvm dart run tool/check.dart any_text
```

The first check covers the repository. The second checks one library and
its apps. Run `fvm dart run tool/check.dart --all` for every package. Include
`any_layout` whenever you change `any_layout_engine`. Use the pinned Windows
environment for pixel-exact goldens. CI also tests every Flutter library,
example and the Sparklines site in Chrome on Linux.

Development checks run directly on working files, including uncommitted
changes. The repository check uses the Git index to identify tracked files.
Stage new sources, images and app locks before running it. Never create
temporary Git repositories, clones, worktrees or commits for validation.
Use a disposable non-Git directory or container when a check needs isolation
and clean it up even if the check fails.

To refresh the gallery, edit each package's introduction and image caption,
then run
`fvm dart run tool/update_readme.dart`. The group order and list of
source-only packages live in [catalogue.dart](../tool/src/catalogue.dart).
The first Dart block under Quick start is compiled in a temporary consumer.

### Dependency compatibility

Run `fvm dart run tool/check.dart --all --upgrade` or substitute a package
name for `--all`. The runner copies current package sources and app locks
into a temporary directory, upgrades dependencies there and runs analysis,
tests, app builds and a consumer with downgraded dependencies. Layout uses
the local engine in this check. The runner removes the directory on success
or failure and saves any golden differences in `build/validation-failures/`.
The original lockfiles and dependency resolutions stay in place.

The [SDK compatibility workflow](../.github/workflows/compatibility.yml)
runs these checks on stable and compiles consumers at each package's
minimum SDK. Each minimum job starts without the root's development
dependencies. To reproduce it locally after resolving the root, copy just
`tool/consumer.dart` to a disposable directory outside the checkout. From
the repository root, run the copy with the minimum SDK's Dart executable
and the package name. This keeps the root's newer language version out of
the consumer run.

### Publication archives

Use `fvm dart run tool/check.dart --archives` from a clean checkout to
validate every package, or `fvm dart run tool/check.dart any_text --archives`
for one package. This runs `pub publish --dry-run` with the package's SDK
and checks required and excluded files. With pending changes, leave the
clean-checkout verification to CI. A preview from plain source files
cannot verify Git state. Never ignore Pub warnings to make a check pass.

### CanvasKit and Skwasm in Chrome

Run the same checks as the Linux web jobs from the repository root. The
runner uses `google-chrome` by default. Set `CHROME_EXECUTABLE` to use
another Chrome or Chromium installation.

```sh
fvm dart run tool/check_web.dart --all
fvm dart run tool/check_web.dart any_borders
fvm dart run tool/check_web.dart any_text --debug
fvm dart run tool/check_web.dart any_text --release
```

Use `--all` for every Flutter package or substitute a package name.
For changes to the Dart-only Layout Engine, run the browser checks for
`any_layout`. Omit the mode to run both.
CI runs each mode in its own job. Both build JavaScript and WebAssembly
together and execute each build on both renderers. The example hosts the
library and its own tests. The Sparklines site uses its own build and lockfile.

Each renderer gets a fresh headless browser. Each test file gets a new
document so bindings, timers, fonts and global state cannot leak between
suites. The runner serves the build on loopback and verifies the requested
engine and entrypoint. A fallback, browser error, missing result, failed or
skipped test, or a three-minute timeout for a file fails the job.

#### Debug tests

The runner discovers `*_test.dart` recursively. Use the same assertions on
all targets. The default harness loads the SDK's `FlutterTest` font. Register
suites that need real bundled fonts or source assets in `assetSuites` in
[repository.dart](../tool/src/repository.dart). Put filesystem, isolate and
reference golden checks in separate files listed in `nativeSuites` there.
The native jobs still run every test file. The repository check verifies
that every file has an owner and that the lists refer to existing suites.

#### Release regressions

The [release runner](../tool/src/web_release.dart) compiles a temporary
entrypoint with the app's assets, dependencies and normal Flutter binding.
Each example runs its parent library's checks, then starts the real app with
`main()`. Each site starts its own app. The runner waits for a frame and
verifies an interaction. It reports success only after all these steps finish.
Keep these checks in the test directories so the published example and its
regular web build stay independent of the runner.

- In the library's `test/release.dart`, implement `checkLibrary()` returning
  `void` or `Future<void>`. Cover production behavior such as Layout's
  zero-gap fallback or Text's scaled ellipsis. Throw on a mismatch. A Dart
  `assert` is removed in release builds. Reuse helpers from regular tests when
  the expected behavior is shared.
- In each app's `test/release.dart`, implement
  `Future<void> checkApp(List<Element> Function() elements, Future<void> Function(Element) tap)`.
  Use `elements()` to read the current widget tree. `tap` scrolls the target
  into view and sends pointer events through normal hit testing. Check the
  resulting state or layout, waiting for a completion signal if needed.
  See the [Sparklines gallery](../packages/any_sparklines/example/test/release.dart)
  and [site](../packages/any_sparklines/site/test/release.dart).
- Report passed debug tests by renderer. Report release regressions separately
  as pass or fail. Keep the same expectations across renderers.

To inspect Borders in a visible browser, run these commands from
`packages/any_borders/example`. Close the first run before starting the second.
Use the CI command above to verify which renderer loaded.

```sh
fvm flutter pub get --enforce-lockfile
fvm flutter run -d chrome --release -t ../test/browser_fill_main.dart
fvm flutter run -d chrome --release --wasm -t ../test/browser_fill_main.dart
```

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
  and fresh consumers. Each package job separately runs
  `dart run tool/check.dart <name> --archives` and checks for tracked changes.
  Layout Engine and Treemap also run `tool/core_smoke.dart` in JIT and
  native AOT modes. Treemap verifies its layout budgets. Download golden
  failure images from the job and review them before changing a baseline.
- [SDK compatibility](../.github/workflows/compatibility.yml) runs weekly
  and on demand. Minimum-SDK jobs compile a fresh consumer without the
  library's development dependencies, using its declared minimum Flutter
  release or the minimum Dart release for Layout Engine. Stable jobs upgrade
  dependencies and exercise lower-bound consumer resolution.
- [Release check](../.github/workflows/release-check.yml) runs on manual
  selection or a package version tag. It checks the proposed version against
  pub.dev. It has no publishing credentials or publishing step.

## Release checklist

1. Confirm the API, supported SDK ranges, dependency constraints, example,
   screenshots, README and migration guidance. Confirm the version has a
   matching changelog heading and that it has not been published.
2. Check the package and its dependents from a clean checkout. Inspect generated
   API documentation under the package's `doc/api/`. Confirm native and
   [Chrome checks](#canvaskit-and-skwasm-in-chrome) for affected Flutter
   packages and the [performance policy](../packages/any_treemap/benchmark/performance.md)
   for Treemap. Review UI changes before accepting golden updates.
3. After resolving dependencies, recheck all eight package archives with
   `fvm dart run tool/check.dart --archives` from a clean working tree.
   Run `fvm dart run tool/check.dart <package> --release` with the package
   name substituted. This includes the package archive and release-specific
   checks. Inspect the dry-run file list, license notices, assets
   and compressed size. Verify sources, badges and screenshots on the public
   main branch before releasing.
4. For Layout, first make the matching engine available on pub.dev. A hosted
   consumer and a separate clean copy without the development overrides
   must pass. A local path resolution proves only local integration.
5. Obtain explicit authorization for any version change, tag, push or publication.
   Release packages independently. After an authorized release, verify the
   hosted example, screenshot, links and installation instructions and update
   the catalogue's source-only status where applicable.
