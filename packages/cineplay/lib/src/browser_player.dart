import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

import 'browser_video_types.dart';

export 'browser_video_types.dart';

@JS('document.createElement')
external _Video _createVideo(String tag);

extension type _Container(JSObject _) implements JSObject {
  external void appendChild(_Video child);
}

extension type _Ranges(JSObject _) implements JSObject {
  external int get length;
  external double start(int index);
  external double end(int index);
}

extension type _Event(JSObject _) implements JSObject {
  external String get type;
  external void preventDefault();
}

extension type _Video(JSObject _) implements JSObject {
  external set src(String source);
  external double get duration;
  external double get currentTime;
  external set currentTime(double seconds);
  external bool get paused;
  external bool get ended;
  external bool get loop;
  external set loop(bool enabled);
  external bool get muted;
  external set muted(bool enabled);
  external double get volume;
  external set volume(double gain);
  external double get playbackRate;
  external set playbackRate(double speed);
  external int get videoWidth;
  external int get videoHeight;
  external _Ranges get buffered;
  external JSPromise<JSAny?> play();
  external void pause();
  external void load();
  external void setAttribute(String attribute, String value);
  external void removeAttribute(String attribute);
  external void addEventListener(String name, JSFunction listener);
  external void removeEventListener(String name, JSFunction listener);
}

Duration _time(double seconds) => seconds.isFinite
    ? Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round())
    : Duration.zero;

/// Controls one browser video element across surface rebuilds and fullscreen.
class VideoPlayerController extends ValueNotifier<VideoPlayerValue>
    with WidgetsBindingObserver {
  VideoPlayerController.networkUrl(
    Uri uri, {
    this.httpHeaders = const {},
    this.closedCaptionFile,
    this.videoPlayerOptions,
  }) : dataSource = uri.toString(),
       dataSourceType = DataSourceType.network,
       package = null,
       super(const VideoPlayerValue.uninitialized());

  VideoPlayerController.asset(
    this.dataSource, {
    this.package,
    this.closedCaptionFile,
    this.videoPlayerOptions,
  }) : dataSourceType = DataSourceType.asset,
       httpHeaders = const {},
       super(const VideoPlayerValue.uninitialized());

  final String dataSource;
  final DataSourceType dataSourceType;
  final String? package;
  final Map<String, String> httpHeaders;
  final VideoPlayerOptions? videoPlayerOptions;
  final Future<ClosedCaptionFile>? closedCaptionFile;

  final _video = _createVideo('video');
  final _ready = Completer<void>();
  late final JSFunction _listener = _handleEvent.toJS;
  Future<void>? _initialization;
  List<Caption> _captions = const [];
  bool _disposed = false;
  bool _resume = false;
  bool _observing = false;
  bool _waiting = false;

  static const _events = [
    'canplay',
    'playing',
    'play',
    'pause',
    'waiting',
    'ended',
    'error',
    'timeupdate',
    'durationchange',
    'seeked',
    'progress',
    'ratechange',
    'volumechange',
    'resize',
    'contextmenu',
  ];

  Future<void> initialize() => _initialization ??= _load();

  Future<void> _load() async {
    if (closedCaptionFile != null) {
      _captions = (await closedCaptionFile!).captions;
    }
    if (_disposed) return;
    if (!(videoPlayerOptions?.allowBackgroundPlayback ?? false)) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    final options = videoPlayerOptions?.webOptions;
    _video
      ..setAttribute('playsinline', '')
      ..setAttribute('style', 'width:100%;height:100%;object-fit:fill');
    if (options != null) {
      if (options.poster != null) {
        _video.setAttribute('poster', options.poster.toString());
      }
      if (!options.allowRemotePlayback) {
        _video.setAttribute('disableremoteplayback', '');
      }
      if (!options.controls.allowPictureInPicture) {
        _video.setAttribute('disablepictureinpicture', '');
      }
      if (options.controls.enabled) {
        _video.setAttribute('controls', '');
        _video.setAttribute('controlslist', options.controls.controlsList);
      }
    }
    for (final event in _events) {
      _video.addEventListener(event, _listener);
    }
    final asset = package == null || package!.isEmpty
        ? dataSource
        : 'packages/$package/$dataSource';
    _video.src = dataSourceType == DataSourceType.asset
        ? ui_web.assetManager.getAssetUrl(asset)
        : dataSource;
    _video.load();
    return _ready.future;
  }

  void _handleEvent(_Event event) {
    if (_disposed) return;
    switch (event.type) {
      case 'contextmenu':
        if (videoPlayerOptions?.webOptions?.allowContextMenu == false) {
          event.preventDefault();
        }
        return;
      case 'error':
        const message = 'The browser could not load this video.';
        value = const VideoPlayerValue.erroneous(message);
        if (!_ready.isCompleted) _ready.completeError(StateError(message));
        return;
      case 'canplay':
        if (!_ready.isCompleted) _ready.complete();
        _waiting = false;
      case 'waiting':
        _waiting = true;
      case 'playing' || 'pause' || 'ended':
        _waiting = false;
    }
    _sync();
  }

  Caption _captionAt(Duration time) {
    var low = 0;
    var high = _captions.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_captions[mid].start <= time) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == 0 || time > _captions[low - 1].end) return Caption.none;
    return _captions[low - 1];
  }

  void _sync() {
    if (_disposed || value.hasError) return;
    final position = _time(_video.currentTime);
    final ranges = _video.buffered;
    value = VideoPlayerValue(
      duration: _time(_video.duration),
      position: position,
      size: Size(_video.videoWidth.toDouble(), _video.videoHeight.toDouble()),
      isInitialized: _ready.isCompleted,
      isPlaying: !_video.paused && !_video.ended,
      isCompleted: _video.ended,
      isBuffering: _waiting,
      isLooping: _video.loop,
      playbackSpeed: _video.playbackRate,
      volume: _video.muted ? 0 : _video.volume,
      caption: _captionAt(position),
      buffered: [
        for (var i = 0; i < ranges.length; i++)
          DurationRange(_time(ranges.start(i)), _time(ranges.end(i))),
      ],
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && value.isPlaying) {
      _resume = true;
      unawaited(pause());
    } else if (state == AppLifecycleState.resumed && _resume) {
      _resume = false;
      // Browsers can require a fresh gesture after leaving the page.
      unawaited(play().catchError((Object _) {}));
    }
  }

  Future<Duration?> get position async => _time(_video.currentTime);

  Future<void> play() async {
    if (_disposed) return;
    if (_video.ended) _video.currentTime = 0;
    await _video.play().toDart;
    _sync();
  }

  Future<void> pause() async {
    if (_disposed) return;
    _video.pause();
    _sync();
  }

  Future<void> seekTo(Duration position) async {
    if (_disposed) return;
    _video.currentTime =
        position.inMicroseconds / Duration.microsecondsPerSecond;
    _sync();
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (_disposed) return;
    _video.playbackRate = speed;
    _sync();
  }

  Future<void> setLooping(bool looping) async {
    if (_disposed) return;
    _video.loop = looping;
    _sync();
  }

  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    _video.muted = volume <= 0;
    if (volume > 0) _video.volume = volume.clamp(0.0, 1.0);
    _sync();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    for (final event in _events) {
      _video.removeEventListener(event, _listener);
    }
    if (!_ready.isCompleted) _ready.complete();
    _video.pause();
    _video.removeAttribute('src');
    _video.load();
    super.dispose();
  }
}

/// Displays the controller's video without registering a new view factory per clip.
class VideoPlayer extends StatelessWidget {
  const VideoPlayer(this.controller, {super.key});
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    key: ObjectKey(controller),
    tagName: 'div',
    onElementCreated: (element) {
      if (!controller._disposed) {
        _Container(element as JSObject).appendChild(controller._video);
      }
    },
  );
}
