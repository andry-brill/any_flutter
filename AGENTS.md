# Any Flutter contributor guide

Work from the root by default. Keep shared rules here and package-specific guidance in API docs, READMEs and tests.

[Commands](#commands) · [Web tests](#web-tests) · [Screenshots](#screenshot-generation) · [Release checklist](#release-checklist)

## Repository and SDK

Use FVM with [`.fvmrc`](.fvmrc). After checkout, run `fvm install` and `fvm flutter pub get --enforce-lockfile`
once at the repository root. Inspect membership with `fvm dart pub workspace list`.

- The private [workspace root](pubspec.yaml) owns shared tools. Set `resolution: workspace` in every library,
  example app, site and `tool/screenshots`. Keep new members covered by the workspace paths.
- Libraries use Dart `>=3.13.7 <4.0.0`. Flutter libraries also require Flutter `>=3.47.9`.
  Keep `any_layout_engine` pure Dart. Raise minimums deliberately, test consumers and update
  [metadata checks](tool/src/metadata.dart), documentation and changelogs together.
- Root tools and private apps require the pinned Dart 3.14.3. Apps and screenshot tooling also require
  the pinned Flutter 3.50.3. Keep the library minimums independent of the development pin.
- Track only the [root lockfile](pubspec.lock). For deliberate dependency changes, run
  `fvm flutter pub get` from the root and review the shared resolution. Never commit overrides or nested locks.

## Package conventions

- Follow the [required layout](tool/src/metadata.dart). Keep helpers private in `lib/src/` and examples runnable.
- Order pubspec fields as name, description, version, homepage, repository, issue tracker, topics, screenshots,
  resolution, environment, dependencies, dev dependencies and Flutter assets. Link the package directory on main
  and the shared tracker.
- Name apps `<name>_example` or `<name>_site` and set `publish_to: none`.
- Declare `lints` directly and inherit [root settings](analysis_options.yaml) using `package:lints/core.yaml`. Never
  mask findings with broad suppressions. Pass edited files explicitly to `fvm dart format` (120 columns, automatic
  commas where supported). Regenerate fixtures through importers, preserving line endings.

## Architecture and dependencies

- Preserve supported imports and behavior. Use hosted constraints and only public entry points between libraries.
  Pub resolves matching workspace libraries locally. Apps reference parents via `path: ..`.
  An external source consumer of `any_layout` still needs a local engine override until the engine is published.
- Prefer SDK APIs. Keep pure Dart libraries independent of Flutter. Add runtime dependencies only for library
  functionality. Retain third-party notices for code, fonts and fixtures.
- Keep libraries and demos platform independent. Base rendering fallbacks on operation results or failures.
  Match dry and actual layout under identical constraints. Release owned resources on replacement and disposal.

## Documentation

- Start READMEs with name, badges, concise introduction, descriptive overview image, related packages and navigation.
- Include installation, Quick start, example, feature guidance and Community License. Link relevant guides, migrations
  and benchmarks. Document checkout for unpublished packages. Check links on GitHub and pub.dev.
- The first Quick start Dart block must import the public entry point and compile standalone on the minimum SDK.
- List each package once in the [catalogue](tool/src/catalogue.dart). After editing introductions, captions or entries,
  run `fvm dart run tool/update_readme.dart`. Keep gallery paths relative. Never hand-edit generated sections.

### Examples and visual consistency

- After the root setup, run `fvm flutter run --no-pub -d chrome` from an app directory.
- Prefer extending demos. Use realistic, deterministic data, stable keys, focused controls and shared settings and checks.
  Align example READMEs with the API and distinguish interactive features from reference material.
- Share readable typography, spacing and surfaces. Preserve meaningful chart colors and accessible contrast.
  Bundle fonts with licenses.
- After [palette](tool/palette.dart) edits, run `fvm dart run tool/palette.dart` and commit generated copies.

### Screenshot generation

Keep pure Dart examples and their overviews independent of Flutter. From the root, run
`fvm dart run tool/console_overview.dart` to check the [console output](tool/console_overview.dart) against the PNG.
Add `--update` after reviewing the preview.

For Flutter overviews, use the pinned SDK on Windows in `tool/screenshots`. For verification only, omit the update command.

```sh
fvm flutter test --no-pub --dart-define=UPDATE_OVERVIEWS=true
fvm flutter test --no-pub
```

- [Render](tool/screenshots/test/overview_test.dart) real demos or calculated geometry with bundled fonts and fixed
  data, locale, clock, text scale and viewport.
- Omit package titles and descriptions from overviews. Use light cards on a slightly darker background with
  consistent corner radii, padding and gaps.
- Review `build/previews/` and changed PNGs at full and gallery sizes. Check alignment, labels, contrast and narrow
  layouts. Keep images small and match descriptive README and pubspec captions.
- Test reused goldens independently. Never change fixtures just to refresh documentation.

## Validation

Validate working files directly. Preserve staged and unstaged changes and the workspace lockfile. Never create temporary
Git repositories, clones, worktrees or commits for validation. For isolation use disposable non-Git directories or
containers with automatic cleanup even on failure. Never suppress warnings to pass checks.

### Commands

Stage new files for tracked-file checks. Validate the repository, affected packages and all dependents, including
Flutter consumers' web tests. Separate development, compatibility and publication checks.

| Scope | Run from the root |
| --- | --- |
| Repository | `fvm dart run tool/check.dart` |
| Library and apps | `fvm dart run tool/check.dart <name>` |
| All packages | `fvm dart run tool/check.dart --all` |
| Browser matrix | `fvm dart run tool/check_web.dart --all` |
| Dependency bounds | `fvm dart run tool/check.dart --all --upgrade` |
| Archives, clean checkout | `fvm dart run tool/check.dart --archives` |

For one package, replace `--all` with its name or put the name before `--archives`.

### Test coverage

- Cover changes with focused tests. Test public contracts and errors in libraries and user interactions in apps.
  Include resizing, replacement and disposal where relevant.
- Preserve semantic labels even for shortened content. Check keyboard access, text scaling, RTL, locale, theme
  and reduced motion for affected UI.

### Native tests

- Use the [package runner](tool/check.dart) for separate analysis and tests, web builds and standalone examples
  with assertions. Preserve fixture checks, JIT and AOT smoke tests and benchmark budgets in `benchmark/performance.md`.
- Preserve platform checks and exact pixel comparisons. Never automatically accept goldens. Review differences on
  Windows with the pinned SDK before updating baselines. In plain Dart tests with Flutter bindings, compare encoded PNG
  bytes so failures propagate.

### Web tests

On Linux, test affected Flutter libraries and apps on CanvasKit and Skwasm in debug and release.
Select modes with `--debug` or `--release`. Override `google-chrome` with `CHROME_EXECUTABLE`.

The [runner](tool/check_web.dart) uses the root resolution and builds each app with `--no-pub`.
Keep web test setup in the runner. Verify engine and entrypoint. Use a fresh browser per renderer
and page per file. Fail on fallback, browser errors, missing results, failures, skips or a three-minute suite timeout.

#### Debug tests

Discover `*_test.dart` recursively. Keep identical assertions and tolerances across renderers. In
[repository.dart](tool/src/repository.dart), register suites loading bundled fonts or source assets in `assetSuites`.
List dedicated filesystem, isolate and reference golden suites in `nativeSuites` and run them natively.

#### Release regressions

Every Flutter library and app needs [release checks](tool/src/web_release.dart) in `test/release.dart`. Share
deterministic checks across modes. Preserve tests, assertions and goldens. Throw on release mismatches.

Run `checkLibrary()` before example startup. After the real app's first frame, `checkApp(elements, tap)` must
use normal hit testing, await completion and verify an observable change.

For manual checks, run `fvm flutter run -d chrome --release -t ../test/<file>.dart` from the example.
Close it before repeating with `--wasm`. Verify renderers with the runner.

### Dependency compatibility

- Run `--upgrade` analysis, tests and builds in a disposable workspace containing the selected library, its
  apps and required local packages. Keep the checkout's resolution intact. Run downgraded consumers outside
  that workspace. Save golden differences in `build/validation-failures/`.
- Test each manifest's minimum Dart or Flutter SDK without root or library dev dependencies. To reproduce locally
  after root resolution, copy only [`tool/consumer.dart`](tool/consumer.dart) outside the checkout. From the root,
  run that disposable copy with the minimum SDK's Dart executable and package name.

### Test reporting

Use one table row per target (Native, CanvasKit, Skwasm and others). Name the suites. Count each passing test once per
target from runner results, including goldens. Exclude retries, assertions and pixels. Report release regressions
separately as pass/fail per renderer without counts. Flag failures, skips and missing targets.

### CI workflows

Keep workflows in `.github/workflows/` and the matrix in [repository.dart](tool/src/repository.dart). Preserve
[CI](.github/workflows/ci.yml) coverage, separate browser jobs per mode, mandatory archive and Git diff checks per
package and [minimum and latest stable SDK checks](.github/workflows/compatibility.yml). Keep
[release checks](.github/workflows/release-check.yml) read-only without publishing credentials or steps.
Resolve the full workspace with Flutter in development jobs, including the engine job. Keep the minimum
engine consumer on standalone Dart.

## Versioning and changelogs

Use independent semantic versions. Keep newest-first changelogs with `## Unreleased` and hyphen bullets grouped by
purpose. Document SDK increases, breaking changes and migration steps. Retain previous releases and match the latest
release heading to the manifest.

### Release checklist

Never bump versions, tag, publish or push without explicit authorization. Tag releases `<package>-v<version>`.

1. Verify API, SDK ranges, dependencies, demo, screenshots, README, migrations, changelog and version availability
   on pub.dev.
2. From a clean checkout, verify the package and dependents, [native](#native-tests) and [web](#web-tests) results,
   consumer resolution and generated `doc/api/`.
3. Release dependencies first. Verify a fresh consumer with hosted dependencies. For `any_layout`, repeat tests
   and archive checks outside the development workspace so Pub must use the published engine.
4. Run `--archives` for all packages and `fvm dart run tool/check.dart <name> --release`. With pending changes, leave
   clean-checkout verification to CI.
5. Inspect the package SDK's `pub publish --dry-run` output and compressed size. Keep runnable samples, licenses,
   notices, images and assets. Exclude tests, benchmarks, builds, tools, settings, locks, overrides and sites. Fix
   warnings, unexpected files and broken links. Verify sources, badges and screenshots on public main.
6. After release, verify the hosted example, screenshots, license and installation. On first publication update
   `sourceOnly` and badges together.
