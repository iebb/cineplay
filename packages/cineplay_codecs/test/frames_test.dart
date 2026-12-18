import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cineplay_codecs/cineplay_codecs.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart' show VideoPlayerController;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

Future<void> checkFrame(
  List<int>? data,
  int width,
  int height,
  int channel,
) async {
  expect(data, isNotNull);
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(data!));
  final image = (await codec.getNextFrame()).image;
  final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  expect((image.width, image.height), (width, height));
  expect(pixels!.getUint8(channel), greaterThan(160));
  image.dispose();
  codec.dispose();
}

class _Host extends VideoPlayerPlatform {
  _Host(this.fail);
  @override
  Future<void> init() async {}
  final bool fail;
  final events = StreamController<VideoEvent>();

  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    if (fail) throw UnsupportedError('No native decoder');
    return 10;
  }

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(milliseconds: 950);
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> dispose(int playerId) async => events.close();
}

Future<(CineplayCodecs, int)> player(String path, {bool fail = true}) async {
  final previous = VideoPlayerPlatform.instance;
  final host = _Host(fail);
  final platform = CineplayCodecs(host);
  VideoPlayerPlatform.instance = platform;
  final id = await platform.createWithOptions(
    VideoCreationOptions(
      dataSource: DataSource(
        sourceType: DataSourceType.file,
        uri: File(path).uri.toString(),
      ),
      viewType: VideoViewType.textureView,
    ),
  );
  addTearDown(() async {
    VideoPlayerPlatform.instance = previous;
    await platform.dispose(id);
  });
  if (!fail) {
    host.events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        size: const ui.Size(160, 90),
        duration: const Duration(seconds: 3),
      ),
    );
  }
  expect(
    (await platform.videoEventsFor(id).first).eventType,
    VideoEventType.initialized,
  );
  return (platform, id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final folder = Platform.environment['CINEPLAY_FIXTURES'];
  if (folder == null) return;
  test(
    'a thumbnail inside a long frame keeps its color until the next PTS',
    () async {
      final source = File('$folder/vfr.mkv').uri;
      await checkFrame(
        await CineplayCodecs.thumbnail(
          source,
          const Duration(milliseconds: 780),
        ),
        160,
        90,
        0,
      );
    },
  );

  test(
    'adjacent presentation times in both directions and at boundaries',
    () async {
      final (_, id) = await player('$folder/vfr.mkv');
      for (final (at, frames, expected) in [
        (0, -1, 0),
        (500, 1, 900),
        (780, 1, 900),
        (780, -1, 400),
        (900, -1, 500),
        (500, 2, 1300),
        (1300, -2, 500),
        (2500, 1, 2500),
        (2600, -1, 2100),
      ]) {
        expect(
          await CineplayCodecs.stepTarget(
            id,
            Duration(milliseconds: at),
            frames,
          ),
          Duration(milliseconds: expected),
          reason: '$at ms, $frames frames',
        );
      }
    },
  );
  test(
    'paused capture waits for latest seek and resizes the displayed frame',
    () async {
      final (platform, id) = await player('$folder/vfr.mkv');
      await checkFrame(await CineplayCodecs.snapshot(id), 160, 90, 0);
      await platform.seekTo(id, const Duration(milliseconds: 780));
      await platform.seekTo(id, const Duration(milliseconds: 900));
      await checkFrame(await CineplayCodecs.snapshot(id, width: 80), 80, 45, 2);
      await platform.seekTo(id, const Duration(milliseconds: 700));
      await checkFrame(
        await CineplayCodecs.snapshot(id, height: 45),
        80,
        45,
        0,
      );
      expect(await CineplayCodecs.snapshot(id, width: 4097), isNull);
    },
  );
  test('native local files support PNG capture and frame stepping', () async {
    final (_, id) = await player('$folder/vfr.mp4', fail: false);
    await checkFrame(
      await CineplayCodecs.snapshot(id, width: 64, height: 36),
      64,
      36,
      2,
    );
    expect(
      await CineplayCodecs.stepTarget(id, const Duration(milliseconds: 500), 1),
      const Duration(milliseconds: 900),
    );
  });
  test(
    'audio can be disabled and restored while video remains available',
    () async {
      final (platform, id) = await player('$folder/multitrack.mkv');
      final tracks = await platform.getAudioTracks(id);
      expect(CineplayCodecs.disableAudio(id), isTrue);
      expect(
        (await platform.getAudioTracks(id)).where((t) => t.isSelected),
        isEmpty,
      );
      await platform.seekTo(id, const Duration(milliseconds: 1400));
      await checkFrame(await CineplayCodecs.snapshot(id), 160, 90, 2);
      await platform.selectAudioTrack(id, tracks.last.id);
      expect((await platform.getAudioTracks(id)).last.isSelected, isTrue);
      await platform.seekTo(id, const Duration(milliseconds: 100));
      await checkFrame(await CineplayCodecs.snapshot(id), 160, 90, 0);
    },
  );
  test(
    'production controller serializes repeated steps and cancels on dispose',
    () async {
      final previous = VideoPlayerPlatform.instance;
      final platform = CineplayCodecs(_Host(true));
      VideoPlayerPlatform.instance = platform;
      addTearDown(() => VideoPlayerPlatform.instance = previous);
      final controller = VideoPlayerController.file(File('$folder/vfr.mp4'));
      await controller.initialize();
      await controller.seekTo(const Duration(milliseconds: 500));
      await Future.wait([controller.stepFrames(1), controller.stepFrames(1)]);
      expect(controller.value.position, const Duration(milliseconds: 1300));
      await checkFrame(await controller.captureFramePng(width: 80), 80, 45, 2);
      await controller.stepFrames(-2);
      expect(controller.value.position, const Duration(milliseconds: 500));
      await checkFrame(await controller.captureFramePng(width: 80), 80, 45, 0);
      final file = File('$folder/../caption.srt');
      expect(await controller.setExternalSubtitle(file.uri), isTrue);
      expect(controller.value.caption.text, 'Hello');
      final captions = await Directory.systemTemp.createTemp('cineplay-cues');
      addTearDown(() => captions.delete(recursive: true));
      final vtt = await File(
        '${captions.path}/selected.vtt',
      ).writeAsString('WEBVTT\n\n00:00:00.050 --> 00:00:01.950\nWorld\n');
      expect(await controller.setExternalSubtitle(vtt.uri), isTrue);
      expect(controller.value.caption.text, 'World');
      expect(
        await controller.setExternalSubtitle(
          Uri.parse('https://example.com/movie.srt'),
        ),
        isFalse,
      );
      await controller.setExternalSubtitle(null);
      expect(controller.value.caption.text, isEmpty);
      final pending = controller.stepFrames(1);
      await Future<void>.delayed(Duration.zero);
      await controller.dispose();
      await pending;
      expect(controller.value.position, const Duration(milliseconds: 500));
    },
  );

  test('pixel aspect and rotation precede snapshot scaling', () async {
    final (_, wide) = await player('$folder/anamorphic.mp4');
    await checkFrame(await CineplayCodecs.snapshot(wide, width: 80), 80, 60, 0);
    final (_, rotated) = await player('$folder/../rotated.mp4');
    await checkFrame(
      await CineplayCodecs.snapshot(rotated, height: 80),
      45,
      80,
      0,
    );
  });

  test(
    'seeking to the end while paused displays the last decoded frame',
    () async {
      final (platform, id) = await player('$folder/libx264.mp4');
      await platform.seekTo(id, const Duration(seconds: 2));
      await checkFrame(await CineplayCodecs.snapshot(id), 160, 90, 2);
    },
  );
  test(
    'late codec rejection resumes at the last position with one initialization',
    () async {
      final host = _Host(false);
      final previous = VideoPlayerPlatform.instance;
      final platform = CineplayCodecs(host);
      VideoPlayerPlatform.instance = platform;
      addTearDown(() => VideoPlayerPlatform.instance = previous);
      final id = await platform.createWithOptions(
        VideoCreationOptions(
          dataSource: DataSource(
            sourceType: DataSourceType.file,
            uri: File('$folder/vfr.mp4').uri.toString(),
          ),
          viewType: VideoViewType.textureView,
        ),
      );
      addTearDown(() => platform.dispose(id));
      final events = <VideoEventType>[];
      final resumed = Completer<void>();
      platform.videoEventsFor(id).listen((e) {
        events.add(e.eventType);
        if (e.eventType == VideoEventType.bufferingEnd) resumed.complete();
      });
      host.events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          size: const ui.Size(160, 90),
          duration: const Duration(milliseconds: 2600),
        ),
      );
      final at = await platform.getPosition(id);
      host.events.addError(
        PlatformException(
          code: 'VideoError',
          message: 'MediaCodecVideoDecoderException',
        ),
      );
      await resumed.future.timeout(const Duration(seconds: 5));
      expect(events, [
        VideoEventType.initialized,
        VideoEventType.bufferingStart,
        VideoEventType.bufferingEnd,
      ]);
      expect(await platform.getPosition(id), at);
      await checkFrame(await CineplayCodecs.snapshot(id), 160, 90, 2);
    },
  );
}
