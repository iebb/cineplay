# Cineplay PiP · Flutter picture-in-picture for Android, iOS and macOS

Use `cineplay_pip` to keep video playing in a floating system window while
the viewer switches apps. Restore the inline player with the same position,
speed, volume and playback state when the viewer returns.

This optional plugin came from [Mithka’s video player](https://github.com/iebb/mithka).
Use it with [Cineplay](https://pub.dev/packages/cineplay) or connect your own
controller through the [Dart session API](https://pub.dev/documentation/cineplay_pip/latest/).

## Platform support

| Platform | How picture-in-picture works |
| --- | --- |
| Android 8+ | The existing Flutter activity stays active. Forward system play and pause commands to your controller. Android 12+ supports automatic entry. |
| iOS and macOS | AVKit plays the source URI in a synchronized AVPlayer. Pause inline playback once PiP starts to avoid duplicate audio. |
| Web, Windows and Linux | `isSupported()` returns `false`. On Windows and Linux, consider an always-on-top Cineplay window. |

## Installation

```yaml
dependencies:
  cineplay_pip: ^1.0.0
```

### Android setup

Add `android:supportsPictureInPicture="true"` to your `MainActivity` in `AndroidManifest.xml`, and forward lifecycle callbacks to `com.iebb.cineplay_pip.FVideoPictureInPicturePlugin`.

- `onStart`, `onResume`, `onPause`, `onStop`, `onDestroy`
- `onUserLeaveHint`
- `onPictureInPictureRequested`
- `onPictureInPictureModeChanged`

See the [example MainActivity.kt](https://github.com/iebb/cineplay/blob/master/packages/cineplay/example/android/app/src/main/kotlin/com/iebb/cineplay_example/MainActivity.kt) for the complete Kotlin implementation.

### iOS setup

Enable **Audio, AirPlay, and Picture in Picture** under Signing & Capabilities → Background Modes.

## Start and restore a PiP session

Check `FVideoPictureInPicture.isSupported()` before showing a PiP button.
Pass a stable session ID and the same URI your inline player uses. The
following helper works with any controller that can apply a playback snapshot.

```dart
import 'dart:ui';

import 'package:cineplay_pip/cineplay_pip.dart';

/// Call from the inline player's picture-in-picture button. Pass the same
/// session ID and media URI that the player uses for this clip.
Future<bool> enterPictureInPicture({
  required String id,
  required Uri uri,
  required Size videoSize,
  required FVideoPictureInPictureSnapshot playback,
  required Future<void> Function(bool playing) setPlaying,
  required Future<void> Function(FVideoPictureInPictureSnapshot) restore,
}) async {
  if (!await FVideoPictureInPicture.isSupported()) return false;
  return FVideoPictureInPicture.start(
    id: id,
    uri: uri,
    videoSize: videoSize,
    position: playback.position,
    playing: playback.playing,
    speed: playback.speed,
    volume: playback.volume,
    muted: playback.muted,
    onActionRequested: (action) =>
        setPlaying(action == FVideoPictureInPictureAction.play),
    onEntered: (_) async {
      // Android keeps the inline player running in its activity.
      if (!FVideoPictureInPicture.keepsFlutterPlayerInActivity) {
        await setPlaying(false);
      }
    },
    onRestoreRequested: (snapshot) async {
      await restore(snapshot);
      return true;
    },
  );
}
```

Return `true` from `onRestoreRequested` after your player has applied the
snapshot. Call `FVideoPictureInPicture.stop()` when your app ends the session.

## License

[BSD 3-Clause](https://github.com/iebb/cineplay/blob/master/LICENSE)
