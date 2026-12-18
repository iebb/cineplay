import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cineplay/cineplay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a missed native frame preserves the request and custom provider priority',
    () async {
      const request = FVideoThumbnailRequest(
        source: FVideoSource.file('/clip.mkv'),
        position: Duration(milliseconds: 1450),
        maxWidth: 270,
      );
      addTearDown(() {
        FVideoThumbnail.fallbackProvider = null;
        FVideoThumbnail.platformProvider = null;
      });
      var calls = 0;
      FVideoThumbnail.fallbackProvider = (r) async {
        calls++;
        expect(r, same(request));
        return Uint8List.fromList([7]);
      };
      expect(await FVideoThumbnail.generateRequest(request), [7]);
      FVideoThumbnail.platformProvider = (_) async => Uint8List.fromList([8]);
      expect(await FVideoThumbnail.generateRequest(request), [8]);
      expect(calls, 1);
    },
  );

  test('thumbnail request validates reusable provider parameters', () {
    const request = FVideoThumbnailRequest(
      source: FVideoSource.network('https://example.invalid/video.mp4'),
      position: Duration(seconds: 12),
      maxWidth: 320,
      quality: 80,
    );

    expect(request.source.location, endsWith('video.mp4'));
    expect(request.position, const Duration(seconds: 12));
    expect(request.maxWidth, 320);
    expect(request.quality, 80);
  });

  test('legacy API recognizes Windows drive paths as native files', () async {
    const channel = MethodChannel('cineplay/thumbnail');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? received;
    messenger.setMockMethodCallHandler(channel, (call) async {
      received = call;
      return Uint8List.fromList(const [1, 2, 3]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final bytes = await FVideoThumbnail.generate(
      source: r'C:\media\clip.mp4',
      position: Duration.zero,
    );

    if (Platform.isLinux) {
      expect(bytes, isNull);
      expect(received, isNull);
      return;
    }
    expect(bytes, Uint8List.fromList(const [1, 2, 3]));
    expect(received?.method, 'saveThumbnailToBytes');
    expect(received?.arguments['srcFile'], r'C:\media\clip.mp4');
    expect(received?.arguments['srcFileUri'], isFalse);
  });

  test(
    'native previews pass microseconds and skip authenticated sources',
    () async {
      const channel = MethodChannel('cineplay/thumbnail');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await FVideoThumbnail.generateRequest(
        const FVideoThumbnailRequest(
          source: FVideoSource.network(
            'https://example.invalid/clip.mp4',
            httpHeaders: {'X-Test': 'private'},
          ),
          position: Duration.zero,
        ),
      );
      expect(calls, isEmpty);
      await FVideoThumbnail.generate(
        source: 'https://example.invalid/clip.mp4',
        position: const Duration(microseconds: 1234567),
        maxWidth: 160,
        quality: 81,
      );
      if (Platform.isWindows || Platform.isLinux) {
        expect(calls, isEmpty);
      } else {
        expect(calls.single.arguments, {
          'srcFile': 'https://example.invalid/clip.mp4',
          'srcFileUri': true,
          'atUs': 1234567,
          'width': 160,
          'height': 90,
          'quality': 81,
        });
      }
    },
  );

  test('platform provider serves valid requests only', () async {
    final requests = <FVideoThumbnailRequest>[];
    FVideoThumbnail.platformProvider = (request) async {
      requests.add(request);
      return Uint8List.fromList(const [9]);
    };
    addTearDown(() => FVideoThumbnail.platformProvider = null);

    final bytes = await FVideoThumbnail.generate(
      source: '/media/clip.mp4',
      position: const Duration(seconds: 3),
      maxWidth: 120,
    );

    expect(bytes, Uint8List.fromList(const [9]));
    expect(requests.single.source.location, '/media/clip.mp4');
    expect(requests.single.position, const Duration(seconds: 3));
    expect(requests.single.maxWidth, 120);
    expect(
      () => FVideoThumbnail.generateRequest(
        const FVideoThumbnailRequest(
          source: FVideoSource.file('/media/clip.mp4'),
          position: Duration(seconds: -1),
        ),
      ),
      throwsArgumentError,
    );
    expect(requests, hasLength(1));
  });

  test('thumbnail request rejects invalid release-mode parameters', () {
    expect(
      () => FVideoThumbnail.generateRequest(
        const FVideoThumbnailRequest(
          source: FVideoSource.asset('video.mp4'),
          position: Duration(seconds: -1),
        ),
      ),
      throwsArgumentError,
    );
  });
}
