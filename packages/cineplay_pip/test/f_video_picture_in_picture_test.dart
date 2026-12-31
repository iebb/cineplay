import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cineplay_pip/cineplay_pip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(CineplayPictureInPicture.debugClearSessions);
  tearDown(FVideoPictureInPicture.debugClearSessions);

  test('native PiP starts by URI on a single platform channel', () async {
    const channel = MethodChannel('cineplay/picture_in_picture');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    final uri = Uri.parse('file:///sample.mp4');
    expect(await FVideoPictureInPicture.isSupported(), isTrue);
    expect(
      await CineplayPictureInPicture.start(
        id: 'uri-session',
        uri: uri,
        position: const Duration(seconds: 4),
        speed: 1,
        volume: 0.7,
        muted: false,
        playing: true,
        videoSize: const Size(320, 180),
      ),
      isTrue,
    );
    expect(calls.map((c) => c.method), [
      'isSupported',
      'prepare',
      'startPrepared',
    ]);
    expect(calls[1].arguments['url'], uri.toString());
    expect(calls[1].arguments.containsKey('playerId'), isFalse);
  });

  test('restore snapshot is routed once to its registered session', () async {
    var restoreCalls = 0;
    FVideoPictureInPictureSnapshot? restoredSnapshot;
    FVideoPictureInPicture.debugRegisterSession(
      id: 'video-1',
      onRestoreRequested: (snapshot) {
        restoreCalls++;
        restoredSnapshot = snapshot;
        return true;
      },
    );
    const call = MethodCall('restoreRequested', {
      'id': 'video-1',
      'positionMs': 12345.4,
      'playing': false,
      'speed': 1.5,
      'volume': 0.37,
      'muted': true,
    });

    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {'id': 'retired-session'}),
      ),
      isFalse,
    );
    expect(restoreCalls, 0);
    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(call),
      isTrue,
    );
    expect(restoreCalls, 1);
    expect(restoredSnapshot?.position, const Duration(milliseconds: 12345));
    expect(restoredSnapshot?.playing, isFalse);
    expect(restoredSnapshot?.speed, 1.5);
    expect(restoredSnapshot?.volume, 0.37);
    expect(restoredSnapshot?.muted, isTrue);

    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(call),
      isFalse,
      reason: 'one native PiP session can restore only one route',
    );
    expect(restoreCalls, 1);
  });

  test('didStop waits for cleanup and consumes the session once', () async {
    final cleanupGate = Completer<void>();
    final events = <String>[];
    Duration? stoppedPosition;
    FVideoPictureInPicture.debugRegisterSession(
      id: 'video-2',
      onStop: (position) async {
        events.add('cleanup-start');
        stoppedPosition = position;
        await cleanupGate.future;
        events.add('cleanup-end');
      },
    );
    const call = MethodCall('didStop', {'id': 'video-2', 'positionMs': 45678});

    await FVideoPictureInPicture.debugHandleNativeCallback(
      const MethodCall('didStop', {'id': 'retired-session'}),
    );
    expect(events, isEmpty, reason: 'a callback from another session is stale');

    final stopping = FVideoPictureInPicture.debugHandleNativeCallback(call);
    await Future<void>.delayed(Duration.zero);
    expect(events, ['cleanup-start']);
    expect(stoppedPosition, const Duration(milliseconds: 45678));
    cleanupGate.complete();
    await stopping;
    expect(events, ['cleanup-start', 'cleanup-end']);

    await FVideoPictureInPicture.debugHandleNativeCallback(call);
    expect(events, ['cleanup-start', 'cleanup-end']);
  });

  test('invalid snapshots are safe and callback failures are denied', () async {
    FVideoPictureInPictureSnapshot? snapshot;
    FVideoPictureInPicture.debugRegisterSession(
      id: 'video-3',
      onRestoreRequested: (value) {
        snapshot = value;
        throw StateError('route is unavailable');
      },
    );

    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {
          'id': 'video-3',
          'positionMs': -10,
          'playing': 'invalid',
          'speed': double.nan,
          'volume': double.nan,
          'muted': 1,
        }),
      ),
      isFalse,
    );
    expect(snapshot?.position, Duration.zero);
    expect(snapshot?.playing, isTrue);
    expect(snapshot?.speed, 1.0);
    expect(snapshot?.volume, 1.0);
    expect(snapshot?.muted, isFalse);
  });

  test(
    'snapshot volume is normalized and supports legacy mute-only data',
    () async {
      final snapshots = <FVideoPictureInPictureSnapshot>[];
      FVideoPictureInPicture.debugRegisterSession(
        id: 'normalized-volume',
        onRestoreRequested: (snapshot) {
          snapshots.add(snapshot);
          return true;
        },
      );
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {
          'id': 'normalized-volume',
          'volume': 2.5,
          'muted': false,
        }),
      );
      FVideoPictureInPicture.debugRegisterSession(
        id: 'legacy-muted',
        onRestoreRequested: (snapshot) {
          snapshots.add(snapshot);
          return true;
        },
      );
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {
          'id': 'legacy-muted',
          'muted': true,
        }),
      );

      expect(snapshots[0].volume, 1.0);
      expect(snapshots[0].muted, isFalse);
      expect(snapshots[1].volume, 0.0);
      expect(snapshots[1].muted, isTrue);
    },
  );

  test('missing and stopped sessions reject restore', () async {
    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {'id': 'missing'}),
      ),
      isFalse,
    );

    FVideoPictureInPicture.debugRegisterSession(id: 'video-4');
    await FVideoPictureInPicture.debugHandleNativeCallback(
      const MethodCall('didStop', {'id': 'video-4'}),
    );
    expect(
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('restoreRequested', {'id': 'video-4'}),
      ),
      isFalse,
    );
  });

  test(
    'Android enter, actions, restore, and dismissal retain one session',
    () async {
      final events = <String>[];
      final snapshots = <FVideoPictureInPictureSnapshot>[];
      final actions = <FVideoPictureInPictureAction>[];
      FVideoPictureInPicture.debugRegisterSession(
        id: 'android-video',
        onEntered: (snapshot) {
          events.add('entered');
          snapshots.add(snapshot);
        },
        onRestored: (snapshot) {
          events.add('restored');
          snapshots.add(snapshot);
        },
        onActionRequested: (action) {
          events.add('action');
          actions.add(action);
        },
        onStop: (_) => events.add('stopped'),
      );
      const started = MethodCall('didStart', {
        'id': 'android-video',
        'positionMs': 1200,
        'playing': true,
        'speed': 1.25,
        'volume': 0.62,
        'muted': false,
      });

      await FVideoPictureInPicture.debugHandleNativeCallback(started);
      await FVideoPictureInPicture.debugHandleNativeCallback(started);
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('actionRequested', {
          'id': 'android-video',
          'action': 'pause',
        }),
      );
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('didRestore', {
          'id': 'android-video',
          'positionMs': 2400,
          'playing': false,
          'speed': 1.25,
          'volume': 0.48,
          'muted': false,
        }),
      );
      await FVideoPictureInPicture.debugHandleNativeCallback(started);
      await FVideoPictureInPicture.debugHandleNativeCallback(
        const MethodCall('didStop', {
          'id': 'android-video',
          'positionMs': 3600,
        }),
      );

      expect(events, ['entered', 'action', 'restored', 'entered', 'stopped']);
      expect(actions, [FVideoPictureInPictureAction.pause]);
      expect(snapshots[0].position, const Duration(milliseconds: 1200));
      expect(snapshots[1].position, const Duration(milliseconds: 2400));
      expect(snapshots[0].volume, 0.62);
      expect(snapshots[1].volume, 0.48);

      await FVideoPictureInPicture.debugHandleNativeCallback(started);
      expect(events, ['entered', 'action', 'restored', 'entered', 'stopped']);
    },
  );
}
