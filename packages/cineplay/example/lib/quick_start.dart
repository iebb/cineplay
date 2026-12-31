import 'package:cineplay/cineplay.dart';
import 'package:flutter/widgets.dart';

void main() =>
    runApp(WidgetsApp(color: Color(0xFF101114), builder: buildPlayer));

Widget buildPlayer(BuildContext context, Widget? child) => const Center(
  child: AspectRatio(
    aspectRatio: 16 / 9,
    child: Cineplay(
      source: CineplaySource.network(
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      ),
      autoplay: false,
      autofocus: true,
    ),
  ),
);
