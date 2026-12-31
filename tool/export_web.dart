import 'dart:io';

/// Create a Flutter SDK-only path dependency from the same web sources that
/// ship on pub.dev. Never overwrite a host app's existing package.
void main(List<String> args) {
  if (args.length != 1 || args.single.isEmpty) {
    stderr.writeln('Usage: dart tool/export_web.dart <new directory>');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(
    Platform.script.resolve('../packages/cineplay/pubspec.yaml'),
  ).parent;
  final output = Directory(args.single);
  if (FileSystemEntity.typeSync(output.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw StateError('Destination already exists: ${output.path}');
  }
  final spec = File('${root.path}/pubspec.yaml').readAsStringSync();
  final version = RegExp(
    r'^version: (\S+)',
    multiLine: true,
  ).firstMatch(spec)!.group(1);
  final environment = spec.split('environment:\n')[1].split('\n\n').first;
  final sources = <String, String>{};
  final lib = Directory('${root.path}/lib');
  for (final file
      in lib.listSync(recursive: true, followLinks: false).whereType<File>()) {
    final name = file.path.substring(lib.path.length + 1);
    if (!name.endsWith('.dart') || name.endsWith('_io.dart')) continue;
    final body = name == 'video_player.dart'
        ? "export 'src/browser_player.dart';\n"
        : file.readAsStringSync().replaceAll(
            RegExp(r"\s+if \(dart\.library\.io\) '[^']+_io\.dart'"),
            '',
          );
    if (RegExp(r'''['"]package:(?!cineplay/|flutter/)''').hasMatch(body)) {
      throw StateError('Unexpected package dependency in $name');
    }
    sources[name] = body;
  }
  output.createSync(recursive: true);
  for (final entry in sources.entries) {
    File('${output.path}/lib/${entry.key}')
      ..createSync(recursive: true)
      ..writeAsStringSync(entry.value);
  }
  for (final name in ['LICENSE', 'THIRD_PARTY_NOTICES.md']) {
    File('${root.path}/$name').copySync('${output.path}/$name');
  }
  File('${output.path}/pubspec.yaml').writeAsStringSync('''name: cineplay
version: $version
publish_to: none
platforms:
  web:

environment:
$environment

dependencies:
  flutter:
    sdk: flutter
''');
}
