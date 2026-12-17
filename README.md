# Cineplay

[![Cineplay CI](https://github.com/iebb/cineplay/actions/workflows/ci.yml/badge.svg?branch=master&event=push)](https://github.com/iebb/cineplay/actions/workflows/ci.yml)
[![Published package](https://img.shields.io/pub/v/cineplay)](https://pub.dev/packages/cineplay)
[![Flutter SDK used in CI](https://img.shields.io/badge/Flutter-3.44.2-02569B?logo=flutter)](.github/workflows/ci.yml)
[![BSD 3-Clause](https://img.shields.io/github/license/iebb/cineplay)](LICENSE)

Cineplay adds controls, chapter markers, and scrub previews to Flutter apps.
Native builds use [`video_player`](https://pub.dev/packages/video_player).
JavaScript and WebAssembly builds use the browser’s video element directly. Use the built-in
controls or supply your own while keeping the same playback state, gestures,
and keyboard shortcuts. The widgets work without Material or Cupertino.

[Try the example](packages/cineplay/example) · [Player API and shortcuts](packages/cineplay/README.md) · [Picture-in-picture](packages/cineplay_pip/README.md) · [Linux setup](packages/cineplay_linux/README.md)

## Play a video

Run `flutter pub add cineplay` and add the [backend for your platform](#choose-a-platform).

Place this widget in a bounded area of your Flutter app. The sample uses
Flutter’s short bee video and waits for the viewer to press play.

```dart
import 'package:cineplay/cineplay.dart';
import 'package:flutter/widgets.dart';

class Clip extends StatelessWidget {
  const Clip({super.key});

  @override
  Widget build(BuildContext context) => const AspectRatio(
    aspectRatio: 16 / 9,
    child: FVideoPlayer(
      source: FVideoSource.network(
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      ),
      autoplay: false,
      autofocus: true,
    ),
  );
}
```

Press **Space** to play or pause, **←** and **→** to seek, or **M** to mute.
For local media, use `FVideoSource.file` on native platforms or
`FVideoSource.asset` for assets declared in your app.

## Choose a platform

| Target | Playback in the example | Extra features |
| --- | --- | --- |
| Android | Flutter’s Android player | System picture-in-picture on Android 8+ |
| iOS | AVFoundation | AVKit picture-in-picture |
| macOS | AVFoundation | AVKit picture-in-picture and separate windows |
| Windows | [video_player_win](https://pub.dev/packages/video_player_win) | Separate windows and always-on-top playback |
| Linux | [cineplay_linux](packages/cineplay_linux) with GStreamer | Separate windows and always-on-top playback |
| Web | Browser video (JavaScript or WebAssembly) | Browser codec and autoplay rules apply |

Codec support depends on the platform. On Linux, install the
[GStreamer development and playback packages](packages/cineplay_linux/README.md).
The Linux backend accepts file and HTTP(S) URIs without custom headers.
For other targets, supply a compatible `video_player` implementation.

## Optional plugins

```yaml
dependencies:
  cineplay: ^0.8.0
  cineplay_pip: ^0.8.0
  video_player_win: ^3.3.2
  cineplay_linux:
    git:
      url: https://github.com/iebb/cineplay.git
      ref: v0.8.0
      path: packages/cineplay_linux
```

Cineplay includes native thumbnails on Android, iOS, macOS and Windows.
Linux builds no longer need a thumbnail dependency override. Supply
`thumbnailProvider` for scrub previews on Linux and Web.

For custom controllers in cross-platform apps, import
`package:cineplay/video_player.dart`. See the [migration notes](packages/cineplay/README.md#controller-imports).

## Customize the player

- **Controls** — `chromeBuilder` receives the current snapshot and playback actions. Use `overlayBuilder` to add content above the video.
- **Chapters** — `FVideoChapter.parseFromText` converts timestamped descriptions into timeline markers.
- **Controller ownership** — Pass an existing controller to keep it alive when the widget leaves the tree. The caller disposes it. Cineplay disposes controllers it creates.
- **Desktop windows** — Initialize `FVideoDesktopWindows` at startup so a detached window opens the requested video. The [example entry point](packages/cineplay/example/lib/main.dart) shows how to handle both window types.

## Run the example

```sh
cd packages/cineplay/example
flutter pub get
flutter run -d chrome
```

Use `flutter devices` to find a native target. See [Contributing](CONTRIBUTING.md)
for the checks to run before submitting changes.

[BSD 3-Clause license](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md) · [Security](SECURITY.md)
