import 'dart:io';
import 'dart:typed_data';

/// The decoder receives bytes only. Never interpret embedded filenames,
/// manifests, credentials, redirects or proxy settings as media requests.
bool supported(Uri uri) =>
    uri.userInfo.isEmpty &&
    !uri.hasFragment &&
    ((uri.scheme == 'file' && uri.host.isEmpty && !uri.hasQuery) ||
        (uri.scheme == 'http' &&
            uri.hasPort &&
            (uri.host == '127.0.0.1' || uri.host == '::1')));

class Input {
  Input(this.uri);
  final Uri uri;
  RandomAccessFile? _file;
  HttpClient? _client;
  bool _closed = false;
  late final int size;

  Future<int> open() async {
    if (!supported(uri)) throw UnsupportedError('Unsupported media source');
    if (uri.scheme == 'file') {
      final file = await File.fromUri(uri).open();
      if (_closed) {
        await file.close();
        throw StateError('Disposed');
      }
      _file = file;
      return size = await file.length();
    }
    _client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionTimeout = const Duration(seconds: 4)
      ..autoUncompress = false;
    final request = await _client!.headUrl(uri);
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200 || response.contentLength <= 0) {
      throw const FormatException('Expected finite local media');
    }
    await response.drain<void>();
    return size = response.contentLength;
  }

  Future<Uint8List> read(int offset, int count) async {
    if (_closed ||
        offset < 0 ||
        count < 1 ||
        count > 262144 ||
        offset + count > size) {
      throw const FormatException('Invalid media read');
    }
    final file = _file;
    if (file != null) {
      await file.setPosition(offset);
      return file.read(count);
    }
    final end = offset + count - 1;
    final request = await _client!.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-$end');
    final response = await request.close();
    if (response.statusCode != 206 ||
        response.headers.value(HttpHeaders.contentRangeHeader) !=
            'bytes $offset-$end/$size') {
      throw const FormatException('Invalid media range');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > count) {
        throw const FormatException('Oversized range');
      }
      bytes.add(chunk);
    }
    if (bytes.length != count) throw const FormatException('Incomplete range');
    return bytes.takeBytes();
  }

  Future<void> close() async {
    _closed = true;
    _client?.close(force: true);
    await _file?.close();
  }
}
