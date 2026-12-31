# Cineplay · Flutter video player

Cineplay is a Flutter video player for Android, iOS, macOS, Windows, Linux
and the web. It adds captions, chapters, seek previews, keyboard shortcuts
and customizable controls to Flutter’s `video_player` on native platforms.
On the web it controls an HTML video element directly, including in WebAssembly builds.

Use it for a course player with timestamped lessons, a gallery that opens
clips in a separate desktop window, or an inline player with your own controls.
Native picture-in-picture is available through [cineplay_pip](https://pub.dev/packages/cineplay_pip).

[Example app](https://github.com/iebb/cineplay/tree/master/packages/cineplay/example) · [API reference](https://pub.dev/documentation/cineplay/latest/) · [Picture-in-picture](https://pub.dev/packages/cineplay_pip)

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

When you pass a `CineplaySource`, Cineplay creates and disposes the controller.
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

Use `CineplaySource.network` for URLs and `CineplaySource.asset` for videos listed
in your Flutter assets. Native apps can also open files with
`CineplaySource.file`. If you already have a `Uri`, use `CineplaySource.uri` to
select a file or network source.

```dart
const intro = CineplaySource.asset('assets/intro.mp4');
const download = CineplaySource.file('/path/to/video.mp4');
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
final chapters = CineplayChapter.parseFromText(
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

Keep a `CineplayThumbnailCache` in your player’s state. This example reuses
one preview per second and keeps up to 48 images in memory.

```dart
final cache = CineplayThumbnailCache(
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
    chrome: CineplayChromeStyle(hoverColor: Color(0x1FFFFFFF)),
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

Call `CineplayDesktopWindows.initialize(arguments)` after
`WidgetsFlutterBinding.ensureInitialized()` and before `runApp`. When it
returns child window arguments, launch the player for that video. The
[example entry point](https://github.com/iebb/cineplay/blob/master/packages/cineplay/example/lib/main.dart)
shows how to handle both windows.

On macOS, Windows and Linux, open a separate player from the main window.

```dart
if (cineplaySupportsDesktopVideoWindows) {
  await CineplayDesktopWindows.instance.open(
    CineplayDesktopWindowArguments(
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
await CineplayDesktopWindows.setCurrentWindowFullscreen(true);
await CineplayDesktopWindows.toggleCurrentWindowAlwaysOnTop();
```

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

## License

[BSD 3-Clause](https://github.com/iebb/cineplay/blob/master/LICENSE)
