# Cineplay · Flutter video player for mobile, web and desktop

[![Cineplay on pub.dev](https://img.shields.io/pub/v/cineplay)](https://pub.dev/packages/cineplay)
[![Cineplay CI](https://github.com/iebb/cineplay/actions/workflows/ci.yml/badge.svg?branch=master&event=push)](https://github.com/iebb/cineplay/actions/workflows/ci.yml)
[![Flutter SDK used in CI](https://img.shields.io/badge/Flutter-3.44.2-02569B?logo=flutter)](.github/workflows/ci.yml)
[![BSD 3-Clause](https://img.shields.io/github/license/iebb/cineplay)](LICENSE)

Cineplay is a cross-platform Flutter video player with customizable controls,
chapter markers, scrub previews and keyboard shortcuts. Play video inline,
open a separate desktop window or add native picture-in-picture (PiP).

Cineplay started as a spin-off from [Mithka’s video player](https://github.com/iebb/mithka).
You can use it in any Flutter app without Mithka, Telegram or TDLib.

[Quick start](#quick-start) · [Platform setup](#platform-setup) · [API reference](https://pub.dev/documentation/cineplay/latest/) · [Example app](packages/cineplay/example)

![Cineplay paused on Flutter’s bee video with playback, seek, volume, speed and fullscreen controls](packages/cineplay/doc/cineplay.jpg)

## Quick start

With Flutter 3.44 or later and Dart 3.12.2 or later, run `flutter pub add cineplay`.
For Windows and Linux, also install the [desktop backend](#platform-setup).

This widget plays [Flutter’s sample video](https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4).
Tap play or press **Space** to start. Press **M** to mute or **5** to jump halfway through.

```dart
import 'package:cineplay/cineplay.dart';
import 'package:flutter/widgets.dart';

class ClipPlayer extends StatelessWidget {
  const ClipPlayer({super.key});

  @override
  Widget build(BuildContext context) => const AspectRatio(
    aspectRatio: 16 / 9,
    child: Cineplay(
      source: FVideoSource.network(
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      ),
      autoplay: false,
      autofocus: true,
    ),
  );
}
```

Use `FVideoSource.asset` for a bundled video or `FVideoSource.file` for a local
file on native platforms. Cineplay manages the controller it creates. If you
pass in your own controller, your app keeps it and disposes it.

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

[Contributing](CONTRIBUTING.md) · [BSD 3-Clause license](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md) · [Security](SECURITY.md)
