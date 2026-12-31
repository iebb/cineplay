import 'package:flutter/foundation.dart';

import 'desktop_video_window_arguments.dart';

abstract interface class CineplayDesktopWindowsPlatform {
  bool get isSupported;
  bool get isCurrentWindow;

  CineplayDesktopWindowErrorHandler? get onError;
  set onError(CineplayDesktopWindowErrorHandler? value);

  Set<int> get activeWindowIds;
  ValueListenable<bool> get currentWindowFullscreen;
  ValueListenable<bool> get currentWindowAlwaysOnTop;
  ValueListenable<int> get currentWindowCloseRevision;

  Future<CineplayDesktopWindowArguments?> initialize(
    List<String> arguments, {
    required String windowType,
  });

  Future<int?> open(
    CineplayDesktopWindowArguments arguments, {
    CineplayDesktopWindowClosed? onClosed,
    required Duration timeout,
  });

  Future<void> configureCurrentWindow({
    required String title,
    int? videoWidth,
    int? videoHeight,
  });

  Future<bool> focus(int windowId);
  Future<void> focusCurrentWindow();
  Future<void> hideCurrentWindow();
  Future<void> closeCurrentWindow();
  Future<void> close(int windowId);
  Future<void> closeAll();
  Future<bool> setCurrentWindowFullscreen(bool fullscreen);
  Future<void> toggleCurrentWindowFullscreen();
  Future<bool> setCurrentWindowAlwaysOnTop(bool alwaysOnTop);
  Future<void> toggleCurrentWindowAlwaysOnTop();
}

/// Compatibility name for [CineplayDesktopWindowsPlatform].
typedef FVideoDesktopWindowsPlatform = CineplayDesktopWindowsPlatform;
