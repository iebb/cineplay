# Cineplay Linux · GStreamer video playback for Flutter

`cineplay_linux` is a Linux backend for Flutter’s `video_player`. It plays
local files and HTTP(S) URLs without custom headers. Flutter registers it
automatically when you add the plugin to your app.

## Install the Linux backend

Add these entries to your app’s `pubspec.yaml`, then run `flutter pub get`.
The player comes from pub.dev and the Linux plugin comes from the matching Git tag.

```yaml
dependencies:
  cineplay: ^1.0.0
  cineplay_linux:
    git:
      url: https://github.com/iebb/cineplay.git
      ref: v1.0.0
      path: packages/cineplay_linux
```

## Install GStreamer on Debian or Ubuntu

```sh
sudo apt install libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
  gstreamer1.0-plugins-good gstreamer1.0-libav
```

The development packages are needed to build. The playback plugins you need
at runtime depend on the codecs in your videos. Try the [example app](../cineplay/example)
with `flutter run -d linux`.

Adapted from [Mithka’s Linux backend](https://github.com/iebb/mithka/tree/59fd303b4bb53d008e1e157278de60391c10f073) under the BSD 3-Clause license.
