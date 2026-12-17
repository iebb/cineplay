// Adapted from fc_native_video_thumbnail 4.0.0. See ../THIRD_PARTY_NOTICES.md.
#include "include/cineplay/cineplay_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "cineplay_plugin.h"

void CineplayPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  cineplay::CineplayPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
