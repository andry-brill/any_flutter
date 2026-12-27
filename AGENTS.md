# Any Flutter contributor guide

## Repository and SDK

Work from the repository root. Follow this guide and the closest package's
`AGENTS.md`. Libraries under `packages/` are independently released. Layout
depends on Layout Engine. Borders, Compact Format, Sparklines, Text, Timeago
and Treemap have independent public APIs. The seven Flutter examples and
Sparklines site are private apps. The engine has a standalone Dart example.

- Use the Flutter release in `.fvmrc` via FVM. Run `fvm install` and
  `fvm dart pub get --enforce-lockfile` in the root after checkout.
- The private root package owns tools only. Resolve each library and app in its
  own directory. Retain existing minimum SDKs unless a compatibility change
  is explicitly intended, tested and documented. Never add Flutter to the engine.
  Derive minimum consumer jobs from library manifests, using Dart for the
  engine and Flutter for the other libraries. Keep these jobs independent
  of the development pin.
- Keep separate resolutions while published SDK floors preclude Pub workspaces.
  Commit the root and application lockfiles. Ignore library lockfiles. Refresh
  committed locks deliberately with the pinned SDK and review the differences.
- Use hosted constraints between libraries and `path: ..` from an app to its
  parent. Layout and its example have checked-in engine overrides for local
  development. Keep every other temporary override untracked. Validate a clean
  hosted resolution before releasing Layout. Release the engine first.

## Package conventions

- Keep `lib/<name>.dart`, `test/`, a useful `example/`, `LICENSE`,
  `CHANGELOG.md`, `README.md`, `pubspec.yaml`, `analysis_options.yaml`,
  `.pubignore` and `screenshots/overview.png`. Add `benchmark/`, `tool/` or
  guides when useful. Place new implementation details under `lib/src/`.
- Preserve supported imports and behavior. Avoid dependencies for presentation
  in runtime libraries. Import only public entry points from sibling packages.
  Keep all notices for third-party code, fonts and fixtures.
- Keep libraries and examples platform independent. Prefer shared SDK APIs
  and base rendering fallbacks on the operation's result or failure. Use the
  same assertions on every renderer that runs a shared test.
- Order manifest fields as name, description, version, homepage, repository,
  issue tracker, topics, screenshots, environment, dependencies, development
  dependencies and Flutter assets. Point the repository at the package directory
  on main and issues at the shared tracker. Name apps `<name>_example` and
  `<name>_site` and set `publish_to: none`. Use the pinned development
  SDK as the minimum for private apps, including the screenshot renderer.
- Inherit root analysis options using `package:lints/core.yaml` and declare
  `lints` directly. Use the pinned Dart formatter with 120 columns and automatic
  commas where the language version supports them. Format explicit edited Dart
  files with `fvm dart format`. Leave generated Taffy fixtures to their importer.
  Do not mask analyzer findings with broad suppressions.

## Documentation and demos

- Start each README with the package name, relevant badges, one concise
  introductory paragraph, a descriptive overview image, related packages and
  navigation. Include installation, a working quick start, the example,
  feature guidance and the Community License. Link advanced topics, migrations
  and benchmarks when relevant. Use checkout instructions for unpublished
  packages. Check package links in GitHub and pub.dev contexts.
- Keep catalogue descriptions in package introductions. Run
  `fvm dart run tool/update_readme.dart` after changing them or the catalogue.
  Use relative paths in the root gallery. Do not hand-edit generated sections.
  List each package once in `tool/src/catalogue.dart`. Update `sourceOnly`
  and package badges together after a first publication. Keep the first Dart
  block under Quick start self-contained and import the public entry point.
  CI compiles it in a fresh project at the minimum SDK.
- Share example colors, readable typography, spacing and surfaces. Change
  the palette in `tool/palette.dart`, run `fvm dart run tool/palette.dart`
  and commit the generated copies with the apps. Keep
  meaningful chart and accessibility colors. Use deterministic data, fixed
  locale, clock, text scale and viewport for documentation. Retain the original
  Treemap fixture and use default Spending for its overview. Bundle fonts
  with their licenses where needed.
- Regenerate documentation images from actual demos or calculated engine
  geometry. Inspect every changed image at full size and at catalogue size.
  Keep images small, use descriptive pubspec captions, and keep regression
  goldens separate. Follow the [capture workflow](doc/development.md#package-overviews)
  on the pinned Windows SDK. Never automatically accept golden failures.

## Validation and release

- Run local development checks directly in the working repository. Never create
  temporary Git repositories, clones, worktrees or commits for validation.
  Preserve working-tree changes, staged files and committed lockfiles. When
  dependency resolution, consumer tests or cross-platform execution need
  isolation, use disposable non-Git directories or containers. Clean them up
  automatically on success and failure. Never suppress validation warnings
  to obtain a passing result.
- Run `fvm dart run tool/check.dart` from the root. Check affected packages
  and all dependents. Include Layout when the engine changes. Update tests
  alongside behavior and cover demo interaction in the app's own tests.
  Stage new files for the tracked-file checks. Keep workflows under
  `.github/workflows/` and the package matrix in `tool/src/repository.dart`.
  Use `fvm dart run tool/check.dart <name>` for one package or `--all` for all.
- Keep compatibility and publication checks separate from development checks.
  Run `fvm dart run tool/check.dart --all --upgrade` for isolated dependency
  upgrades and lower-bound consumers. Use the SDK compatibility workflow for
  the minimum SDKs and latest stable. Run archive validation from a clean
  checkout or in CI. Keep it mandatory for every package in CI and for releases.
- In Flutter libraries run `fvm flutter pub get --no-example`, then
  `fvm flutter analyze --no-pub` and `fvm flutter test --no-pub`. In each app
  resolve with `--enforce-lockfile`, analyze, run its tests and build web
  separately. In the engine use `fvm dart pub get`, `fvm dart analyze`,
  `fvm dart test`, `fvm dart run tool/import_taffy.dart --verify` and
  `fvm dart run --enable-asserts example/main.dart`. The package check runs
  `tool/core_smoke.dart` in JIT and compiled AOT for Layout Engine and Treemap.
- Preserve platform checks, benchmark budgets, core smoke tests and exact
  pixel comparisons. Review golden differences on the pinned Windows runner.
  In plain Dart tests with a Flutter binding, compare encoded PNG bytes so
  asynchronous image matcher failures reach the test runner.
- Run `fvm dart run tool/check_web.dart <name>` on Linux for each affected
  Flutter library, including Layout when the engine changes. Exercise the
  library, example and any site on both CanvasKit and Skwasm in debug and
  release modes. Use `fvm dart run tool/check_web.dart --all` for the full
  browser matrix. Keep tests and product code platform independent. Keep SDK
  setup in the runner.
  New `*_test.dart` files run in Chrome by default. Separate filesystem,
  isolate and reference golden checks into dedicated native suites listed in
  `tool/src/repository.dart`. Retain them in the full native runs. List tests
  that load real app assets in `assetSuites`. Preserve assertions and tolerances.
- Put release regressions in each Flutter library's `test/release.dart`
  (`checkLibrary`) and every app's `test/release.dart` (`checkApp`). Check
  observable results after the app's real startup and an interaction. Use
  explicit failures that survive compilation. Keep debug assertions, native
  goldens and all existing test cases. Share deterministic checks across modes
  where possible. Follow the [browser guide](doc/development.md#canvaskit-and-skwasm-in-chrome).
- Validate documentation, consumer resolution and package contents before release.
- Summarize passed tests in a table with one row per target (Native, CanvasKit,
  Skwasm and any others). State which suites the totals cover. Use the test
  runner's results and count each test once per target, including golden tests.
  Exclude retries, individual assertions and pixel comparisons from the totals.
  Call out failures, skips and any required targets that did not run. Report
  standalone release regressions as pass or fail for each renderer, separate
  from the debug test totals. Omit internal counts.
- Use independent semantic versions and newest-first changelogs with
  `## Unreleased` for pending changes. Use hyphen bullets, group substantial
  changes by purpose and document SDK increases, breaking changes and migration
  steps. Preserve previous releases. Match version headings to the manifest.
- Keep runnable samples, declared images, assets and notices in the archive.
  Exclude tests, benchmark data, build output, developer tools, local settings,
  locks, overrides and the separate site. Inspect `pub publish --dry-run`
  output using the package's SDK. Fix unexpected files, warnings and links.
  Recheck archives from a clean checkout with `fvm dart run tool/check.dart --archives`.
- Never bump a version, tag, publish or push without explicit authorization.
  Use `<package>-v<version>` for authorized release tags. Keep workflows
  read-only with respect to releases.
