# Any Flutter contributor guide

[Commands](#commands) · [Web tests](#web-tests) · [Screenshots](#package-screenshots) · [Release checklist](#release-checklist)

## Repository and SDK

- Follow [FVM setup](README.md#development) at the private [workspace root](pubspec.yaml). Resolve with Flutter
  even for engine development. Include every library, example app and site with `resolution: workspace`.
- Track only the root [lockfile](pubspec.lock). Never commit overrides or nested locks.
  For dependency changes run `fvm flutter pub get` and review the diff.
- Use [Flutter 3.50.4](.fvmrc) and its bundled Dart 3.14.4 for development. Keep the root Dart minimum and
  the private apps’ Dart and Flutter minimums aligned with this pin. Refresh the lockfile and docs when it changes.
- Libraries require Dart 3.13.7 or later in the 3.x series. Flutter libraries also require Flutter 3.47.9 or later.
  Keep these minimums independent of the development pin. When raising them, test consumers and update
  [checks](tool/src/metadata.dart), docs and changelogs together.

## Development conventions

- Follow the [package layout](tool/src/metadata.dart) and [pubspec example](packages/any_layout/pubspec.yaml)
  for field order and links. Choose up to five distinct topics. Keep helpers in `lib/src/` and examples runnable.
- Preserve public imports and behavior. Use hosted version constraints and public entry points between
  publishable libraries. Pub resolves compatible workspace members to their working sources.
- Name private apps `<name>_example` or `<name>_site` and set `publish_to: none`. Use `path: ..` for the
  parent library and relative paths for sibling libraries so demos always exercise the current code.
- Keep `any_layout_engine` pure Dart. Prefer SDK APIs. Add runtime dependencies only for library functionality.
  Retain third-party notices for code, fonts and fixtures.
- Keep rendering portable. Base fallbacks on operation results or failures. Match dry and actual layout under
  identical constraints. Release owned resources on replacement and disposal.
- Declare `lints` directly. Each publishable library ships its own `analysis_options.yaml` with
  `include: package:lints/core.yaml` and the same `formatter` block as the [workspace](analysis_options.yaml)
  (120 columns, automatic trailing commas). Update all copies together. A relative include outside a package
  cannot resolve on pub.dev. Private examples and sites inherit the workspace file and keep their options out of archives.
- Format edited Dart files explicitly. Regenerate fixtures through importers, preserving line endings.
  Never suppress warnings to pass checks.

## Documentation and examples

- Package READMEs include CI and pub.dev badges, examples, features and relevant migrations and benchmarks.
  Verify links on GitHub and pub.dev.
- When Flutter has a direct alternative, put one **Beyond** line between the description and first overview.
  Link the built-in API and list 4–6 short feature tags in inline code separated by ·. Omit this line for
  Sparklines and Treemap. A general drawing API such as `CustomPaint` is not a chart alternative.
- Keep the comparisons to `intl` in Compact Format and Dart's `DateTime.difference` in Timeago.
  Use **Layout without Flutter** for the pure Dart layout engine.
- After the first overview in every package README, use the same **Any packages** line. List all Flutter
  libraries alphabetically, including the current one, with pub.dev links separated by ·. Update all guides together.
- Put **License** on the next line. Link **Full terms** to the package's Community License on pub.dev, then use
  “Free for non-commercial use. For commercial use, please become a [sponsor](https://github.com/sponsors/andry-brill).”
  Keep third-party credits separate and link the full collection in the footer.
- Document customer installation through pub.dev only. Under `## Quick start` use `flutter pub add <name>` for Flutter
  libraries and `dart pub add any_layout_engine` for the engine. Keep contributor setup separate.
  The first Dart block must import the public entry point and compile standalone on the minimum SDK.
- Update the [catalogue](README.md#charts) manually when adding, renaming, publishing or substantially changing a package.
  List each once by purpose with a description, image, pub.dev link and example. Keep repository paths relative.
- Extend self-contained demos with realistic fixed data, stable keys, focused controls and shared settings.
  Keep docs accurate, typography and spacing consistent, chart colors meaningful and contrast accessible.
- Bundle fonts with licenses. Keep `lib/demo_palette.dart` identical across Flutter examples and the site.
  Use blue `#355CDE` for primary actions, green `#26754F` for success and gray `#5F6878` for secondary text.
  Prefer these colors for marks. Layer them over white at 6% for the canvas, 16% for borders,
  32% for fills and 72% for secondary marks.
  Use dark gray `#343943` for text and white for cards and text on solid colors. Reserve dark blue `#1A3281`
  and dark green `#12412A` for small details that need more contrast.
- Match `web/index.html` (`theme-color`) and any `web/manifest.json` (`theme_color`) to primary blue.
  Use the canvas color `#F3F5FD` for `background_color`.

### Package screenshots

Run `fvm dart run tool/screenshots.dart <name>` after a featured demo changes, or use `--all` for shared changes.
Keep compositions in `example/tool/screenshots.dart`, with the Sparklines site supplying its second overview and
the pure Dart engine supplying terminal rows in `tool/screenshots.dart`. Use real demos, fixed data, licensed fonts
and settled frames. Keep generation manual and [rendering](tool/src/capture.dart) separate from test goldens.

Track three 1200 × 1200 PNGs in each package’s `screenshots/` and list them in this order in `pubspec.yaml`.
Reserve `screenshot.png` for one example recognizable at 96 and 160 px on pub.dev. Show main features in
`overview.png` and additional features in `overview_2.png`. Embed both overviews in the package README with
matching captions. Review at full and README sizes. Follow [Sparklines](packages/any_sparklines/screenshots/overview.png)
for the light canvas, white cards, 48 px margins, 21 px gaps and 30 px radii. Keep labels short and give them room.

## Commands

Validate working files. Preserve staged and unstaged changes and the lockfile. Stage new files for tracked-file
checks. Never create Git repositories, clones, worktrees or commits for validation. Isolate checks in disposable
non-Git directories or containers with automatic cleanup even on failure.

Combine applicable rows for affected packages and dependents, including Flutter consumers.
Use `--all` instead of `<name>` for full package, browser and upgrade runs.

| Change | Local checks from the root |
| --- | --- |
| Documentation or AGENTS.md | `fvm dart run tool/check.dart` (repository checks including links) |
| Quick start | Repository checks and [minimum SDK consumer](#dependency-compatibility) |
| Dart formatting or comments only | `fvm dart format <files>` and `fvm dart analyze <files>` |
| Analysis settings or archive filters | Repository checks, affected package format and analysis checks, and `fvm dart run tool/check.dart --archives` |
| Tools or CI | Repository checks, affected commands and validation of changed workflows |
| Library or app implementation | Repository checks and `fvm dart run tool/check.dart <name>` |
| Flutter rendering, interaction or web behavior | Package checks plus `fvm dart run tool/check_web.dart <name>` on Linux |
| Dependencies or SDK constraints | Package checks, `fvm dart run tool/check.dart <name> --upgrade` and minimum SDK consumers |
| Release preparation | All repository, package, web and compatibility checks plus the [release checklist](#release-checklist) |

### Reproducing pub.dev analysis

Use the [Pana](https://pub.dev/packages/pana) and SDK versions shown on the package's Scores tab.
Run `pana --no-dartdoc --hosted <name> <version>` to reproduce a published result. For a candidate,
copy only the files listed by the publication dry run to a disposable directory outside the workspace.
Run `pana --no-dartdoc <directory>` with the same SDKs and check **Pass static analysis** for 50/50.
Supply `--flutter-sdk <path>` for Flutter packages. A workspace check alone can hide missing formatter settings.

### Dependency compatibility

- Test working sources together. Run upgrades in a disposable workspace with the library, its apps and the
  sibling packages they depend on. Preserve the checkout’s lockfile.
- Run each [Quick start consumer](tool/consumer.dart) outside the workspace. Only the package under test comes
  from the checkout. Let Pub resolve its dependencies without overrides, including `any_layout_engine` for
  `any_layout`. Use `--downgrade` for the lower dependency bounds.
- For minimum SDKs, copy only `tool/consumer.dart` outside the checkout. Run `<minimum-sdk-dart> <copy> <name>`
  from the root without root or library dev dependencies. Use standalone Dart for the engine.

## Testing and CI

- Add focused tests for public contracts, errors and interactions. Cover resizing, replacement, disposal, keyboard,
  text scaling, RTL, locale, theme and reduced motion where relevant. Preserve semantic labels for shortened text.
- Preserve fixture checks, assertions, JIT/AOT smoke tests and [Treemap budgets](packages/any_treemap/benchmark/performance.md).
  For Borders performance work run the [geometry benchmark](packages/any_borders/test/geometry_benchmark.dart).
- Preserve platform checks and exact pixel comparisons. Never auto-accept goldens. Review differences on Windows
  with the pinned SDK before updating. Compare encoded PNG bytes in plain Dart tests using Flutter bindings.
- Report one table row per target. Name suites and count each passing test once, including goldens. Exclude retries,
  assertions and pixels. Report release pass/fail per renderer without counts. Flag failures, skips and missing targets.

### CI scope

- [CI](.github/workflows/ci.yml) always runs repository checks and every package's archive and Git diff checks.
  Use the [shared setup](.github/actions/setup/action.yml) for pinned jobs, including engine development.
  It verifies Flutter against [`.fvmrc`](.fvmrc) before resolving the locked workspace.
- On PRs, validate changed packages and all dependents, including package READMEs, examples and sites.
  Keep separate debug and release browser jobs for affected Flutter packages. Root `README.md` and `AGENTS.md`
  edits alone need no additional validation. Use `CI result` as the stable check for branch protection.
- Run the full matrix on pushes to main, manual runs, shared changes, manifest or lockfile edits and uncertain
  diffs. Keep selection and dependency discovery in [repository.dart](tool/src/repository.dart).
- [Compatibility](.github/workflows/compatibility.yml) groups minimum SDK jobs by SDK and version. Run every
  consumer in isolation and report all failures. Keep latest stable and dependency bounds checks per package.
- Keep [release checks](.github/workflows/release-check.yml) read-only without publishing credentials or steps.
  Check the tag, release notes and version availability before package validation.

### Web tests

- Use the [runner](tool/check_web.dart) to run CanvasKit and Skwasm in parallel on each `--debug` and `--release`
  build. Give each renderer its own Chrome profile and server. Wait for both and report failures independently.
  Override Chrome with `CHROME_EXECUTABLE`. Preserve identical assertions and tolerances, timeouts and
  engine/entrypoint verification. Fail on fallback, errors, skips or missing results.
- Discover `*_test.dart` recursively. Keep suite lists in [repository.dart](tool/src/repository.dart).
  Use `assetSuites` for bundled fonts or assets and `nativeSuites` for filesystem, isolate and reference golden tests.
- Each Flutter library and app needs [release checks](tool/src/web_release.dart) in `test/release.dart`.
  Run `checkLibrary()` before startup. After the first frame, `checkApp(elements, tap)` must use normal hit testing,
  await completion and verify an observable change. Share deterministic checks and throw on release mismatches.

## Release checklist

Version packages independently using SemVer. **Never bump versions, tag, publish or push without explicit authorization.**
Keep newest-first changelogs with `## Unreleased` and grouped hyphen bullets. When preparing a release, move all
pending notes into the version in `pubspec.yaml` and leave `## Unreleased` empty. For a first release, describe the
complete feature set in one entry. For updates, compare with the last pub.dev release, preserve prior releases
and document SDK increases and breaking changes with migration steps.

1. Review API, SDKs, dependencies, demo, docs, screenshots, changelog and pub.dev version availability.
2. Verify native and web results, dependents, consumers and `doc/api/` from a clean checkout. With pending changes,
   leave clean-checkout verification to CI.
3. Release dependencies first. In addition to the consumer check, `any_layout --release` must repeat library
   tests and archive checks in isolation with the published engine. Keep examples out of that resolution.
4. Run `fvm dart run tool/check.dart --archives` and `fvm dart run tool/check.dart <name> --release`.
   Inspect `pub publish --dry-run` size and contents. Include runnable samples, licenses, notices, images and assets.
   Exclude development files, locks, overrides and sites. Fix warnings and check links, badges and screenshots on main.
5. Tag authorized releases `<package>-v<version>`. Verify hosted installation, example, screenshots and license.
   Verify the pub.dev badges and catalogue links after publication.
