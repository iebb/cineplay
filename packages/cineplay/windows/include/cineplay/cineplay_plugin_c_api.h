// Adapted from fc_native_video_thumbnail 4.0.0. See ../THIRD_PARTY_NOTICES.md.
#ifndef FLUTTER_PLUGIN_CINEPLAY_PLUGIN_C_API_H_
#define FLUTTER_PLUGIN_CINEPLAY_PLUGIN_C_API_H_

#include <flutter_plugin_registrar.h>

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __declspec(dllexport)
#else
#define FLUTTER_PLUGIN_EXPORT __declspec(dllimport)
#endif

#if defined(__cplusplus)
extern "C" {
#endif

FLUTTER_PLUGIN_EXPORT void CineplayPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar);

#if defined(__cplusplus)
}  // extern "C"
#endif

#endif  // FLUTTER_PLUGIN_CINEPLAY_PLUGIN_C_API_H_
