/// Opt-in native codec fallback for video_player and Cineplay.
library;

import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'src/bindings.dart' show Field;
import 'src/input.dart';
import 'src/session.dart';

class _Player {
  _Player(this.uri);
  final Uri? uri;
  final events = StreamController<VideoEvent>();
  int? nativeId;
  StreamSubscription<VideoEvent>? subscription;
  Session? software;
  bool ready = false;
  bool closed = false;
  bool switching = false;
}

/// Install once in each Flutter engine, after the host plugins register and
/// before creating controllers. Existing platform views and platform-specific
/// sources (including headers, assets and remote URLs) stay with the host.
class CineplayCodecs extends VideoPlayerPlatform {
  CineplayCodecs(this.host);

  static CineplayCodecs install() {
    final host = VideoPlayerPlatform.instance;
    if (host is CineplayCodecs) return host;
    final instance = CineplayCodecs(host);
    VideoPlayerPlatform.instance = instance;
    return instance;
  }

  final VideoPlayerPlatform host;
  final _players = <int, _Player>{};
  int _next = 1;
  static int _active = 0;

  static Future<Uint8List?> thumbnail(
    Uri uri,
    Duration position, {
    int width = 320,
  }) async {
    if (!supported(uri) ||
        width < 1 ||
        width > 4096 ||
        position.isNegative ||
        _active >= 3) {
      return null;
    }
    _active++;
    final events = StreamController<VideoEvent>();
    final session = Session(uri, events, width: width, start: position);
    try {
      await session.open();
      final image = session.image.value;
      return image == null ? null : await png(image, session.rotation);
    } on Object {
      return null;
    } finally {
      _active--;
      session.dispose();
      unawaited(events.close());
    }
  }

  static Session? _session(int id) {
    final platform = VideoPlayerPlatform.instance;
    return platform is CineplayCodecs ? platform._players[id]?.software : null;
  }

  static List<({int id, String title, String language})> subtitleTracks(
    int id,
  ) => List.unmodifiable(_session(id)?.subtitles ?? const []);
  static int? selectedSubtitle(int id) => _session(id)?.selectedSubtitle;
  static void selectSubtitle(int id, int track) =>
      _session(id)?.selectSubtitle(track);

  /// Host-parsed SRT/WebVTT cues. Never resolves paths supplied by the media.
  static void setExternalSubtitles(
    int id,
    List<({Duration start, Duration end, String text})> cues,
  ) {
    final s = _session(id);
    if (s == null) return;
    s.selectSubtitle(-1);
    s.external = List.unmodifiable(cues);
    s.refreshCaption();
  }

  static Future<
    ({
      Duration frameDuration,
      List<({Duration position, String title})> chapters,
    })?
  >
  inspect(Uri uri) async {
    if (!supported(uri)) return null;
    final events = StreamController<VideoEvent>();
    final s = Session(uri, events, width: -1);
    try {
      await s.open();
      return (frameDuration: s.frameDuration, chapters: s.chapters);
    } finally {
      s.dispose();
      unawaited(events.close());
    }
  }

  static Duration? frameDuration(int id) => _session(id)?.frameDuration;
  static List<({Duration position, String title})> chapters(int id) =>
      List.unmodifiable(_session(id)?.chapters ?? const []);

  static Future<Uint8List?> snapshot(int id) async {
    final session = _session(id);
    final image = session?.image.value?.clone();
    if (session == null || image == null) return null;
    try {
      return await png(image, session.rotation);
    } finally {
      image.dispose();
    }
  }

  @override
  Future<void> init() => host.init();

  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    final data = options.dataSource;
    final uri = Uri.tryParse(data.uri ?? '');
    final canDecode =
        uri != null &&
        supported(uri) &&
        data.httpHeaders.isEmpty &&
        (data.sourceType == DataSourceType.file ||
            data.sourceType == DataSourceType.network);
    final player = _Player(canDecode ? uri : null);
    final id = _next++;
    _players[id] = player;
    // Some system decoders silently report audio-only playback for these
    // containers. Select the software decoder up front on those hosts.
    if (canDecode &&
        (Platform.isIOS || Platform.isMacOS || Platform.isWindows) &&
        RegExp(
          r'\.(mkv|webm|flv|ogv|avi|wmv|rmvb)$',
          caseSensitive: false,
        ).hasMatch(uri.path)) {
      await _fallback(player);
      return id;
    }
    try {
      final nativeId = await host.createWithOptions(options);
      if (nativeId == null) throw PlatformException(code: 'create');
      player.nativeId = nativeId;
      player.subscription = host.videoEventsFor(nativeId).listen((event) {
        if (player.closed || player.switching) return;
        if (event.eventType == VideoEventType.initialized) {
          if (!player.ready &&
              player.uri != null &&
              event.size?.isEmpty == true &&
              RegExp(
                r'\.(mp4|m4v|mov|mkv|webm|avi|wmv)$',
                caseSensitive: false,
              ).hasMatch(player.uri!.path)) {
            unawaited(_fallback(player));
            return;
          }
          player.ready = true;
        }
        player.events.add(event);
      }, onError: (Object error) => _error(player, error));
    } on Object catch (error) {
      _error(player, error);
    }
    return id;
  }

  void _error(_Player player, Object error) {
    if (player.closed || player.switching) return;
    if (!player.ready && player.uri != null) {
      unawaited(_fallback(player));
      return;
    }
    player.events.addError(
      error is PlatformException && error.message != null
          ? error
          : PlatformException(
              code: 'playback',
              message: 'Video playback failed.',
            ),
    );
  }

  Future<void> _fallback(_Player player) async {
    player.switching = true;
    await _detach(player);
    if (player.closed) return;
    final session = Session(player.uri!, player.events);
    player.software = session;
    unawaited(session.open());
  }

  Future<void> _detach(_Player player) async {
    final sub = player.subscription;
    final id = player.nativeId;
    player.subscription = null;
    player.nativeId = null;
    try {
      await sub?.cancel();
    } on Object {
      /* failed native stream */
    }
    if (id != null) {
      try {
        await host.dispose(id);
      } on Object {
        /* already released */
      }
    }
  }

  @override
  Future<void> dispose(int playerId) async {
    final p = _players.remove(playerId);
    if (p == null) return;
    p.closed = true;
    p.software?.dispose();
    unawaited(p.events.close());
    await _detach(p);
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      _players[playerId]!.events.stream;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    final p = _players[options.playerId];
    final id = p?.nativeId;
    if (id != null) {
      return host.buildViewWithOptions(VideoViewOptions(playerId: id));
    }
    final s = p?.software;
    if (s == null) return const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder(
          valueListenable: s.image,
          builder: (_, image, _) => RawImage(image: image, fit: BoxFit.fill),
        ),
        ValueListenableBuilder(
          valueListenable: s.caption,
          builder: (_, text, _) => text.isEmpty
              ? const SizedBox.shrink()
              : Align(
                  alignment: const Alignment(0, 0.8),
                  child: ColoredBox(
                    color: const Color(0xad000000),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xffffffff)),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _command(
    int id,
    Field field,
    int value,
    Future<void> Function(int) action,
  ) async {
    final p = _players[id];
    final nativeId = p?.nativeId;
    if (nativeId != null) return action(nativeId);
    p?.software?.set(field, value);
  }

  @override
  Future<void> setLooping(int playerId, bool looping) => _command(
    playerId,
    Field.loop,
    looping ? 1 : 0,
    (id) => host.setLooping(id, looping),
  );
  @override
  Future<void> play(int playerId) =>
      _command(playerId, Field.play, 1, host.play);
  @override
  Future<void> pause(int playerId) =>
      _command(playerId, Field.play, 0, host.pause);
  @override
  Future<void> setVolume(int playerId, double volume) => _command(
    playerId,
    Field.volume,
    (volume.clamp(0, 1) * 1000).round(),
    (id) => host.setVolume(id, volume),
  );
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) => _command(
    playerId,
    Field.speed,
    (speed.clamp(0.1, 8) * 1000).round(),
    (id) => host.setPlaybackSpeed(id, speed),
  );
  @override
  Future<void> seekTo(int playerId, Duration position) => _command(
    playerId,
    Field.seek,
    position.isNegative ? 0 : position.inMicroseconds,
    (id) => host.seekTo(id, position),
  );
  @override
  Future<Duration> getPosition(int playerId) async {
    final p = _players[playerId];
    final id = p?.nativeId;
    return id == null
        ? p?.software?.position ?? Duration.zero
        : host.getPosition(id);
  }

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) =>
      host.setMixWithOthers(mixWithOthers);
  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) =>
      host.setAllowBackgroundPlayback(allowBackgroundPlayback);
  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {
    final id = _players[playerId]?.nativeId;
    if (id != null) {
      await host.setPreventsDisplaySleepDuringVideoPlayback(
        id,
        preventsDisplaySleepDuringVideoPlayback,
      );
    }
  }

  @override
  bool isAudioTrackSupportAvailable() => true;
  @override
  Future<List<VideoAudioTrack>> getAudioTracks(int playerId) async {
    final p = _players[playerId]!;
    final s = p.software;
    if (s == null) {
      return host.isAudioTrackSupportAvailable() && p.nativeId != null
          ? host.getAudioTracks(p.nativeId!)
          : <VideoAudioTrack>[];
    }
    return [
      for (final track in s.tracks)
        VideoAudioTrack(
          id: track.id.toString(),
          label: track.title,
          language: track.language,
          isSelected: s.selectedAudio == track.id,
        ),
    ];
  }

  @override
  Future<void> selectAudioTrack(int playerId, String trackId) async {
    final p = _players[playerId]!;
    final s = p.software;
    if (s == null) return host.selectAudioTrack(p.nativeId!, trackId);
    final track = s.tracks.firstWhere((t) => t.id.toString() == trackId);
    s.selectedAudio = track.id;
    s.set(Field.audio, track.id);
    s.set(Field.seek, s.position.inMicroseconds);
  }

  @override
  bool isVideoTrackSupportAvailable() => host.isVideoTrackSupportAvailable();
  @override
  Future<List<VideoTrack>> getVideoTracks(int playerId) async {
    final id = _players[playerId]?.nativeId;
    return id == null ? <VideoTrack>[] : host.getVideoTracks(id);
  }

  @override
  Future<void> selectVideoTrack(int playerId, VideoTrack? track) async {
    final id = _players[playerId]?.nativeId;
    if (id != null) await host.selectVideoTrack(id, track);
  }
}
