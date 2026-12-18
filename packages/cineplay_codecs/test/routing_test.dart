import 'dart:async';
import 'dart:io';

import 'package:cineplay_codecs/cineplay_codecs.dart';
import 'package:cineplay_codecs/src/input.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Host extends VideoPlayerPlatform {
  final events = StreamController<VideoEvent>();
  final released = <int>[];
  @override
  Future<int> createWithOptions(VideoCreationOptions options) async => 87;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> dispose(int playerId) async {
    released.add(playerId);
  }
}

VideoCreationOptions options(Uri uri) => VideoCreationOptions(
  dataSource: DataSource(
    sourceType: DataSourceType.network,
    uri: uri.toString(),
  ),
  viewType: VideoViewType.textureView,
);

void main() {
  test('remote URIs, userinfo and nonlocal files never reach libav', () {
    for (final source in [
      'https://example.com/clip.mkv',
      'http://foo@127.0.0.1:88/video',
      'file://remote/share/test',
      'http://localhost:80/video',
      'data:,bytes',
    ]) {
      expect(supported(Uri.parse(source)), isFalse);
    }
  });
  test(
    'late native failure does not initialize the controller twice',
    () async {
      final host = _Host();
      final codecs = CineplayCodecs(host);
      final id = await codecs.createWithOptions(
        options(Uri.parse('http://127.0.0.1:1234/video.mp4')),
      );
      final error = PlatformException(code: 'native', message: 'failed');
      final check = expectLater(
        codecs.videoEventsFor(id),
        emitsInOrder([isA<VideoEvent>(), emitsError(same(error))]),
      );
      host.events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 2),
          size: const Size(32, 32),
        ),
      );
      host.events.addError(error);
      await check;
      await codecs.dispose(id);
      expect(host.released, [87]);
      await host.events.close();
    },
  );

  test('dispose during native cleanup cannot start another decoder', () async {
    final host = _Host();
    final codecs = CineplayCodecs(host);
    final id = await codecs.createWithOptions(
      options(Uri.parse('http://127.0.0.1:1234/video.mp4')),
    );
    final done = expectLater(codecs.videoEventsFor(id), emitsDone);
    host.events.addError(PlatformException(code: 'failed'));
    await Future<void>.microtask(() => codecs.dispose(id));
    await done;
    expect(host.released, [87]);
    await host.events.close();
  });

  final folder = Platform.environment['CINEPLAY_FIXTURES'];
  if (folder == null) return;
  test(
    'native failure switches once and reads only the requested loopback ranges',
    () async {
      final bytes = await File('$folder/multitrack.mkv').readAsBytes();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      int reads = 0;
      server.listen((request) async {
        final response = request.response;
        if (request.method == 'HEAD') {
          response.contentLength = bytes.length;
        } else {
          final range = request.headers.value(HttpHeaders.rangeHeader)!;
          final [first, last] = range
              .substring(6)
              .split('-')
              .map(int.parse)
              .toList();
          response.statusCode = 206;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $first-$last/${bytes.length}',
          );
          response.add(bytes.sublist(first, last + 1));
          reads++;
        }
        await response.close();
      });
      final uri = Uri.parse('http://127.0.0.1:${server.port}/video/1.mp4');
      final host = _Host();
      final previous = VideoPlayerPlatform.instance;
      addTearDown(() {
        VideoPlayerPlatform.instance = previous;
      });
      final codecs = CineplayCodecs(host);
      VideoPlayerPlatform.instance = codecs;
      final id = await codecs.createWithOptions(options(uri));
      addTearDown(() => codecs.dispose(id));
      host.events.addError(PlatformException(code: 'unsupported'));
      final first = await codecs.videoEventsFor(id).first;
      expect(first.size, const Size(160, 90));
      expect(host.released, [87]);
      expect(reads, greaterThan(0));
      final tracks = await codecs.getAudioTracks(id);
      expect(tracks, hasLength(2));
      expect(CineplayCodecs.chapters(id).map((e) => e.title), ['Red', 'Blue']);
      expect(
        CineplayCodecs.frameDuration(id),
        const Duration(milliseconds: 40),
      );
      expect(CineplayCodecs.subtitleTracks(id), hasLength(1));
      CineplayCodecs.selectSubtitle(
        id,
        CineplayCodecs.subtitleTracks(id).single.id,
      );
      await codecs.selectAudioTrack(id, tracks.last.id);
      await codecs.setVolume(id, 0);
      await codecs.play(id);
      for (
        int i = 0;
        i < 80 && (await codecs.getPosition(id)).inMilliseconds < 120;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect((await codecs.getPosition(id)).inMilliseconds, greaterThan(100));
      expect(await CineplayCodecs.snapshot(id), isNotEmpty);
      final preview = await CineplayCodecs.thumbnail(
        uri,
        const Duration(milliseconds: 1400),
      );
      expect(preview!.take(4), [137, 80, 78, 71]);
      await codecs.dispose(id);
      expect(host.released, [87]);
      await host.events.close();
    },
  );
}
