# Flutter SDK-only video player for web

For desktop apps use the standard [Cineplay package](https://pub.dev/packages/cineplay).
For Android and iOS use the [mobile export](mobile.md). For a browser-only project, this
export keeps the same widgets and imports and requires only the Flutter SDK.
It uses the browser’s HTML video element for JavaScript and WebAssembly.

From a Cineplay source checkout, run the following command with a **new**
destination inside your app. The exporter refuses to overwrite an existing path.

```sh
dart tool/export_web.dart ../my_app/vendor/cineplay
```

In your app’s `pubspec.yaml`, point the dependency at that directory.

```yaml
dependencies:
  flutter:
    sdk: flutter
  cineplay:
    path: vendor/cineplay
```

Run `flutter pub get` and try the [complete player example](../packages/cineplay/example/lib/quick_start.dart)
with `flutter run -d chrome`. Run `flutter build web --wasm` to build both
WebAssembly and JavaScript. Cineplay CI compiles this example in a clean app
with [the same export](../tool/check_web.sh).

Use network URLs or bundled assets. Browser autoplay and codec rules apply.
File paths, custom HTTP request headers, native thumbnail extraction and
desktop windows are unavailable. Supply your own preview images if needed.

The export is a source snapshot. Commit it with its license and notices.
To upgrade, export a newer tag to a new directory, compare it with the old
copy, update the path and test playback before removing the old copy.
