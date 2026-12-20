import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

/// Add video_player and cineplay_linux to your app. Flutter registers the
/// Linux backend automatically when it starts the engine.
class LinuxVideo extends StatefulWidget {
  const LinuxVideo({super.key});

  @override
  State<LinuxVideo> createState() => _LinuxVideoState();
}

class _LinuxVideoState extends State<LinuxVideo> {
  final player = VideoPlayerController.networkUrl(
    Uri.parse(
      'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    ),
  );
  late final Future<void> ready = player.initialize();

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('Video unavailable');
      if (snapshot.connectionState != ConnectionState.done) {
        return const Text('Loading video…');
      }
      return GestureDetector(
        onTap: () => player.value.isPlaying ? player.pause() : player.play(),
        child: AspectRatio(
          aspectRatio: player.value.aspectRatio,
          child: VideoPlayer(player),
        ),
      );
    },
  );
}
