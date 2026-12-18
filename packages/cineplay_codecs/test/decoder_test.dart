import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cineplay_codecs/src/session.dart';
import 'package:cineplay_codecs/src/bindings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  final folder = Platform.environment['CINEPLAY_FIXTURES'];
  if (folder == null) return;
  for (final file in Directory(folder).listSync().whereType<File>()) {
    test('decode ${file.uri.pathSegments.last}', () async {
      final events = StreamController<VideoEvent>();
      final audio = RegExp(
        r'\.(m4a|ogg|mp3|ac3|eac3|flac|wav|mka|wv)$',
      ).hasMatch(file.path);
      for (final t in audio ? <int>[] : [0, 1400]) {
        final session = Session(
          file.uri,
          events,
          width: 96,
          start: Duration(milliseconds: t),
        );
        await session.open();
        expect(session.image.value, isNotNull, reason: "timestamp=$t");
        final image = session.image.value!;
        expect(image.width, 96);
        final pixels = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(pixels!.getUint8(t == 0 ? 0 : 2), greaterThan(160));
        session.dispose();
      }
      final s = Session(file.uri, events);
      final ready = Completer<VideoEvent>();
      final errors = <Object>[];
      events.stream.listen(
        (event) {
          if (event.eventType == VideoEventType.initialized) {
            ready.complete(event);
          }
        },
        onError: (Object error) {
          if (!ready.isCompleted) ready.completeError(error);
          errors.add(error);
        },
      );
      final done = s.open();
      try {
        expect(
          (await ready.future).duration!.inMilliseconds,
          greaterThan(1800),
        );
        if (audio) expect(s.tracks, isNotEmpty);
        s.set(Field.volume, 0);
        s.set(Field.play, 1);
        for (
          int i = 0;
          i < 80 && s.position.inMilliseconds <= 40 && errors.isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(errors, isEmpty);
        expect(s.position.inMilliseconds, greaterThan(40));
        s.set(Field.play, 0);
        s.set(Field.seek, 1300000);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(s.position.inMilliseconds, closeTo(1300, 40));
      } finally {
        s.dispose();
        await done;
        await events.close();
      }
    });
  }
}
