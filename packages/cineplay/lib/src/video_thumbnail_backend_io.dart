import 'dart:io';

import 'package:flutter/services.dart';

import 'video_source.dart';

const _thumbnailChannel = MethodChannel('cineplay/thumbnail');

Future<Uint8List?> generateThumbnail({
  required CineplaySource source,
  required Duration position,
  required int maxWidth,
  required int quality,
}) async {
  if (source.kind == CineplaySourceKind.asset ||
      source.httpHeaders.isNotEmpty) {
    return Future<Uint8List?>.value();
  }

  if (!Platform.isAndroid &&
      !Platform.isIOS &&
      !Platform.isMacOS &&
      !Platform.isWindows) {
    return null;
  }

  final network = source.kind == CineplaySourceKind.network;
  if (network && Platform.isWindows) return null;
  if (Platform.isWindows && position > Duration.zero) return null;

  try {
    return await _thumbnailChannel
        .invokeMethod<Uint8List>('saveThumbnailToBytes', {
          'srcFile': source.location,
          'srcFileUri': network,
          'width': maxWidth,
          'height': (maxWidth * 9 / 16).round(),
          'quality': quality,
          'atUs': position.inMicroseconds,
        });
  } on Object {
    // A missing platform codec, an inaccessible URI, or an unsupported format
    // must not interrupt seeking. Hosts can inject a source-specific provider.
    return null;
  }
}
