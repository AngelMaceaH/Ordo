import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/updates/data/file_download.dart';

void main() {
  late HttpServer server;
  late Directory folder;
  late File file;
  late void Function(HttpResponse) answer;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) => answer(request.response));
    folder = await Directory.systemTemp.createTemp('ordo_download');
    file = File('${folder.path}/a.apk');
  });
  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  Future<void> download(int size, {void Function(double)? onProgress}) =>
      downloadFile(
        Uri.parse('http://127.0.0.1:${server.port}/a.apk'),
        file,
        size: size,
        onProgress: onProgress ?? (_) {},
        // Enough for a busy computer.
        timeout: const Duration(seconds: 3),
      );

  void serve(List<int> bytes) => answer = (r) async {
    r.add(bytes);
    await r.close();
  };

  test('saves the file and tells the progress', () async {
    serve(List.filled(5000, 7));
    final progress = <double>[];
    await download(5000, onProgress: progress.add);
    expect(file.lengthSync(), 5000);
    expect(progress.last, 1);
  });

  for (final (name, size) in [('longer', 4000), ('shorter', 6000)]) {
    test('a file $name than published is dropped', () async {
      serve(List.filled(5000, 7));
      await expectLater(download(size), throwsA(isA<HttpException>()));
      expect(file.existsSync(), isFalse);
    });
  }

  test('neither errors nor redirects are followed', () async {
    for (final status in [HttpStatus.forbidden, HttpStatus.found]) {
      answer = (r) async {
        r
          ..statusCode = status
          ..headers.set('location', 'http://127.0.0.1:1/other.apk');
        await r.close();
      };
      await expectLater(download(10), throwsA(isA<HttpException>()));
      expect(file.existsSync(), isFalse);
    }
  });

  test('a stalled connection ends', () async {
    answer = (r) async {
      r
        ..contentLength = 10
        ..add([1]);
      await r.flush();
    };
    await expectLater(download(10), throwsA(anything));
    expect(file.existsSync(), isFalse);
  });
}
