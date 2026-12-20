# Cineplay Flutter video player demo

Play Flutter’s bee video, switch between built-in and custom controls, and
try a controller owned by the app. The demo also shows [picture-in-picture](../../cineplay_pip)
on supported devices and [GStreamer playback on Linux](../../cineplay_linux).

## Run the demo

From the repository root, choose one target below.

```bash
cd packages/cineplay/example
flutter pub get

# Web
flutter run -d chrome
flutter run -d chrome --wasm

# Desktop
flutter run -d macos
flutter run -d windows
flutter run -d linux

# Android or iOS
flutter devices
flutter run -d <device-id>
```

## Testing

```bash
flutter analyze --fatal-infos
flutter test
```
