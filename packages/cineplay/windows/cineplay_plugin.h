// Adapted from fc_native_video_thumbnail 4.0.0. See ../THIRD_PARTY_NOTICES.md.
#ifndef FLUTTER_PLUGIN_CINEPLAY_PLUGIN_H_
#define FLUTTER_PLUGIN_CINEPLAY_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace cineplay {

class CineplayPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

  CineplayPlugin();

  virtual ~CineplayPlugin();

  // Disallow copy and assign.
  CineplayPlugin(const CineplayPlugin&) = delete;
  CineplayPlugin& operator=(const CineplayPlugin&) = delete;

  // Called when a method is called on this plugin's channel from Dart.
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue> &method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

}  // namespace cineplay

#endif  // FLUTTER_PLUGIN_CINEPLAY_PLUGIN_H_
