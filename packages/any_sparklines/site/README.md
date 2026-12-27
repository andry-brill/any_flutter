# Sparklines playground

Explore line, bar, pie and combined charts. Change the available space or toggle
the data to compare how chart layouts respond.

## Getting Started

This app uses the [local library](../README.md). Its [publication rules](../.pubignore)
keep the playground out of the package archive. For a single-page gallery, open
the [package example](../example/lib/main.dart).

## Running

From the repository root, set up the workspace and run the playground.

```bash
fvm install
fvm flutter pub get --enforce-lockfile
cd packages/any_sparklines/site
fvm flutter run --no-pub -d chrome
```

To build the playground for the web, stay in the site directory.

```bash
fvm flutter build web --no-pub
```
