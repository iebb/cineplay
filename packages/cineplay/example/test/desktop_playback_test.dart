import 'dart:async';

import 'package:cineplay/cineplay.dart';
import 'package:cineplay_linux/cineplay_linux.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_win/video_player_win.dart';

import 'package:cineplay_example/example_sources.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  // Exercise the real Dart plugins and video_player controller. Only the
  // native decoder on the other end of each channel is simulated.
  for (final backend in [
    (channel: 'cineplay/linux', register: CineplayLinux.registerWith),
    (channel: 'video_player_win', register: WindowsVideoPlayer.registerWith),
  ]) {
    test('${backend.channel} plays the example network source', () async {
      final channel = MethodChannel(backend.channel);
      final calls = <String>[];
      String? opened;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'create':
            opened = call.arguments as String;
            Timer.run(() {
              messenger.handlePlatformMessage(
                channel.name,
                channel.codec.encodeMethodCall(
                  const MethodCall('ready', {
                    'id': 42,
                    'duration': 4000,
                    'width': 1280,
                    'height': 720,
                  }),
                ),
                null,
              );
            });
            return 42;
          case 'openVideo':
            opened = call.arguments['path'] as String;
            return {
              'textureId': 42,
              'duration': 4000,
              'videoWidth': 1280,
              'videoHeight': 720,
              'volume': 1.0,
            };
          case 'position':
          case 'getCurrentPosition':
            return 0;
          default:
            return true;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      backend.register();
      final controller = const FVideoSource.network(
        sampleVideo,
      ).createController();
      try {
        await controller.initialize().timeout(const Duration(seconds: 5));
        expect(opened, sampleVideo);
        expect(controller.value.isInitialized, isTrue);
        expect(controller.value.duration, const Duration(seconds: 4));
        await controller.play();
        await controller.pause();
      } finally {
        await controller.dispose();
      }
      expect(calls, containsAllInOrder(['play', 'pause', 'dispose']));
    });
  }
}
