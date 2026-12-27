# Monorepo consolidation

This record tracks the migration of the eight libraries imported at `15dace9`.
The ongoing development and release rules live in [AGENTS.md](../AGENTS.md).

- [x] 1. Record the initial checks for each library and application.
- [x] 2. Pin the development SDK, standardize manifests and define archive and lockfile policies.
- [x] 3. Apply the core lint set and format maintained Dart sources.
- [x] 4. Move validation to root workflows and exercise consumer compatibility.
- [x] 5. Standardize package documentation, navigation and changelogs.
- [ ] 6. Align the demos and capture and inspect the eight package overviews.
- [ ] 7. Generate the catalogue and audit packages, tests, web builds and archives.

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
