# Cineplay · Flutter video player

Cineplay gives Flutter apps customizable playback controls, video chapters,
scrub previews, captions and keyboard shortcuts. It runs on Android, iOS,
macOS, Windows, Linux and the web, including WebAssembly (Wasm).

Cineplay is a spin-off from [Mithka’s video player](https://github.com/iebb/mithka).
The widgets use `flutter/widgets.dart` and draw their own icons. You can use
them without Material, Cupertino or any Telegram dependencies.

[Example app](https://github.com/iebb/cineplay/tree/master/packages/cineplay/example) · [API reference](https://pub.dev/documentation/cineplay/latest/) · [Picture-in-picture](https://pub.dev/packages/cineplay_pip)

## Quick start

Use `Cineplay(...)` for new players. Existing `FVideoPlayer(...)` calls keep working through a type alias. Both names accept the same arguments.

Run `flutter pub add cineplay` with Flutter 3.44+ and Dart 3.12.2+.
On Windows and Linux, add the backend listed in [Platform setup](#platform-setup).

Place `ClipPlayer` in your widget tree. Tap play or press **Space** to start
Flutter’s sample video. Set `autofocus` to `false` if another widget should
receive keyboard input first.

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

## Platform setup

Flutter registers the playback plugin when your app includes the appropriate
dependencies. The [example app](https://github.com/iebb/cineplay/tree/master/packages/cineplay/example)
includes both desktop backends.

| Platform | Playback setup |
| --- | --- |
| Android | The bundled Android player needs the `INTERNET` permission for network streams. |
| iOS | AVFoundation plays local media and HTTPS streams. |
| macOS | Enable `com.apple.security.network.client` for network playback in sandboxed apps. |
| Web | Use a network URL or Flutter asset. Both JavaScript and WebAssembly use the browser's video element. Autoplay may require a user gesture. |
| Windows | Add [video_player_win](https://pub.dev/packages/video_player_win) to use Media Foundation. |
| Linux | Add [cineplay_linux](https://pub.dev/packages/cineplay_linux) and install GStreamer. This backend accepts files and HTTP(S) URLs without custom headers. |

Add the entries you need under your app's `dependencies` alongside `cineplay`.

```yaml
  video_player_win: ^3.3.2
  cineplay_linux: ^0.1.0
```

For software decoding of local files and loopback HTTP streams, add
[cineplay_codecs](https://pub.dev/packages/cineplay_codecs) and call
`CineplayCodecs.install()` before creating any controllers in each engine.
Keep the platform player installed for other sources.

For native picture-in-picture on Android 8+, iOS and macOS, install
[cineplay_pip](https://pub.dev/packages/cineplay_pip) and follow its platform
setup instructions. Your app connects the player’s `onPictureInPictureChanged`
callback to the native session.

Upgrading from before 0.8.0? Remove any `fc_native_video_thumbnail` override you added
solely for Cineplay. See [Scrub previews](#scrub-previews) for platform limits.

## Controller imports

When you pass an `FVideoSource`, Cineplay creates and disposes the controller.
If you pass a controller, your app is responsible for disposing it.
For controllers and playback options shared between native and web builds,
use this import in place of `package:video_player/video_player.dart`.

```dart
import 'package:cineplay/video_player.dart';
```

On native platforms this exports Flutter's video player types. Web builds use
Cineplay's browser controller and the matching value, options and caption types.
The browser controller supports network and asset playback, seeking, looping,
speed, volume and timed captions. It does not accept a Flutter
`video_player` controller or expose native track selection. Use a
`ClosedCaptionFile` with a time-ordered list of `Caption` objects on Web.

## Video sources

Use `FVideoSource.network` for URLs and `FVideoSource.asset` for videos listed
in your Flutter assets. Native apps can also open files with
`FVideoSource.file`. If you already have a `Uri`, use `FVideoSource.uri` to
select a file or network source.

```dart
const intro = FVideoSource.asset('assets/intro.mp4');
const download = FVideoSource.file('/path/to/video.mp4');
```

For network requests that require custom `httpHeaders`, check your playback
backend. The browser video element and `cineplay_linux` cannot send them.

## Keyboard shortcuts

Shortcuts work when the player has focus. Set `enableKeyboardShortcuts: false` to disable them.

| Key | Action |
| --- | --- |
| `Space` / `K` | Play / Pause |
| `←` / `J` | Seek backward (`seekInterval`, default 10s) |
| `→` / `L` | Seek forward (`seekInterval`, default 10s) |
| `0`–`9` | Jump to 0%–90% of duration |
| `↑` / `↓` | Volume up / down (`volumeStep`, default 5%) |
| `M` | Toggle mute |
| `[` / `]` | Decrease / increase playback speed |
| `Backspace` | Reset playback speed to `1.0×` |
| `,` / `.` | Pause and step backward / forward (33 ms by default, or use `frameStepDelegate`) |
| `R` | Rotate video 90° clockwise |
| `Z` | Toggle Fit (`BoxFit.contain`) / Fill (`BoxFit.cover`) |
| `F` | Request fullscreen through the host callback |
| `P` | Toggle Picture-in-Picture (when `onPictureInPictureChanged` is set) |
| `Esc` | Exit fullscreen → exit PiP → invoke `onClose` |

## Video chapters

Turn timestamps in a message or video description into sorted chapter markers.
Pass the result to the player’s `chapters` parameter.

```dart
final chapters = FVideoChapter.parseFromText(
  '''
  0:00 Opening
  02:15 - Architecture
  1:04:10 Wrap-up
  ''',
  maxDuration: controller.value.duration,
);
```

The timeline shows a tick for each chapter. Custom controls can read
`scope.snapshot.currentChapter` and call `scope.actions.seekToChapter(...)`,
`nextChapter()` or `previousChapter()`.

## Scrub previews

Android, iOS and macOS can extract thumbnails from local files and network
videos without custom headers. Windows can preview the start of a local file.
Use `thumbnailProvider` for other positions on Windows, for web and Linux,
or for assets and authenticated requests.

Keep an `FVideoThumbnailCache` in your player’s state. This example reuses
one preview per second and keeps up to 48 images in memory.

```dart
final cache = FVideoThumbnailCache(
  maxEntries: 48,
  bucketDuration: const Duration(seconds: 1),
);

Cineplay(
  source: source,
  thumbnailProvider: (request) => cache.resolve(request),
);
```

## Theming

Wrap your app in `CineplayTheme` to style the controls and settings menus
for every player. Set `chromeStyle`, `accentColor` or `backgroundColor` on an
individual `Cineplay` to override the theme.

```dart
CineplayTheme(
  data: const CineplayThemeData(
    accentColor: Color(0xFF61D6C8),
    chrome: FVideoChromeStyle(hoverColor: Color(0x1FFFFFFF)),
    surfaceColor: Color(0xF2151920),
    surfaceRadius: 16,
    itemRadius: 10,
    fontFamily: 'Inter',
  ),
  child: app,
);
```

Use `glyphBuilder` to replace individual icons with your own artwork.
Return `null` for any glyph that should keep the built-in drawing.

```dart
CineplayThemeData(
  glyphBuilder: (context, glyph, color, size, shadow) => switch (glyph) {
    CineplayGlyph.play => Image.asset(
      'assets/play.png',
      width: size,
      height: size,
      color: color,
    ),
    _ => null,
  },
);
```

Build app-owned popovers that match the settings menu with `CineplayMenuSurface`, `CineplayMenuItem`, `CineplayMenuSection`, and `CineplayMenuDivider`.

## Custom playback controls

Use `CineplaySettingsMenu` for speed, looping, fit, rotation and chapters.
You can also supply quality, audio and subtitle choices.

```dart
Cineplay(
  source: source,
  topTrailingBuilder: (context, scope) => CineplaySettingsMenu(
    scope: scope,
    qualities: qualities,
    selectedQualityId: selectedQualityId,
    onSelectQuality: onSelectQuality,
  ),
);
```

Use `chromeBuilder` to replace the controls with a single play/pause button.
Cineplay still handles keyboard shortcuts, buffering and captions.
To add an element above the video while keeping the default controls, use `overlayBuilder` instead.

```dart
Cineplay(
  source: source,
  chromeBuilder: (context, scope) {
    final playing = scope.snapshot.value.isPlaying;
    return Center(
      child: CineplayControlButton(
        label: playing ? 'Pause' : 'Play',
        backgroundColor: const Color(0x99000000),
        onTap: scope.actions.togglePlayback,
        child: CineplayIcon(
          playing ? CineplayGlyph.pause : CineplayGlyph.play,
          size: 24,
        ),
      ),
    );
  },
);
```

## Independent desktop windows

Call `FVideoDesktopWindows.initialize(arguments)` after
`WidgetsFlutterBinding.ensureInitialized()` and before `runApp`. When it
returns child window arguments, launch the player for that video. The
[example entry point](https://github.com/iebb/cineplay/blob/master/packages/cineplay/example/lib/main.dart)
shows how to handle both windows.

On macOS, Windows and Linux, open a separate player from the main window.

```dart
if (fVideoSupportsDesktopVideoWindows) {
  await FVideoDesktopWindows.instance.open(
    FVideoDesktopWindowArguments(
      uri: Uri.parse('https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4'),
      title: 'Movie',
      width: 1280,
      height: 720,
      muted: false,
    ),
  );
}
```

In the child window, you can enter fullscreen or toggle always-on-top mode.

```dart
await FVideoDesktopWindows.setCurrentWindowFullscreen(true);
await FVideoDesktopWindows.toggleCurrentWindowAlwaysOnTop();
```

## License

[BSD 3-Clause](https://github.com/iebb/cineplay/blob/master/LICENSE)
