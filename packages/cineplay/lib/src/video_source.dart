import 'package:flutter/foundation.dart';
import 'package:cineplay/video_player.dart';

import 'video_controller_factory.dart';

enum CineplaySourceKind { network, file, asset }

/// A platform-neutral description of media consumed by [Cineplay].
///
/// A file source can be described on every platform, but its built-in
/// controller factory is unavailable on the web. Web applications should use
/// a network/asset source or inject a controller/controller builder.
class CineplaySource {
  const CineplaySource.network(
    this.location, {
    this.httpHeaders = const {},
    this.closedCaptionFile,
    this.videoPlayerOptions,
  }) : kind = CineplaySourceKind.network,
       package = null;

  const CineplaySource.file(
    this.location, {
    this.httpHeaders = const {},
    this.closedCaptionFile,
    this.videoPlayerOptions,
  }) : kind = CineplaySourceKind.file,
       package = null;

  const CineplaySource.asset(
    this.location, {
    this.package,
    this.closedCaptionFile,
    this.videoPlayerOptions,
  }) : kind = CineplaySourceKind.asset,
       httpHeaders = const {};

  factory CineplaySource.uri(
    Uri uri, {
    Map<String, String> httpHeaders = const {},
    Future<ClosedCaptionFile>? closedCaptionFile,
    VideoPlayerOptions? videoPlayerOptions,
  }) => uri.scheme == 'file'
      ? CineplaySource.file(
          uri.toFilePath(),
          httpHeaders: httpHeaders,
          closedCaptionFile: closedCaptionFile,
          videoPlayerOptions: videoPlayerOptions,
        )
      : CineplaySource.network(
          uri.toString(),
          httpHeaders: httpHeaders,
          closedCaptionFile: closedCaptionFile,
          videoPlayerOptions: videoPlayerOptions,
        );

  final CineplaySourceKind kind;
  final String location;
  final String? package;

  /// Headers used for controller creation.
  ///
  /// Treat this map as immutable after constructing the source. Controller
  /// creation takes an unmodifiable snapshot before handing it to a backend.
  final Map<String, String> httpHeaders;
  final Future<ClosedCaptionFile>? closedCaptionFile;
  final VideoPlayerOptions? videoPlayerOptions;

  String? get thumbnailLocation => switch (kind) {
    CineplaySourceKind.network || CineplaySourceKind.file => location,
    CineplaySourceKind.asset => null,
  };

  /// Creates the official video_player controller for this source.
  ///
  /// [videoPlayerOptionsOverride] is used by [Cineplay] when it needs
  /// to own app lifecycle behavior. Direct callers normally leave it null.
  VideoPlayerController createController({
    VideoPlayerOptions? videoPlayerOptionsOverride,
  }) {
    final options =
        videoPlayerOptionsOverride ??
        videoPlayerOptions ??
        VideoPlayerOptions(mixWithOthers: true);
    final headers = Map<String, String>.unmodifiable(httpHeaders);
    return switch (kind) {
      CineplaySourceKind.network => VideoPlayerController.networkUrl(
        Uri.parse(location),
        httpHeaders: headers,
        closedCaptionFile: closedCaptionFile,
        videoPlayerOptions: options,
      ),
      CineplaySourceKind.file => createFileVideoController(
        path: location,
        httpHeaders: headers,
        closedCaptionFile: closedCaptionFile,
        videoPlayerOptions: options,
      ),
      CineplaySourceKind.asset => VideoPlayerController.asset(
        location,
        package: package,
        closedCaptionFile: closedCaptionFile,
        videoPlayerOptions: options,
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CineplaySource &&
          kind == other.kind &&
          location == other.location &&
          package == other.package &&
          mapEquals(httpHeaders, other.httpHeaders) &&
          identical(closedCaptionFile, other.closedCaptionFile) &&
          identical(videoPlayerOptions, other.videoPlayerOptions);

  @override
  int get hashCode => Object.hash(
    kind,
    location,
    package,
    Object.hashAllUnordered(
      httpHeaders.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
    identityHashCode(closedCaptionFile),
    identityHashCode(videoPlayerOptions),
  );
}

/// Compatibility name for [CineplaySourceKind].
typedef FVideoSourceKind = CineplaySourceKind;

/// Compatibility name for [CineplaySource].
typedef FVideoSource = CineplaySource;
