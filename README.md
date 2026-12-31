# Cineplay · Flutter video player for mobile, web and desktop

[![Cineplay on pub.dev](https://img.shields.io/pub/v/cineplay)](https://pub.dev/packages/cineplay)
[![Cineplay CI](https://github.com/iebb/cineplay/actions/workflows/ci.yml/badge.svg?branch=master&event=push)](https://github.com/iebb/cineplay/actions/workflows/ci.yml)
[![Flutter SDK used in CI](https://img.shields.io/badge/Flutter-3.44.2-02569B?logo=flutter)](.github/workflows/ci.yml)
[![BSD 3-Clause](https://img.shields.io/github/license/iebb/cineplay)](LICENSE)

Cineplay is a Flutter video player for Android, iOS, macOS, Windows, Linux
and the web. It adds captions, chapters, seek previews, keyboard shortcuts
and customizable controls to Flutter’s `video_player` on native platforms.
On the web it controls an HTML video element directly, including in WebAssembly builds.

Use it for a course player with timestamped lessons, a gallery that opens
clips in a separate desktop window, or an inline player with your own controls.
Native picture-in-picture is available through [cineplay_pip](https://pub.dev/packages/cineplay_pip).

[Quick start](#quick-start) · [Platform setup](#platform-setup) · [API reference](https://pub.dev/documentation/cineplay/latest/) · [Example app](packages/cineplay/example)

![Cineplay paused on Flutter’s bee video with playback, seek, volume, speed and fullscreen controls](packages/cineplay/doc/cineplay.jpg)

## Quick start

Run `flutter pub add cineplay` with Flutter 3.44+ and Dart 3.12.2+.
Windows and Linux also need a [playback backend](#platform-setup).

Paste this into `lib/main.dart` and run `flutter run -d chrome`. Tap play or
press **Space** to start. Press **M** to mute or **5** to jump halfway through.

```dart
import 'package:cineplay/cineplay.dart';
import 'package:flutter/widgets.dart';

void main() =>
    runApp(WidgetsApp(color: Color(0xFF101114), builder: buildPlayer));

Widget buildPlayer(BuildContext context, Widget? child) => const Center(
  child: AspectRatio(
    aspectRatio: 16 / 9,
    child: Cineplay(
      source: CineplaySource.network(
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      ),
      autoplay: false,
      autofocus: true,
    ),
  ),
);
```

Use `CineplaySource.asset` for a bundled video or `CineplaySource.file` for a
local file on native platforms. Cineplay disposes controllers it creates.
When you supply a controller, your app owns it.

## Platform setup

Native apps use [Flutter’s video_player](https://pub.dev/packages/video_player).
Web builds use the browser’s video element. Available codecs depend on the device or browser.

| Platform | What to configure |
| --- | --- |
| Android | Add the `INTERNET` permission for network video. |
| iOS | Use AVFoundation with local files or HTTPS streams. |
| macOS | Enable `com.apple.security.network.client` for network video in sandboxed apps. |
| Web | Use a URL or Flutter asset. JavaScript and WebAssembly (Wasm) builds support playback. Browsers may require a tap to start. |
| Windows | Run `flutter pub add video_player_win` to use Media Foundation. |
| Linux | Run `flutter pub add cineplay_linux` and [install GStreamer](packages/cineplay_linux/README.md) for files and HTTP(S) URLs without custom headers. |

## Customize playback

- **Controls and captions** — Use the built-in controls or [build your own](packages/cineplay/README.md#custom-playback-controls).
  Cineplay handles focus, playback state and [keyboard shortcuts](packages/cineplay/README.md#keyboard-shortcuts) without requiring Material or Cupertino.
- **Video chapters** — [Turn timestamps into chapter markers](packages/cineplay/README.md#video-chapters) so viewers can jump to a section.
- **Seek previews** — [Cache thumbnails](packages/cineplay/README.md#scrub-previews) as viewers drag the timeline. Bring your own preview images on web and Linux.
- **Software decoding** — Add [cineplay_codecs](https://pub.dev/packages/cineplay_codecs) for local playback fallback, frame stepping and PNG capture.
- **Picture-in-picture** — Add [cineplay_pip](https://pub.dev/packages/cineplay_pip) for Android 8+, iOS and macOS. Follow the [native setup guide](packages/cineplay_pip/README.md) to connect system controls.
- **Desktop windows** — [Open a second player window](packages/cineplay/README.md#independent-desktop-windows) on macOS, Windows or Linux and optionally keep it on top.

## Run the example app

From the repository root, run the demo and select **Use custom chrome** to
switch controls while the same video plays.

```sh
cd packages/cineplay/example
flutter pub get
flutter run -d chrome
```

For a WebAssembly build, run `flutter run -d chrome --wasm`. For a phone or
desktop, choose a target from `flutter devices`.

## Frequently asked questions

### How do I keep controls visible while a menu is open?

Set `controlsAutoHideDuration` to `Duration.zero` while the menu is open.
Restore a positive duration when it closes. The default is five seconds of
inactivity during playback. Pausing, scrubbing, holding a pointer or focusing
a control suspends automatic hiding. Viewers can still hide controls manually.

### Can I keep my existing video_player controller?

Yes on native platforms. Pass your controller and its matching source to
`Cineplay`. For code shared with the web, import
`package:cineplay/video_player.dart` to select the browser controller on web.

### Which video formats work?

Playback depends on the platform decoder and the codecs inside the file.
An MP4 extension alone does not guarantee playback. For local files on native
platforms, [cineplay_codecs](https://pub.dev/packages/cineplay_codecs) offers
optional software decoding. Browsers use their own decoders.

### Can I use Cineplay without desktop dependencies?

| App targets | Installation | Direct dependencies beyond Flutter |
| --- | --- | --- |
| Any app targeting desktop | [Standard package](https://pub.dev/packages/cineplay) | `video_player`, `multi_window_manager` |
| Android, iOS and web | [Mobile export](https://github.com/iebb/cineplay/blob/master/docs/mobile.md) | `video_player` |
| Web only | [Flutter SDK-only export](https://github.com/iebb/cineplay/blob/master/docs/web.md) | None |

Both exports keep the same Dart imports. Generate them from a source checkout
and use a path dependency. Use the standard package for independent desktop windows.

### How do I upgrade from 1.0?

Old names remain Dart aliases. You can migrate one call site at a time.

| Existing name | Preferred name |
| --- | --- |
| `FVideoPlayer` | `Cineplay` |
| `FVideoSource` | `CineplaySource` |
| `FVideoChapter` | `CineplayChapter` |
| `FVideoPlayerLabels` | `CineplayLabels` |
| `FVideoChromeScope` | `CineplayChromeScope` |
| `FVideoPictureInPicture` | `CineplayPictureInPicture` (in `cineplay_pip`) |

Cineplay began as the video player in [Mithka](https://github.com/iebb/mithka)
and runs independently in Flutter apps.

[Contributing](CONTRIBUTING.md) · [BSD 3-Clause license](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md) · [Security](SECURITY.md)
