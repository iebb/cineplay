import 'export_player.dart' as player;

/// Keep the original web export command working for existing build scripts.
void main(List<String> args) => player.main(['web', ...args]);
