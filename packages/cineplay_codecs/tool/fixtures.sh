#!/bin/bash
set -e
mkdir -p "$1"
av1=libaom-av1
if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libsvtav1; then av1=libsvtav1; fi
for pair in libx264.mp4 libx265.mkv libvpx-vp9.webm libvpx.webm mpeg4.avi mpeg2video.ts $av1.mkv wmv2.wmv;do
  ffmpeg -v error -f lavfi -i color=red:s=160x90:d=1 -f lavfi -i color=blue:s=160x90:d=1 -filter_complex '[0][1]concat=n=2:v=1:a=0' -an -c:v "${pair%.*}" -g 25 -y "$1/$pair" </dev/null
done
for pair in aac.m4a libopus.ogg libmp3lame.mp3 ac3.ac3 eac3.eac3 flac.flac pcm_s16le.wav; do
  ffmpeg -v error -f lavfi -i sine=frequency=440:duration=2 -c:a "${pair%.*}" -y "$1/$pair" </dev/null
done
cat >"$1/../caption.srt" <<'SRT'
1
00:00:00,050 --> 00:00:01,950
Hello
SRT
cat >"$1/../chapters.txt" <<'META'
;FFMETADATA1
[CHAPTER]
TIMEBASE=1/1000
START=0
END=1000
title=Red
[CHAPTER]
TIMEBASE=1/1000
START=1000
END=2000
title=Blue
META
ffmpeg -v error -i "$1/libx264.mp4" -i "$1/aac.m4a" -i "$1/libopus.ogg" \
  -i "$1/../caption.srt" -i "$1/../chapters.txt" -map 0:v -map 1:a -map 2:a -map 3:s \
  -map_chapters 4 -c copy -y "$1/multitrack.mkv" </dev/null
# Irregular presentation timestamps, including a long red frame at 500ms.
ffmpeg -v error -f lavfi -i color=red:s=160x90:r=10:d=0.6 \
  -f lavfi -i color=blue:s=160x90:r=10:d=0.5 \
  -filter_complex "[0][1]concat=n=2:v=1:a=0,settb=1/10,setpts='if(lt(N,5),N,5+(N-5)*4)'" \
  -fps_mode vfr -an -c:v libx264 -y "$1/vfr.mkv" </dev/null
ffmpeg -v error -i "$1/vfr.mkv" -c copy -y "$1/vfr.mp4" </dev/null
# Same coded frame size, non-square pixels and a rotated display matrix.
ffmpeg -v error -i "$1/libx264.mp4" -c copy -aspect 4:3 -y "$1/anamorphic.mp4" </dev/null
ffmpeg -v error -display_rotation:v:0 90 -i "$1/libx264.mp4" -c copy -y "$1/../rotated.mp4" </dev/null
# High-bit-depth and lossless video, plus less common audio bitstreams.
for pair in prores_ks.mov ffv1.mkv libx265.mp4; do
  pixel=yuv420p10le
  if [[ "$pair" = prores* ]]; then pixel=yuv422p10le; fi
  ffmpeg -v error -i "$1/libx264.mp4" -pix_fmt "$pixel" -c:v "${pair%.*}" -threads 2 -y "$1/$pair" </dev/null
done
for pair in alac.m4a dca.mka truehd.mka wavpack.wv; do
  ffmpeg -v error -f lavfi -i sine=frequency=440:sample_rate=48000:duration=2 -c:a "${pair%.*}" -strict -2 -y "$1/$pair" </dev/null
done
ffmpeg -v error -f lavfi -i sine=frequency=440:sample_rate=48000:duration=7 -ac 2 \
  -c:a pcm_s16le -y "$1/../buffering.wav" </dev/null
# Sparse final PES timestamps can make a two-second clip look much shorter.
ffmpeg -v error -i "$1/libx264.mp4" -vf scale=352:288 -c:v mpeg1video -y "$1/mpeg1video.mpg" </dev/null
