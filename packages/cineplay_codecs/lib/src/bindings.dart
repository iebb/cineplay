import 'dart:ffi';

typedef Notify = Void Function(Int32, Int64, Int64);

enum Field {
  stop,
  play,
  loop,
  volume,
  speed,
  seek,
  position,
  audio,
  ack,
  input,
  subtitle,
  cueAck,
  steps,
  localFile,
}

@Native<
  Pointer<Void> Function(Pointer<NativeFunction<Notify>>, Int64, Int32, Int64)
>(symbol: 'cp_create')
external Pointer<Void> create(
  Pointer<NativeFunction<Notify>> notify,
  int length,
  int maxWidth,
  int start,
);
@Native<Void Function(Pointer<Void>)>(symbol: 'cp_run')
external void run(Pointer<Void> player);
@Native<Void Function(Pointer<Void>)>(symbol: 'cp_free')
external void release(Pointer<Void> player);
@Native<Void Function(Pointer<Void>, Int32, Int64)>(symbol: 'cp_set')
external void set(Pointer<Void> player, int field, int value);
@Native<Int64 Function(Pointer<Void>, Int32)>(symbol: 'cp_get')
external int get(Pointer<Void> player, int field);
@Native<Pointer<Uint8> Function(Pointer<Void>)>(symbol: 'cp_pixels')
external Pointer<Uint8> pixels(Pointer<Void> player);
@Native<Int32 Function(Pointer<Void>)>(symbol: 'cp_rotation')
external int rotation(Pointer<Void> player);
@Native<Void Function(Pointer<Void>, Pointer<Uint8>, Int32)>(
  symbol: 'cp_supply',
)
external void supply(Pointer<Void> player, Pointer<Uint8> data, int count);
@Native<Int64 Function(Pointer<Void>, Int32)>(symbol: 'cp_info')
external int info(Pointer<Void> player, int index);
@Native<Pointer<Char> Function(Pointer<Void>, Int32)>(symbol: 'cp_label')
external Pointer<Char> label(Pointer<Void> player, int index);
