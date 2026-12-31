# Cineplay for Android, iOS and web

For apps that target phones, tablets and browsers, the mobile export removes
`multi_window_manager` from Cineplay’s dependencies. It keeps the regular
`video_player` types on Android and iOS, native thumbnail plugins, browser
playback, custom controls and the legacy `FVideo*` names. The optional
[cineplay_pip](https://pub.dev/packages/cineplay_pip) plugin works with either
package.

For Windows, Linux or macOS, use the [standard package](https://pub.dev/packages/cineplay)
to keep native window creation, reuse, pinning and close notifications.
For browser-only apps, the [web export](web.md) also removes `video_player`.

## Generate the package

From a Cineplay checkout, choose a new directory inside your app. The exporter
refuses to overwrite an existing path.

```sh
dart tool/export_player.dart mobile ../my_app/vendor/cineplay
```

Point your app’s existing `cineplay` dependency at that directory.

```yaml
dependencies:
  flutter:
    sdk: flutter
  cineplay:
    path: vendor/cineplay
```

Run `flutter pub get` in your app. Keep your existing imports and platform
setup. If you supply a `VideoPlayerController`, your app still owns its
lifecycle. On mobile and web, `CineplayDesktopWindows.instance.isSupported`
returns `false` and opening a window returns `null` after calling `onClosed`.

Use `flutter pub deps` to inspect the result. Other dependencies may still pull
in the window manager. Removing it from the package graph does not guarantee
a smaller app because the plugin registers native code only on desktop.

Commit the exported sources, license and notices with your app. Path
dependencies do not follow pub.dev updates. For an upgrade, export the newer
checkout to a fresh directory and test it before switching the path.
