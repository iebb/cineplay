/// Portable controller types for Cineplay. Native builds use Flutter's
/// video_player types directly. Web builds control a browser video element.
library;

export 'package:video_player/video_player.dart'
    if (dart.library.js_interop) 'src/browser_player.dart';
