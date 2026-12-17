//
//  Generated file. Do not edit.
//

import FlutterMacOS
import Foundation

import cineplay
import cineplay_pip
import multi_window_manager
import video_player_avfoundation

func RegisterGeneratedPlugins(registry: FlutterPluginRegistry) {
  CineplayPlugin.register(with: registry.registrar(forPlugin: "CineplayPlugin"))
  FVideoPictureInPicturePlugin.register(with: registry.registrar(forPlugin: "FVideoPictureInPicturePlugin"))
  MultiWindowManagerPlugin.register(with: registry.registrar(forPlugin: "MultiWindowManagerPlugin"))
  VideoPlayerPlugin.register(with: registry.registrar(forPlugin: "VideoPlayerPlugin"))
}
