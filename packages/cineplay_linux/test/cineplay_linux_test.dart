import 'package:cineplay_linux/cineplay_linux.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cineplay/linux');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late CineplayLinux player;

  setUp(() async {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'create' ? 42 : null;
    });
    player = CineplayLinux();
    await player.init();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  VideoCreationOptions source(
    String uri, {
    Map<String, String> headers = const {},
  }) => VideoCreationOptions(
    dataSource: DataSource(
      sourceType: uri.startsWith('file:')
          ? DataSourceType.file
          : DataSourceType.network,
      uri: uri,
      httpHeaders: headers,
    ),
    viewType: VideoViewType.textureView,
  );

  for (final uri in [
    'file:///tmp/my%20clip.mp4',
    'https://example.org/movie.mp4',
  ]) {
    test('opens and releases $uri', () async {
      final id = (await player.createWithOptions(source(uri)))!;
      expect(calls.last.arguments, uri);
      final ready = player.videoEventsFor(id).first;
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          const MethodCall('ready', {
            'id': 42,
            'width': 320,
            'height': 180,
            'duration': 2500,
          }),
        ),
        null,
      );
      final event = await ready;
      expect(event.size, const Size(320, 180));
      expect(event.duration, const Duration(milliseconds: 2500));
      await player.seekTo(id, const Duration(milliseconds: 300));
      expect(calls.last.arguments, [42, 300]);
      await player.dispose(id);
      expect(calls.map((call) => call.method), [
        'init',
        'create',
        'seek',
        'dispose',
      ]);
    });
  }

  test('rejects unsupported sources before calling GStreamer', () async {
    for (final options in [
      source('asset:movie.mp4'),
      source('https://example.org/video', headers: {'X-Test': '1'}),
    ]) {
      await expectLater(
        player.createWithOptions(options),
        throwsUnsupportedError,
      );
    }
    expect(calls.map((call) => call.method), ['init']);
  });
}
