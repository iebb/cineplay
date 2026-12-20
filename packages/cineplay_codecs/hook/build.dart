import 'dart:io';
import 'dart:convert';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';

const _sources = {
  'ff.tar.xz': (
    'https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz',
    '8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac',
  ),
  'dav.tar.xz': (
    'https://downloads.videolan.org/pub/videolan/dav1d/1.5.2/dav1d-1.5.2.tar.xz',
    'cce88ebcffd3f790bde49caa75f97b9cc2dd54ca8f57e38c62707266ec71bc4e',
  ),
  'miniaudio.h': (
    'https://raw.githubusercontent.com/mackron/miniaudio/0.11.23/miniaudio.h',
    '7e4f3f13c8fe66df2080ac3dd12a89193e3c2463cb7f067c798abd7331cd8ee6',
  ),
};

Future<void> fetch(File file, String url, String digest) async {
  Future<bool> valid() async =>
      await file.exists() &&
      (await sha256.bind(file.openRead()).first).toString() == digest;
  if (await valid()) return;
  final result = await Process.run(Platform.isWindows ? 'curl.exe' : 'curl', [
    '--proto',
    '=https',
    '--fail',
    '--location',
    '--silent',
    '--show-error',
    '--retry',
    '3',
    '--max-time',
    '180',
    '-o',
    file.path,
    url,
  ]);
  if (result.exitCode != 0 || !await valid()) {
    throw StateError('Could not verify ${file.uri.pathSegments.last}');
  }
}

Future<void> main(List<String> args) => build(args, (input, output) async {
  if (!input.config.buildCodeAssets) return;
  final code = input.config.code;
  final os = code.targetOS;
  final compiler = code.cCompiler?.compiler.toFilePath() ?? 'cc';
  final target = switch (os) {
    OS.macOS => 'macosx',
    OS.iOS => code.iOS.targetSdk.type,
    OS.linux when compiler.contains('/openharmony/') => 'ohos',
    _ => os.name,
  };
  final version = switch (os) {
    // Flutter 3.44 resolves code_assets 1.x, which lacks deploymentVersion.
    // ignore: deprecated_member_use
    OS.iOS => code.iOS.targetVersion,
    // ignore: deprecated_member_use
    OS.macOS => code.macOS.targetVersion,
    OS.android => code.android.targetNdkApi,
    _ => 0,
  };
  final script = File.fromUri(input.packageRoot.resolve('hook/compile.sh'));
  final decoder = File.fromUri(input.packageRoot.resolve('src/decoder.c'));
  output.dependencies.addAll([script.uri, decoder.uri]);
  final arch = code.targetArchitecture.name;
  final stamp = sha256
      .convert(
        utf8.encode(
          '$target:$arch:$version:$compiler:$_sources:${await script.readAsString()}',
        ),
      )
      .toString()
      .substring(0, 16);
  final root = input.outputDirectoryShared.resolve('build-$stamp/');
  await Directory.fromUri(root).create(recursive: true);
  final name = os.dylibFileName('cineplay_codecs');
  final dest = input.outputDirectory.resolve(name);
  final lock = await File.fromUri(
    root.resolve('.lock'),
  ).open(mode: FileMode.append);
  await lock.lock(FileLock.blockingExclusive);
  try {
    await Future.wait(
      _sources.entries.map(
        (e) => fetch(File.fromUri(root.resolve(e.key)), e.value.$1, e.value.$2),
      ),
    );
    // Git for Windows supplies bash, tar and coreutils. Use the SDK make
    // binary and LLVM-MinGW only at build time, including for ARM64 targets.
    if (Platform.isWindows) {
      const dist = 'llvm-mingw-20261215-ucrt-x86_64';
      await fetch(
        File.fromUri(root.resolve('make.exe')),
        'https://raw.githubusercontent.com/git-for-windows/git-sdk-64/874e7f87f34e4ecf59a678cf8eac7e306b2cd52c/usr/bin/make.exe',
        '91b7e155590d59db22e5eb0a3ffeec6350149f70f9ed2c242d133e584eb72fee',
      );
      if (!File.fromUri(root.resolve('$dist/bin/clang.exe')).existsSync()) {
        await fetch(
          File.fromUri(root.resolve('llvm.zip')),
          'https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/$dist.zip',
          '3a8a99a53ba23f48e8f9c41214e3170a97aeb1b0b7d9dd2eb4e2c514669a2797',
        );
        final unpack = await Process.run('tar.exe', [
          'xf',
          'llvm.zip',
        ], workingDirectory: root.toFilePath());
        if (unpack.exitCode != 0) {
          throw StateError('Could not extract LLVM-MinGW');
        }
      }
    }
    await decoder.copy(root.resolve('decoder.c').toFilePath());
    await script.copy(root.resolve('compile.sh').toFilePath());
    final process = await Process.start(
      Platform.isWindows ? r'C:\Program Files\Git\bin\bash.exe' : 'bash',
      [
        'compile.sh',
        target,
        arch,
        compiler,
        '$version',
        '${Platform.numberOfProcessors.clamp(2, 12)}',
        name,
      ],
      workingDirectory: root.toFilePath(),
      mode: ProcessStartMode.inheritStdio,
    );
    if (await process.exitCode != 0) {
      throw StateError('Codec build failed for $target/$arch');
    }
    await File.fromUri(root.resolve(name)).copy(dest.toFilePath());
  } finally {
    await lock.close();
  }
  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: 'src/bindings.dart',
      linkMode: DynamicLoadingBundled(),
      file: dest,
    ),
  );
});
