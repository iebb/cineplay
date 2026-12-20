import 'dart:io';

import 'package:cineplay_codecs/cineplay_codecs.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

/// Call once before creating controllers in each Flutter engine.
void startApp(Widget app) {
  WidgetsFlutterBinding.ensureInitialized();
  CineplayCodecs.install();
  runApp(app);
}

/// Save a PNG of the frame after the current one in a local video.
Future<void> saveNextFrame(File video, File output) async {
  final controller = VideoPlayerController.file(video);
  try {
    await controller.initialize();
    await controller.stepFrames(1);
    final bytes = await controller.captureFramePng(width: 640);
    if (bytes == null) throw StateError('Frame unavailable');
    await output.writeAsBytes(bytes);
  } finally {
    await controller.dispose();
  }
}
