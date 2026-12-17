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
