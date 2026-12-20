#!/usr/bin/env bash
# Run in the hook's private build directory. All input archives are verified
# before extraction. No host libav, external codec plugins, CLI or network I/O.
set -euo pipefail
if [[ "$1" == windows ]]; then
  export PATH="/usr/bin:$PWD/llvm-mingw-20261215-ucrt-x86_64/bin:$PWD:$PATH"
fi
target=$1 arch=$2 compiler=$3 version=$4 jobs=$5 output=$6
case "$arch" in
  arm64) cpu=aarch64 ;;
  x64) cpu=x86_64 ;;
  arm) cpu=arm ;;
  *) echo "Unsupported CPU $arch" >&2; exit 1 ;;
esac
cc=cc ar=ar ranlib=ranlib os=linux
flags="-O2 -fPIC -fvisibility=hidden"
ld="-shared -Wl,--gc-sections"
libs="-lm -ldl -pthread"
case "$target" in
  macosx|iphoneos|iphonesimulator)
    os=darwin
    triple="${cpu/aarch64/arm64}-apple-"
    case "$target" in
      macosx) triple+="macos$version" ;;
      iphoneos) triple+="ios$version" ;;
      iphonesimulator) triple+="ios$version-simulator" ;;
    esac
    cc=clang
    flags+=" -target $triple -isysroot $(xcrun --sdk "$target" --show-sdk-path)"
    ld="-dynamiclib -Wl,-headerpad_max_install_names -Wl,-dead_strip -Wl,-install_name,@rpath/libcineplay_codecs.dylib"
    libs="-framework CoreFoundation -framework CoreAudio -framework AudioToolbox"
    if [[ "$target" != macosx ]]; then libs+=" -framework AVFAudio -framework Foundation -lobjc"; fi
    ;;
  android|ohos)
    bin=$(dirname "$compiler")
    cc="$bin/clang" ar="$bin/llvm-ar" ranlib="$bin/llvm-ranlib"
    if [[ "$target" == android ]]; then
      os=android
      triple="$cpu-linux-android"
      if [[ "$cpu" == arm ]]; then triple=armv7a-linux-androideabi; fi
      flags+=" --target=$triple$version"
      libs="-lm -ldl -llog -latomic"
    else
      flags+=" --target=$cpu-linux-ohos --sysroot=$bin/../../sysroot"
      # OpenHarmony's Clang provides atomic builtins without libatomic.
      libs="-lm -ldl -Wl,-z,defs"
    fi
    ld+=" -Wl,-z,max-page-size=16384"
    ;;
  windows)
    os=mingw32
    cc="$cpu-w64-mingw32-clang" ar=llvm-ar ranlib=llvm-ranlib
    libs="-lm -lole32 -luuid -lwinmm -lbcrypt -luser32 -ladvapi32"
    ;;
  linux) ;;
  *) exit 1 ;;
esac

if [[ ! -f ffmpeg-8.1.4/libavformat/libavformat.a || ! -f built ]]; then
  tar xf dav.tar.xz
  tar xf ff.tar.xz
  cd dav1d-1.5.2
  # Portable 8 and 10/12 bit AV1 decoder. No target executables are run.
  cat >config.h <<CONF
#define CONFIG_8BPC 1
#define CONFIG_16BPC 1
#define CONFIG_LOG 0
#define HAVE_POSIX_MEMALIGN 1
#define HAVE_UNISTD_H 1
#define HAVE_ASM 0
#define TRIM_DSP_FUNCTIONS 1
CONF
  echo '#define DAV1D_VERSION "1.5.2"' >vcs_version.h
  for source in src/*.c; do
    case "$source" in
      *_tmpl.c) for depth in 8 16; do
        "$cc" $flags -I. -Iinclude -DBITDEPTH=$depth -c "$source" -o "$(basename "$source")$depth.o"
      done ;;
      *) "$cc" $flags -I. -Iinclude -c "$source" ;;
    esac
  done
  if [[ "$target" == windows ]]; then
    "$cc" $flags -I. -Iinclude -c src/win32/thread.c
  fi
  "$ar" rcs libdav1d.a ./*.o
  cd ../ffmpeg-8.1.4
  cat >dav-pkg-config <<'PKG'
#!/bin/sh
case "$*" in
  *--version*) echo 1.0 ;;
  *dav1d*--cflags*|*--cflags*dav1d*) echo -I../dav1d-1.5.2/include ;;
  *--libs*dav1d*) echo -L../dav1d-1.5.2 -ldav1d ;;
  *dav1d*) exit 0 ;;
  *) exit 1 ;;
esac
PKG
  chmod +x dav-pkg-config
  ./configure --arch="$cpu" --target-os="$os" --enable-cross-compile \
    --cc="$cc" --ar="$ar" --ranlib="$ranlib" --extra-cflags="$flags" \
    --extra-ldflags="$flags" --enable-pic --disable-autodetect --disable-debug \
    --disable-programs --disable-doc --disable-network --disable-protocols \
    --disable-avdevice --disable-avfilter --disable-encoders --disable-muxers \
    --disable-hwaccels --disable-x86asm --disable-symver --disable-iconv \
    --disable-demuxers --enable-demuxer=mov,matroska,avi,asf,flv,live_flv,mpegps,mpegts,mpegtsraw,mpegvideo,m4v,h264,hevc,vvc,ivf,ogg,rm,flac,mp3,aac,ac3,eac3,dts,wav,aiff,ape,amr,au,caf,wv,w64,tta,dsf,mlp,truehd,mpc,mpc8,oma,mjpeg,gif,apng,flic,smk,bink,3dostr,avs,avs2,avs3,dirac,dv,gxf,h261,h263,mxf,nsv,nut,obu,rawvideo,roq,vc1,vivo,voc,vqf,wsaud,wsvqa,xwma,yuv4mpegpipe \
    --enable-libdav1d --pkg-config=./dav-pkg-config >configure-summary
  make -j"$jobs" >compile.log
  cd ..
  touch built
fi
if [[ "$target" == iphone* ]]; then flags+=" -x objective-c"; fi
"$cc" $flags -Iffmpeg-8.1.4 -c decoder.c -o decoder.o
"$cc" $flags $ld -o "$output" -x none decoder.o \
  ffmpeg-8.1.4/lib{avformat/libavformat,avcodec/libavcodec,swscale/libswscale,swresample/libswresample,avutil/libavutil}.a \
  dav1d-1.5.2/libdav1d.a $libs
