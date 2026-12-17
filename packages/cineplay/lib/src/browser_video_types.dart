import 'package:flutter/widgets.dart';

/// Browser counterparts of the controller types used by the player UI.
enum DataSourceType { network, asset, file, contentUri }

@immutable
class DurationRange {
  const DurationRange(this.start, this.end);
  final Duration start;
  final Duration end;
}

abstract class ClosedCaptionFile {
  List<Caption> get captions;
}

@immutable
class Caption {
  const Caption({
    required this.number,
    required this.start,
    required this.end,
    required this.text,
  });
  static const none = Caption(
    number: 0,
    start: Duration.zero,
    end: Duration.zero,
    text: '',
  );
  final int number;
  final Duration start;
  final Duration end;
  final String text;
}

@immutable
class VideoPlayerOptions {
  const VideoPlayerOptions({
    this.mixWithOthers = false,
    this.allowBackgroundPlayback = false,
    this.preventsDisplaySleepDuringVideoPlayback = true,
    this.webOptions,
    this.backBufferDurationMs,
  });
  final bool mixWithOthers;
  final bool allowBackgroundPlayback;
  final bool preventsDisplaySleepDuringVideoPlayback;
  final VideoPlayerWebOptions? webOptions;
  final int? backBufferDurationMs;
}

@immutable
class VideoPlayerWebOptions {
  const VideoPlayerWebOptions({
    this.allowRemotePlayback = true,
    this.allowContextMenu = true,
    this.controls = const VideoPlayerWebOptionsControls.disabled(),
    this.poster,
  });
  final bool allowRemotePlayback;
  final bool allowContextMenu;
  final VideoPlayerWebOptionsControls controls;
  final Uri? poster;
}

@immutable
class VideoPlayerWebOptionsControls {
  const VideoPlayerWebOptionsControls.enabled({
    this.allowDownload = true,
    this.allowFullscreen = true,
    this.allowPlaybackRate = true,
    this.allowPictureInPicture = true,
  }) : enabled = true;

  const VideoPlayerWebOptionsControls.disabled()
    : enabled = false,
      allowDownload = false,
      allowFullscreen = false,
      allowPlaybackRate = false,
      allowPictureInPicture = false;

  final bool enabled;
  final bool allowDownload;
  final bool allowFullscreen;
  final bool allowPlaybackRate;
  final bool allowPictureInPicture;

  String get controlsList => [
    if (!allowDownload) 'nodownload',
    if (!allowFullscreen) 'nofullscreen',
    if (!allowPlaybackRate) 'noplaybackrate',
  ].join(' ');
}

@immutable
class VideoPlayerValue {
  const VideoPlayerValue({
    required this.duration,
    this.position = Duration.zero,
    this.size = Size.zero,
    this.caption = Caption.none,
    this.buffered = const [],
    this.isInitialized = false,
    this.isPlaying = false,
    this.isCompleted = false,
    this.isBuffering = false,
    this.isLooping = false,
    this.volume = 1,
    this.playbackSpeed = 1,
    this.errorDescription,
  });
  const VideoPlayerValue.uninitialized() : this(duration: Duration.zero);
  const VideoPlayerValue.erroneous(String message)
    : this(duration: Duration.zero, errorDescription: message);

  final Duration duration;
  final Duration position;
  final Size size;
  final Caption caption;
  final List<DurationRange> buffered;
  final bool isInitialized;
  final bool isPlaying;
  final bool isCompleted;
  final bool isBuffering;
  final bool isLooping;
  final double volume;
  final double playbackSpeed;
  final String? errorDescription;
  bool get hasError => errorDescription != null;
  double get aspectRatio =>
      !isInitialized || size.isEmpty ? 1 : size.aspectRatio;

  VideoPlayerValue copyWith({
    Duration? duration,
    Duration? position,
    Size? size,
    Caption? caption,
    List<DurationRange>? buffered,
    bool? isInitialized,
    bool? isPlaying,
    bool? isCompleted,
    bool? isBuffering,
    bool? isLooping,
    double? volume,
    double? playbackSpeed,
    String? errorDescription,
  }) => VideoPlayerValue(
    duration: duration ?? this.duration,
    position: position ?? this.position,
    size: size ?? this.size,
    caption: caption ?? this.caption,
    buffered: buffered ?? this.buffered,
    isInitialized: isInitialized ?? this.isInitialized,
    isPlaying: isPlaying ?? this.isPlaying,
    isCompleted: isCompleted ?? this.isCompleted,
    isBuffering: isBuffering ?? this.isBuffering,
    isLooping: isLooping ?? this.isLooping,
    volume: volume ?? this.volume,
    playbackSpeed: playbackSpeed ?? this.playbackSpeed,
    errorDescription: errorDescription ?? this.errorDescription,
  );
}
