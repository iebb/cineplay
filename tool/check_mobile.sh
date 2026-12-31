#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
dart tool/export_player.dart mobile "$work/cineplay"
mkdir "$work/lib" "$work/test"
cp packages/cineplay/example/lib/quick_start.dart "$work/lib/main.dart"
cp packages/cineplay/test/{video_*,cineplay_theme}_test.dart "$work/test/"
cd "$work"
cat > pubspec.yaml <<'YAML'
name: cineplay_mobile_smoke
environment:
  sdk: ^3.12.2
dependencies:
  flutter:
    sdk: flutter
  cineplay:
    path: cineplay
dev_dependencies:
  flutter_test:
    sdk: flutter
YAML
cat > test/mobile_windows_test.dart <<'DART'
import 'package:cineplay/cineplay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile window requests release resources exactly once', () async {
    expect(cineplaySupportsDesktopVideoWindows, isFalse);
    expect(await FVideoDesktopWindows.initialize(const []), isNull);
    var closed = 0;
    final id = await CineplayDesktopWindows.instance.open(
      FVideoDesktopWindowArguments(
        uri: Uri.parse('https://example.test/video.mp4'),
        title: 'Video',
        width: 640,
        height: 360,
        muted: true,
      ),
      onClosed: () => closed++,
    );
    expect(id, isNull);
    expect(closed, 1);
  });
}
DART
flutter pub get
if grep -q '^  multi_window_manager:' pubspec.lock; then
  echo 'Mobile export pulled in the desktop window manager.' >&2
  exit 1
fi
flutter analyze --no-pub --fatal-infos
flutter test --no-pub -r expanded
