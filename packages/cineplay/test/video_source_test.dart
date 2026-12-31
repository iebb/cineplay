import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cineplay/cineplay.dart';
import 'package:cineplay/video_player.dart';

void main() {
  test('Cineplay and legacy APIs share constructors, enums and callbacks', () {
    const FVideoSource legacy = CineplaySource.asset('intro.mp4');
    const CineplaySource current = FVideoSource.asset('intro.mp4');
    expect(identical(legacy, current), isTrue);
    expect(legacy.kind, CineplaySourceKind.asset);
    expect(current.kind, FVideoSourceKind.asset);
    const FVideoPlayer player = Cineplay(source: legacy);
    expect(player.source, same(current));
    FVideoChromeBuilder legacyBuilder() =>
        (context, scope) => player;
    final builder = legacyBuilder();
    final CineplayChromeBuilder currentBuilder = builder;
    expect(currentBuilder, same(builder));
    expect(
      FVideoDesktopWindows.instance,
      same(CineplayDesktopWindows.instance),
    );
  });

  group('FVideoSource', () {
    test('network and asset controllers preserve the source type', () {
      final network = const FVideoSource.network(
        'https://media.example/video.mp4',
      ).createController();
      final asset = const FVideoSource.asset(
        'videos/intro.mp4',
      ).createController();
      addTearDown(network.dispose);
      addTearDown(asset.dispose);

      expect(network.dataSourceType, DataSourceType.network);
      expect(asset.dataSourceType, DataSourceType.asset);
    });

    test('file controllers are available only on native platforms', () {
      const source = FVideoSource.file('/tmp/video.mp4');
      if (kIsWeb) {
        expect(() => source.createController(), throwsUnsupportedError);
      } else {
        final controller = source.createController();
        addTearDown(controller.dispose);
        expect(controller.dataSourceType, DataSourceType.file);
      }
    });

    if (kIsWeb) {
      test('browser decodes, seeks, plays and pauses a local clip', () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final controller = const FVideoSource.network(_clip).createController();
        addTearDown(controller.dispose);
        await controller.initialize();
        expect(controller.value.size.width, 16);
        expect(controller.value.duration, const Duration(seconds: 2));
        await controller.setLooping(true);
        await controller.setVolume(0);
        await controller.setPlaybackSpeed(1.5);
        await controller.seekTo(const Duration(milliseconds: 500));
        expect(controller.value.position.inMilliseconds, closeTo(500, 5));
        expect(controller.value.isLooping, isTrue);
        expect(controller.value.volume, 0);
        expect(controller.value.playbackSpeed, 1.5);
        await controller.play();
        expect(controller.value.isPlaying, isTrue);
        await controller.pause();
        expect(controller.value.isPlaying, isFalse);
      });

      test('bad browser media reports an error and can be disposed', () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final controller = const FVideoSource.network(
          'data:video/webm;base64,AA==',
        ).createController();
        addTearDown(controller.dispose);
        await expectLater(controller.initialize(), throwsStateError);
        expect(controller.value.hasError, isTrue);
      });

      test('web bypasses native windows and thumbnail plugins', () async {
        expect(fVideoSupportsDesktopVideoWindows, isFalse);
        expect(await FVideoDesktopWindows.initialize(const []), isNull);
        expect(
          await FVideoThumbnail.generate(
            source: 'https://media.example/video.mp4',
            position: Duration.zero,
          ),
          isNull,
        );
      });
    }

    test('network source retains request and playback configuration', () {
      final captions = Future<ClosedCaptionFile>.value(
        _EmptyClosedCaptionFile(),
      );
      final options = VideoPlayerOptions(mixWithOthers: false);
      final source = FVideoSource.network(
        'https://media.example/video.mp4',
        httpHeaders: const {'Authorization': 'Bearer test-token'},
        closedCaptionFile: captions,
        videoPlayerOptions: options,
      );

      expect(source.kind, FVideoSourceKind.network);
      expect(source.location, 'https://media.example/video.mp4');
      expect(source.thumbnailLocation, source.location);
      expect(source.httpHeaders, {'Authorization': 'Bearer test-token'});
      expect(source.closedCaptionFile, same(captions));
      expect(source.videoPlayerOptions, same(options));
    });

    test('asset source retains package and has no thumbnail location', () {
      const source = FVideoSource.asset(
        'videos/intro.mp4',
        package: 'feature_assets',
      );

      expect(source.kind, FVideoSourceKind.asset);
      expect(source.package, 'feature_assets');
      expect(source.thumbnailLocation, isNull);
    });

    test('URI factory distinguishes file and remote sources', () {
      final fileUri = Uri.file('/tmp/My Video.mp4');
      final file = FVideoSource.uri(fileUri);
      final remote = FVideoSource.uri(
        Uri.parse('https://media.example/video.mp4?quality=high'),
        httpHeaders: const {'X-Playback-Token': 'test'},
      );

      expect(file.kind, FVideoSourceKind.file);
      expect(file.location, fileUri.toFilePath());
      expect(remote.kind, FVideoSourceKind.network);
      expect(remote.location, 'https://media.example/video.mp4?quality=high');
      expect(remote.httpHeaders, {'X-Playback-Token': 'test'});
    });

    test('equivalent sources compare equally regardless of header order', () {
      const first = FVideoSource.network(
        'https://media.example/video.mp4',
        httpHeaders: {'A': '1', 'B': '2'},
      );
      const second = FVideoSource.network(
        'https://media.example/video.mp4',
        httpHeaders: {'B': '2', 'A': '1'},
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(
        first,
        isNot(const FVideoSource.network('https://media.example/other.mp4')),
      );
    });
  });
}

class _EmptyClosedCaptionFile extends ClosedCaptionFile {
  @override
  List<Caption> get captions => const [];
}

// Four black VP8 frames, generated locally to exercise the browser decoder
// without a remote media server. ffmpeg -f lavfi -i color=black:s=16x16:r=2:d=2
// -c:v libvpx -map_metadata -1 -flags:v +bitexact -fflags +bitexact clip.webm
const _clip =
    'data:video/webm;base64,'
    'GkXfo59ChoEBQveBAULygQRC84EIQoKEd2VibUKHgQJChYECGFOAZwEAAAAAAAHwEU2bdLpN'
    'u4tTq4QVSalmU6yBoU27i1OrhBZUrmtTrIHGTbuMU6uEElTDZ1OsggETTbuMU6uEHFO7a1Os'
    'ggHa7AEAAAAAAABZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAVSalmoCrX'
    'sYMPQkBNgIRMYXZmV0GETGF2ZkSJiECfQAAAAAAAFlSua8iuAQAAAAAAAD/XgQFzxYgAAAAA'
    'AAAAAZyBACK1nIN1bmSIgQCGhVZfVlA4g4EBI+ODhB3NZQDgkLCBELqBEJqBAlWwhFW5gQES'
    'VMNn0HNzzWPAi2PFiAAAAAAAAAABZ8iYRaOHRU5DT0RFUkSHi0xhdmMgbGlidnB4Z8ihRaOI'
    'RFVSQVRJT05Eh5MwMDowMDowMi4wMDAwMDAwMDAAH0O2de3ngQCjo4EAAIAQAgCdASoQABAA'
    'AEcIhYWIhYSIAgIADA1gAP7/q1CAo5WBAfQAsQEABRCsABgAGFgv9AAIAACjlYED6ACxAQAF'
    'EKwAGAAYWC/0AAgAAKOVgQXcALEBAAUQrAAYABhYL/QACAAAHFO7a5G7j7OBALeK94EB8YIB'
    'aPCBAw==';
