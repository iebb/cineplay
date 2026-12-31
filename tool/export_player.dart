import 'dart:io';

// Keep each export on the same Dart API as the full package. Both targets
// already treat independent desktop windows as unsupported at runtime.
void main(List<String> args) {
  if (args.length != 2 ||
      !{'mobile', 'web'}.contains(args.first) ||
      args.last.isEmpty) {
    stderr.writeln(
      'Usage: dart tool/export_player.dart <mobile|web> <new directory>',
    );
    exitCode = 64;
    return;
  }
  final mobile = args.first == 'mobile';
  final root = Directory.fromUri(
    Platform.script.resolve('../packages/cineplay/'),
  );
  final output = Directory(args.last);
  if (FileSystemEntity.typeSync(output.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw StateError('Destination already exists: ${output.path}');
  }

  final spec = File(
    '${root.path}/pubspec.yaml',
  ).readAsStringSync().replaceAll('\r\n', '\n');
  String line(String key) => RegExp(
    '^${RegExp.escape(key)}: .+',
    multiLine: true,
  ).firstMatch(spec)![0]!;
  final environment = spec.split('environment:\n')[1].split('\n\n').first;
  final sources = <String, String>{};
  final lib = Directory('${root.path}/lib');
  for (final file
      in lib.listSync(recursive: true, followLinks: false).whereType<File>()) {
    final name = file.path.substring(lib.path.length + 1).replaceAll('\\', '/');
    if (!name.endsWith('.dart')) continue;
    final desktop = name.startsWith('src/desktop_video_window');
    if (name.endsWith('_io.dart') && (desktop || !mobile)) continue;
    var body = file.readAsStringSync();
    if (!mobile && name == 'video_player.dart') {
      body = "export 'src/browser_player.dart';\n";
    } else if (desktop || !mobile) {
      body = body.replaceAll(
        RegExp(r"\s+if \(dart\.library\.io\) '[^']+_io\.dart'"),
        '',
      );
    }
    for (final match in RegExp(r'''['"]package:([^/]+)/''').allMatches(body)) {
      if (!{
        'cineplay',
        'flutter',
        if (mobile) 'video_player',
      }.contains(match[1])) {
        throw StateError('Unexpected package dependency in $name: ${match[1]}');
      }
    }
    sources[name] = body;
  }

  // Only package the native thumbnail plugin sources. Never copy local SDK
  // paths, signing configuration, build outputs or generated project files.
  final assets = [
    'LICENSE',
    'THIRD_PARTY_NOTICES.md',
    if (mobile) ...[
      'android/build.gradle',
      'android/src/main/AndroidManifest.xml',
      'android/src/main/kotlin/com/iebb/cineplay/CineplayPlugin.kt',
      'darwin/cineplay.podspec',
      'darwin/cineplay/Package.swift',
      'darwin/cineplay/Sources/cineplay/CineplayPlugin.swift',
    ],
  ];
  final manifest = StringBuffer('''name: cineplay
${line('version')}
publish_to: none
platforms:
  web:
${mobile ? '  android:\n  ios:\n' : ''}
environment:
$environment

dependencies:
  flutter:
    sdk: flutter
''');
  if (mobile) {
    manifest.writeln(line('  video_player'));
    manifest.write('''

flutter:
  plugin:
    platforms:
      android:
        package: com.iebb.cineplay
        pluginClass: CineplayPlugin
      ios:
        pluginClass: CineplayPlugin
        sharedDarwinSource: true
''');
  }
  output.createSync(recursive: true);
  for (final entry in sources.entries) {
    File('${output.path}/lib/${entry.key}')
      ..createSync(recursive: true)
      ..writeAsStringSync(entry.value);
  }
  for (final name in assets) {
    final target = File('${output.path}/$name');
    target.parent.createSync(recursive: true);
    File('${root.path}/$name').copySync(target.path);
  }
  File('${output.path}/pubspec.yaml').writeAsStringSync(manifest.toString());
}
