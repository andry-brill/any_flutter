# Monorepo consolidation

This record tracks the migration of the eight libraries imported at `15dace9`.
The ongoing development and release rules live in [AGENTS.md](../AGENTS.md).

- [x] 1. Record the initial checks for each library and application.
- [x] 2. Pin the development SDK, standardize manifests and define archive and lockfile policies.
- [x] 3. Apply the core lint set and format maintained Dart sources.
- [x] 4. Move validation to root workflows and exercise consumer compatibility.
- [x] 5. Standardize package documentation, navigation and changelogs.
- [x] 6. Align the demos and capture and inspect the eight package overviews.
- [x] 7. Generate the catalogue and audit packages, tests, web builds and archives.

## Baseline

Windows, Flutter 3.47.9 and Dart 3.13.7. Resolve each library independently
before resolving its apps to expose accidental dependencies on existing build
directories. Run analysis, the existing suites, publication dry runs and web
builds. Check formatting without writing files.

All eight library suites passed, including the engine's fixture and standalone
example checks. The seven Flutter demos and the separate Sparklines site have
independent manifests. Four demos have existing test suites.

| Initial check | Finding |
| --- | --- |
| Library-first analysis | Compact Format, Sparklines and Treemap traversed apps before their dependencies had resolved. App analysis passed separately. |
| Formatting | Sparklines and Treemap had source drift. A recursive format also reached build output and the engine's generated fixture list. |
| Publication dry runs | Both layout changelogs lacked 1.0.0. Flutter rewrote Timeago's analyzer excludes, leaving a dirty archive. Layout reported its local engine override. The other five archives validated. |
| Minimum Flutter | A fresh Flutter 3.10.0 consumer could not resolve Sparklines with the SDK's vector_math 2.1.4 pin. Lowering the constraint alone still failed compilation on eight matrix operations. |

All 1,686 library tests and 125 existing example tests passed at baseline.
All eight web applications built. The engine fixture verifier and its standalone
example passed.

## Changes verified during migration

The shared formatter and core lints apply to every owner. The importer still
owns the generated Taffy source. Each of the 16 library and app analyzers
passed independently. The Sparkline transforms now use operations available
in vector_math 2.1.4. Its 157 tests passed, as did isolated consumer checks
for all eight packages at their declared minimum Flutter or Dart versions.
Layout uses the matching local engine during development.

## Final verification

The table records local results on the pinned SDK. The application column
counts each demo's own tests. Sparklines also has a separate site.

| Package | Library tests | Application tests | Minimum consumer SDK |
| --- | ---: | ---: | --- |
| Borders | 521 | 1 | Flutter 3.35.0 |
| Compact Format | 101 | 7 | Flutter 3.47.9 |
| Layout | 91 | 3 | Flutter 3.47.9 |
| Layout Engine | 199 | Standalone example | Dart 3.13.7 |
| Sparklines | 157 | 1 gallery + 1 site | Flutter 3.10.0 |
| Text | 51 | 3 | Flutter 3.47.9 |
| Timeago | 153 | 1 | Flutter 3.22.0 |
| Treemap | 413 | 112 | Flutter 3.47.0 |
| **Total** | **1,686** | **129** | |

- Formatting, analysis and all eight web builds passed. All eight API guides
  generated without warnings after repairing documentation references.
  The engine verified 124 imported cases and ran its example with assertions.
  Treemap passed its JIT and AOT smoke checks and layout performance budgets.
- The Flutter 3.50.3 compatibility run passed all eight packages with upgraded
  dependencies and separate lower-bound consumers. Existing library SDK floors
  and all 16 original manifest versions stayed unchanged. Private Flutter
  applications use the development SDK as their lower bound.
- The five repository tests passed. The overview suite reproduced all eight
  images byte for byte. Each was reviewed at full and catalogue sizes.
- All eight publication dry runs passed from a clean working tree with
  zero warnings. The archive checks verified the library entry points,
  runnable examples, assets, licenses and overview files. The separate site,
  test fixtures, local overrides and lockfiles stayed out of the archives.
  Actionlint passed all three workflows.
- All 51 Text tests and three demo tests passed on both CanvasKit and Skwasm.
  The original Windows run needed a temporary copy of Flutter's test server
  with URL path separators. The [Linux web checks](development.md#canvaskit-and-skwasm-in-chrome)
  serve the build directly. The suites use the bundled `FlutterTest` font
  and compare widths exactly.
- Two Borders comparisons reported success despite creating difference images.
  Passing PNG bytes to the matcher exposed both failures. The original import,
  consolidated code and newer SDK produced identical ticket and gem renders.
  After reviewing the edge differences, only those two fixtures were refreshed.
  All 521 tests then passed on both SDKs with exact image comparisons.

## Browser coverage after migration

The [Linux web checks](development.md#canvaskit-and-skwasm-in-chrome) ran
1,447 library tests and 88 application tests on **each** of CanvasKit and
Skwasm. Both renderers also passed Borders' release painting checks.

The full native Flutter run covered the same 1,535 tests plus 82 checks
that need files, isolates or reference images. Those 82 comprise 25 Borders
checks, two Layout goldens, 14 Treemap library checks and 41 Treemap example
goldens. The Treemap README comparison now runs separately from its widget
test, accounting for one additional test since migration. Layout Engine
keeps its 199 standalone Dart tests.

## Release boundaries

Layout's development override produces a Pub hint. A separate hosted consumer
confirmed that Layout cannot resolve until Layout Engine is published. Release
the engine first. The repository has no automatic publishing step. Run the
[release checklist](development.md#release-checklist) for each authorized release.
GitHub-hosted workflow runs and public links to the new main-branch paths
require the repository changes to be pushed.
