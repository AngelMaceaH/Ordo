import 'dart:io';

/// Saves what [url] serves in [file], which must be exactly [size] bytes.
/// Leaves no file behind when it fails.
Future<void> downloadFile(
  Uri url,
  File file, {
  required int size,
  required void Function(double) onProgress,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  IOSink? sink;
  try {
    final request = await client.getUrl(url);
    request.followRedirects = false;
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    await file.parent.create(recursive: true);
    sink = file.openWrite();
    var received = 0;
    // The time limit is for each piece: slow connections may finish.
    await for (final chunk in response.timeout(timeout)) {
      received += chunk.length;
      if (received > size) throw const HttpException('More than expected');
      sink.add(chunk);
      onProgress(received / size);
    }
    await sink.close();
    sink = null;
    if (received != size) throw const HttpException('Less than expected');
  } on Object {
    try {
      await sink?.close();
    } on Object {
      // Already failing.
    }
    if (file.existsSync()) await file.delete();
    rethrow;
  } finally {
    client.close(force: true);
  }
}
