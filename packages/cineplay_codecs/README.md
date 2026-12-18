# Cineplay codecs

An optional local-file and loopback HTTP range decoder for Flutter video_player
hosts. Call `CineplayCodecs.install()` after native plugin registration in
each engine, before creating controllers. For scrub previews, pass the source
URI, timestamp and maximum width to `CineplayCodecs.thumbnail`. The result is a
PNG or null. The decoder never opens a playlist, sidecar or remote resource.

The native-asset hook checks source hashes and builds a separate dynamic library
with FFmpeg 8.1.4 (LGPL 2.1+ configuration), dav1d 1.5.2 and miniaudio 0.11.23.
See LICENSE and hook/build.dart for licenses and exact source links. Rebuild
with the same hook and replace the generated cineplay_codecs shared library to
use a modified version. A first build needs HTTPS, bash, tar, make, curl and
the platform compiler. Windows uses Git for Windows and a pinned LLVM-MinGW
toolchain. No FFmpeg installation is required at runtime.

To run the codec matrix with a local FFmpeg encoder installation:

```sh
fixtures=$(mktemp -d)
bash tool/fixtures.sh "$fixtures"
CINEPLAY_FIXTURES="$fixtures" flutter test
```

For a controller created after installation, use `stepFrames(1)` or
`stepFrames(-1)` and `captureFramePng(width: 640)`. Local files use decoded
presentation timestamps even with a native player. Specify one dimension to
preserve display aspect ratio, or both for an exact size (up to 4096 per
axis). Streaming steps use the frame interval to avoid competing range reads.
Software playback captures the displayed frame after pending seeks.

`setExternalSubtitle(file.uri)` loads an explicitly selected local UTF-8 SRT
or WebVTT file up to 2 MiB. Pass null to clear it. For software playback,
`CineplayCodecs.disableAudio(id)` turns off the selected audio stream.
Selecting a track through the controller restores audio at the existing volume.
