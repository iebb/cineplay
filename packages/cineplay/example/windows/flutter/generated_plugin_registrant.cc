//
//  Generated file. Do not edit.
//

// clang-format off

#include "generated_plugin_registrant.h"

#include <cineplay/cineplay_plugin_c_api.h>
#include <multi_window_manager/multi_window_manager_plugin.h>
#include <video_player_win/video_player_win_plugin_c_api.h>

void RegisterPlugins(flutter::PluginRegistry* registry) {
  CineplayPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("CineplayPluginCApi"));
  MultiWindowManagerPluginRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("MultiWindowManagerPlugin"));
  VideoPlayerWinPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("VideoPlayerWinPluginCApi"));
}
