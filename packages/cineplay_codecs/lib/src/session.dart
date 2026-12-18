import 'dart:async';
import 'dart:ffi';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'bindings.dart' as native;
import 'bindings.dart' show Field;
import 'input.dart';

Future<void> _decode(int address) =>
    Isolate.run(() => native.run(Pointer<Void>.fromAddress(address)));

class Session {
  Session(Uri uri, this.events, {this.width = 0, this.start = Duration.zero})
    : input = Input(uri);

  final Input input;
  final StreamController<VideoEvent> events;
  final int width;
  final Duration start;
  final image = ValueNotifier<ui.Image?>(null);
  final _closed = Completer<void>();
  final _idle = Completer<void>();
  Pointer<Void> _p = nullptr;
  NativeCallable<native.Notify>? _callback;
  bool _disposed = false;
  bool _finished = false;
  bool _rendering = false;
  bool _reading = false;
  int rotation = 0;
  int selectedAudio = -1;
  int selectedSubtitle = -1;
  final subtitles = <({int id, String title, String language})>[];
  final caption = ValueNotifier('');
  final _cues = <({int start, int end, String text})>[];
  List<({Duration start, Duration end, String text})> external = const [];

  void refreshCaption() {
    if (_disposed) return;
    final at = position;
    if (external.isNotEmpty) {
      caption.value =
          external
              .where((cue) => cue.start <= at && at < cue.end)
              .firstOrNull
              ?.text ??
          '';
    } else if (selectedSubtitle >= 0) {
      final t = at.inMicroseconds;
      caption.value =
          _cues
              .where((cue) => cue.start <= t && t < cue.end)
              .firstOrNull
              ?.text ??
          '';
    }
  }

  void selectSubtitle(int id) {
    if (id != -1 && !subtitles.any((s) => s.id == id)) {
      throw ArgumentError.value(id);
    }
    selectedSubtitle = id;
    external = const [];
    _cues.clear();
    caption.value = '';
    set(Field.subtitle, id);
    set(Field.seek, position.inMicroseconds);
  }

  Duration frameDuration = Duration.zero;
  final tracks = <({int id, String title, String language})>[];
  final chapters = <({Duration position, String title})>[];

  void _metadata() {
    int info(int i) => native.info(_p, i);
    String label(int i) {
      final ptr = native.label(_p, i).cast<Utf8>();
      return ptr == nullptr
          ? ''
          : utf8.decode(
              ptr.cast<Uint8>().asTypedList(ptr.length),
              allowMalformed: true,
            );
    }

    selectedAudio = info(-4);
    frameDuration = Duration(microseconds: info(-3));
    for (int i = 0; i < info(-1); i++) {
      tracks.add((id: info(i), title: label(i), language: label(-1 - i)));
    }
    for (int i = 64; i < 64 + info(-5); i++) {
      subtitles.add((id: info(i), title: label(i), language: label(-1 - i)));
    }
    for (int i = 128; i < 128 + info(-2); i++) {
      chapters.add((
        position: Duration(microseconds: info(i)),
        title: label(i),
      ));
    }
  }

  Future<void> open() async {
    try {
      final size = await input.open().timeout(const Duration(seconds: 8));
      if (_disposed) return;
      if (size <= 0) throw const FormatException('Empty media');
      _callback = NativeCallable<native.Notify>.listener(_notify);
      _p = native.create(
        _callback!.nativeFunction,
        size,
        width,
        start.inMicroseconds,
      );
      if (_p == nullptr) throw StateError('Decoder unavailable');
      await _decode(_p.address);
      await _closed.future;
    } on Object {
      _fail();
    } finally {
      _finished = true;
      _callback?.close();
      if (_reading || _rendering) await _idle.future;
      if (_p != nullptr) native.release(_p);
      _p = nullptr;
      await input.close();
    }
  }

  void _unlock() {
    if (_finished && !_reading && !_rendering && !_idle.isCompleted) {
      _idle.complete();
    }
  }

  void _fail() {
    if (!_disposed && width == 0) {
      events.addError(
        PlatformException(
          code: 'decode',
          message: 'Unable to decode this media.',
        ),
      );
    }
  }

  void _notify(int event, int a, int b) {
    if (event == 5) {
      _closed.complete();
      return;
    }
    if (_disposed) return;
    switch (event) {
      case 0:
        unawaited(_read(a, b));
      case 1:
        _metadata();
        rotation = native.rotation(_p);
        events.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: Duration(microseconds: a),
            size: ui.Size((b >> 32).toDouble(), (b & 0xffffffff).toDouble()),
            rotationCorrection: rotation,
          ),
        );
      case 2:
        rotation = native.rotation(_p);
        _render(a, b);
      case 3:
        events.add(VideoEvent(eventType: VideoEventType.completed));
      case 4:
        _fail();
      case 6:
        final ptr = native.label(_p, -129).cast<Utf8>();
        final text = utf8
            .decode(
              ptr.cast<Uint8>().asTypedList(ptr.length),
              allowMalformed: true,
            )
            .replaceAll(RegExp(r'\{\\[^}]*\}|<[^>]*>'), '')
            .replaceAll(r'\N', '\n');
        if (_cues.length >= 64) _cues.removeAt(0);
        _cues.add((start: a, end: a + (b > 0 ? b : 3000000), text: text));
        set(Field.cueAck, 0);
        refreshCaption();
    }
  }

  Future<void> _read(int offset, int count) async {
    _reading = true;
    try {
      final data = await input
          .read(offset, count)
          .timeout(const Duration(seconds: 12));
      if (_disposed || _finished) return;
      if (data.isEmpty) throw const FormatException('Unexpected EOF');
      final bytes = malloc<Uint8>(data.length);
      bytes.asTypedList(data.length).setAll(0, data);
      native.supply(_p, bytes, data.length);
      malloc.free(bytes);
    } on Object {
      if (!_disposed && !_finished) native.supply(_p, nullptr, -1);
    } finally {
      _reading = false;
      _unlock();
    }
  }

  void _render(int w, int h) {
    _rendering = true;
    ui.decodeImageFromPixels(
      native.pixels(_p).asTypedList(w * h * 4),
      w,
      h,
      ui.PixelFormat.rgba8888,
      (next) {
        if (_disposed) {
          next.dispose();
        } else {
          final previous = image.value;
          image.value = next;
          refreshCaption();
          previous?.dispose();
        }
        _rendering = false;
        set(Field.ack, 0);
        _unlock();
      },
    );
  }

  void set(Field field, int value) {
    if (!_finished && !_disposed && _p != nullptr) {
      native.set(_p, field.index, value);
    }
  }

  Duration get position => _p == nullptr
      ? Duration.zero
      : Duration(microseconds: native.get(_p, Field.position.index));

  void dispose() {
    if (_disposed) return;
    set(Field.stop, 1);
    _disposed = true;
    image.value?.dispose();
    image.dispose();
    caption.dispose();
  }
}

Future<Uint8List?> png(ui.Image image, int rotation) async {
  ui.Image? rotated;
  try {
    if (rotation != 0) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final w = rotation == 180 ? image.width : image.height;
      final h = rotation == 180 ? image.height : image.width;
      canvas.translate(
        rotation == 270 ? 0 : w.toDouble(),
        rotation == 90 ? 0 : h.toDouble(),
      );
      canvas.rotate(rotation * 3.141592653589793 / 180);
      canvas.drawImage(image, ui.Offset.zero, ui.Paint());
      final picture = recorder.endRecording();
      rotated = await picture.toImage(w, h);
      picture.dispose();
    }
    return (await (rotated ?? image).toByteData(
      format: ui.ImageByteFormat.png,
    ))?.buffer.asUint8List();
  } finally {
    rotated?.dispose();
  }
}
