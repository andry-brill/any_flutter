# any_text

- Follow repository and client instructions. Use the shared stable SDK via FVM from the package and example directories separately.
- The only runtime dependency is the Flutter SDK. Do not import Universal, its fixtures, or private libraries from other packages. Consumers import `package:any_text/any_text.dart`.
- Keep rendering helpers private to the package's `Text` widget in its source library. Maintain parity between dry and real layout, preserve full labels for semantics and dispose owned text painters synchronously.
- Format explicit edited files with `fvm dart format`. After dependency resolution, use `fvm flutter analyze --no-pub` and `fvm flutter test --no-pub <affected tests>` in each owner. Follow the [release checklist](../../doc/development.md#release-checklist). Never publish without an explicit request.
