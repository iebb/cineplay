part of '../cineplay_codecs.dart';

/// Use on controllers created after [CineplayCodecs.install].
extension CineplayController on vp.VideoPlayerController {
  // Two players may be reading the same URL. Only the platform ID is unique.
  // ignore: invalid_use_of_visible_for_testing_member
  int get _id => playerId;

  /// Queue key repeats so each step starts from the preceding seek. Hosts
  /// truncate to milliseconds, so round up to stay inside the desired frame.
  Future<void> stepFrames(int frames, {Duration? fallback}) {
    final id = _id;
    final player = CineplayCodecs._player(id);
    if (player == null || !value.isInitialized || frames == 0) {
      return Future<void>.value();
    }
    bool active() =>
        !player.closed && CineplayCodecs._player(id) == player && _id == id;
    final operation = player.steps.then((_) async {
      if (!active() || !value.isInitialized) return;
      if (value.isPlaying) await pause();
      if (!active()) return;
      final at = value.position;
      final target = await CineplayCodecs.stepTarget(id, at, frames);
      if (!active() || value.isPlaying || value.position != at) return;
      final interval =
          fallback ?? player.software?.frameDuration ?? Duration.zero;
      final delta = interval > Duration.zero
          ? interval
          : const Duration(milliseconds: 33);
      var next = target ?? at + delta * frames;
      if (player.nativeId != null && target != null) {
        next = Duration(milliseconds: (target.inMicroseconds + 999) ~/ 1000);
      }
      await seekTo(next);
    });
    // Report failures to this command's caller without poisoning the queue.
    player.steps = operation.catchError((Object _) {});
    return operation;
  }

  Future<Uint8List?> captureFramePng({int? width, int? height}) =>
      CineplayCodecs.snapshot(
        _id,
        position: value.position,
        width: width,
        height: height,
      );

  /// Explicit user-selected local SRT or WebVTT only. A null source clears
  /// external captions. Never resolve references found inside the media.
  Future<bool> setExternalSubtitle(Uri? source) async {
    final id = _id;
    final player = CineplayCodecs._player(id);
    if (player == null || !value.isInitialized) return false;
    final request = ++player.subtitleRequest;
    if (source == null) {
      await setClosedCaptionFile(null);
      return true;
    }
    if (!supported(source) || source.scheme != 'file') return false;
    final path = source.path.toLowerCase();
    if (!path.endsWith('.srt') && !path.endsWith('.vtt')) return false;
    try {
      const limit = 2 * 1024 * 1024;
      final file = File.fromUri(source);
      if (await FileSystemEntity.type(file.path) != FileSystemEntityType.file ||
          await file.length() > limit) {
        return false;
      }
      final text = await file.openRead(0, limit).transform(utf8.decoder).join();
      final vp.ClosedCaptionFile parsed = path.endsWith('.srt')
          ? vp.SubRipCaptionFile(text)
          : vp.WebVTTCaptionFile(text);
      if (parsed.captions.isEmpty ||
          player.closed ||
          player.subtitleRequest != request ||
          CineplayCodecs._player(id) != player) {
        return false;
      }
      if (player.software?.selectedSubtitle != -1 && player.software != null) {
        player.software!.selectSubtitle(-1);
      }
      await setClosedCaptionFile(Future.value(parsed));
      return true;
    } on Object {
      return false;
    }
  }
}
