#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
dart tool/export_web.dart "$work/cineplay"
mkdir "$work/lib" "$work/web"
cp packages/cineplay/example/lib/quick_start.dart "$work/lib/main.dart"
echo '<!doctype html><html><body><script src="flutter_bootstrap.js" async></script></body></html>' > "$work/web/index.html"
cd "$work"
cat > pubspec.yaml <<'YAML'
name: cineplay_web_smoke
environment:
  sdk: ^3.12.2
dependencies:
  flutter:
    sdk: flutter
  cineplay:
    path: cineplay
YAML
flutter pub get
flutter analyze --no-pub --fatal-infos
flutter build web --no-pub --release --wasm
