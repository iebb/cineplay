/// Opt-in native codec fallback for video_player and Cineplay.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart' as vp;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'src/bindings.dart' show Field;
import 'src/input.dart';
import 'src/session.dart';

part 'src/controller.dart';

class _Player {
  _Player(this.uri);
  final Uri? uri;
  final events = StreamController<VideoEvent>();
  int? nativeId;
  StreamSubscription<VideoEvent>? subscription;
  Session? decoder;
  Session? software;
  Future<void> steps = Future<void>.value();
  int subtitleRequest = 0;
  final viewRevision = ValueNotifier(0);
  final settings = <Field, int>{};
  Duration position = Duration.zero;
  int seekRevision = 0;
  int hostRotation = 0;
  bool ready = false;
  bool closed = false;
  bool switching = false;
}

/// Install once in each Flutter engine, after the host plugins register and
/// before creating controllers. Existing platform views and platform-specific
/// sources (including headers, assets and remote URLs) stay with the host.
class CineplayCodecs extends VideoPlayerPlatform {
  CineplayCodecs(this.host);

  /// Wraps the registered platform once per engine and returns the wrapper.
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

  /// Returns a PNG preview from a local file or loopback stream, or null
  /// when the source is unavailable or three frame requests are in flight.
  static Future<Uint8List?> thumbnail(
    Uri uri,
    Duration position, {
    int width = 320,
  }) => _extract(uri, position, width: width);

  static Future<Uint8List?> _extract(
    Uri uri,
    Duration position, {
    required int width,
    int? outputWidth,
    int? outputHeight,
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
      return image == null
          ? null
          : await png(
              image,
              session.rotation,
              width: outputWidth,
              height: outputHeight,
            );
    } on Object {
      return null;
    } finally {
      _active--;
      session.dispose();
      unawaited(events.close());
    }
  }

  static _Player? _player(int id) {
    final platform = VideoPlayerPlatform.instance;
    return platform is CineplayCodecs ? platform._players[id] : null;
  }

  static Session? _session(int id) => _player(id)?.software;

  /// Read adjacent presentation times from completed files only. A second
  /// range reader can displace a host's current streaming download.
  static Future<Duration?> stepTarget(
    int id,
    Duration position,
    int frames,
  ) async {
    final player = _player(id);
    final uri = player?.uri;
    if (player == null ||
        uri == null ||
        uri.scheme != 'file' ||
        position.isNegative ||
        frames < -64 ||
        frames > 64 ||
        _active >= 3) {
      return null;
    }
    if (frames == 0) return position;
    _active++;
    final events = StreamController<VideoEvent>();
    final session = Session(
      uri,
      events,
      width: 1,
      start: position,
      steps: frames,
    );
    try {
      await session.open();
      return player.closed ? null : session.stepTarget;
    } finally {
      _active--;
      session.dispose();
      unawaited(events.close());
    }
  }

  /// Disable the software player's audio stream without losing its volume.
  /// Select an audio track through video_player to enable it again.
  static bool disableAudio(int id) {
    final s = _session(id);
    if (s == null || !s.hasVideo || s.tracks.isEmpty) return false;
    s.selectedAudio = -1;
    s.set(Field.audio, -2);
    s.set(Field.seek, s.position.inMicroseconds);
    return true;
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

  /// Reads the frame interval and chapter markers without starting playback.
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

  /// Capture the displayed software frame or decode a native player's local
  /// file at [position]. One dimension preserves the displayed aspect ratio.
  static Future<Uint8List?> snapshot(
    int id, {
    Duration? position,
    int? width,
    int? height,
  }) async {
    if ((width != null && (width <= 0 || width > 4096)) ||
        (height != null && (height <= 0 || height > 4096))) {
      return null;
    }
    final player = _player(id);
    if (player == null) return null;
    final session = player.software;
    if (session == null) {
      final uri = player.uri;
      if (uri == null || uri.scheme != 'file' || player.nativeId == null) {
        return null;
      }
      final at = position ?? await VideoPlayerPlatform.instance.getPosition(id);
      if (player.closed) return null;
      final result = await _extract(
        uri,
        at,
        width: width ?? 4096,
        outputWidth: width,
        outputHeight: height,
      );
      return player.closed ? null : result;
    }
    final image = await session.currentFrame();
    if (image == null) return null;
    try {
      final result = await png(
        image,
        session.rotation,
        width: width,
        height: height,
      );
      return player.closed ? null : result;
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
          player.hostRotation = event.rotationCorrection ?? 0;
          player.ready = true;
        } else if (event.eventType == VideoEventType.isPlayingStateUpdate &&
            event.isPlaying != null) {
          player.settings[Field.play] = event.isPlaying! ? 1 : 0;
        } else if (event.eventType == VideoEventType.completed) {
          player.settings[Field.play] = 0;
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
    // A codec may be rejected on the first rendered frame, after the
    // texture and metadata have already initialized. Keep unrelated runtime
    // errors (network, surface loss, etc.) on the host recovery path.
    final decoderError =
        error is PlatformException &&
        RegExp(
          r'decoderinitializationexception|mediacodecvideodecoderexception|error_code_decod(er|ing)_|video codec error|cannot decode|unsupported (video|audio) codec',
          caseSensitive: false,
        ).hasMatch('${error.code} ${error.message}');
    if ((!player.ready || decoderError) && player.uri != null) {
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
    if (player.ready) {
      player.events.add(VideoEvent(eventType: VideoEventType.bufferingStart));
    }
    await _detach(player);
    if (player.closed) return;
    final session = Session(
      player.uri!,
      player.events,
      start: player.position,
      onRecovered: player.ready
          ? (session) {
              if (player.closed) return;
              if (player.position != session.start) {
                session.set(Field.seek, player.position.inMicroseconds);
              }
              for (final command in player.settings.entries) {
                session.set(command.key, command.value);
              }
              player.software = session;
              player.viewRevision.value++;
              player.events.add(
                VideoEvent(eventType: VideoEventType.bufferingEnd),
              );
            }
          : null,
    );
    player.decoder = session;
    if (!player.ready) player.software = session;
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
    p.decoder?.dispose();
    p.viewRevision.dispose();
    unawaited(p.events.close());
    await _detach(p);
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      _players[playerId]!.events.stream;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    final p = _players[options.playerId];
    if (p == null || p.closed) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: p.viewRevision,
      builder: (_, _, _) => _view(p),
    );
  }

  Widget _view(_Player p) {
    if (p.closed) return const SizedBox.shrink();
    final id = p.nativeId;
    if (id != null) {
      return host.buildViewWithOptions(VideoViewOptions(playerId: id));
    }
    final s = p.software;
    if (s == null) return const SizedBox.shrink();
    final video = Stack(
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
    final turns = p.ready ? (s.rotation - p.hostRotation) ~/ 90 : 0;
    return turns == 0 ? video : RotatedBox(quarterTurns: turns, child: video);
  }

  Future<void> _command(
    int id,
    Field field,
    int value,
    Future<void> Function(int) action,
  ) async {
    final p = _players[id];
    if (p == null) return;
    if (p.software != null) {
      p.software!.set(field, value);
      return;
    }
    if (field == Field.seek) {
      p.seekRevision++;
      p.position = Duration(microseconds: value);
    } else {
      p.settings[field] = value;
    }
    final nativeId = p.nativeId;
    if (nativeId != null) await action(nativeId);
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
    if (p == null) return Duration.zero;
    final id = p.nativeId;
    if (id != null) {
      final revision = p.seekRevision;
      try {
        final current = await host.getPosition(id);
        if (p.nativeId == id && revision == p.seekRevision) {
          p.position = current;
        }
      } on Object {
        if (!p.closed && !p.switching) rethrow;
      }
    }
    return p.software?.position ?? p.position;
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
