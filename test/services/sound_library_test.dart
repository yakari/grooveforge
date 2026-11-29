// Tests for the sound library download: a real HTTP download from a local
// server, checked against the item's size and SHA-256, with the redirect
// GitHub release files go through.

import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/services/sound_library.dart';

/// 200 kB of bytes standing in for a soundfont.
final Uint8List _payload =
    Uint8List.fromList(List<int>.generate(200000, (i) => (i * 31) & 0xff));

/// An item served at [url] with the given checks.
SoundLibraryItem _item(String url, {String? hash, int? size}) => SoundLibraryItem(
      id: 'test',
      title: 'Test pack',
      fileName: 'test_pack.sf2',
      otherFileNames: const ['Test Pack.sf2'],
      url: url,
      sha256: hash ?? sha256.convert(_payload).toString(),
      sizeBytes: size ?? _payload.length,
      author: 'Someone',
      licenseName: 'CC BY 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
      sourceUrl: 'https://example.org',
    );

void main() {
  late HttpServer server;
  late Directory dir;
  late String base;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sound_library_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://${server.address.host}:${server.port}';
    server.listen((request) async {
      final res = request.response;
      switch (request.uri.path) {
        case '/release':
          // GitHub answers a release file with a redirect to its storage.
          await res.redirect(Uri.parse('$base/storage'));
        case '/storage':
          res.contentLength = _payload.length;
          res.add(_payload);
          await res.close();
        default:
          res.statusCode = HttpStatus.notFound;
          await res.close();
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('downloads through a redirect, reporting progress, and checks the file',
      () async {
    final progress = <int>[];
    final file = await downloadSoundLibraryItem(
      _item('$base/release'),
      dir,
      onProgress: (received, total) {
        expect(total, _payload.length);
        progress.add(received);
      },
    );
    expect(file.path.endsWith('test_pack.sf2'), isTrue);
    expect(await file.readAsBytes(), _payload);
    expect(progress.last, _payload.length);
    expect(progress, orderedEquals(List<int>.from(progress)..sort()));
    expect(File('${file.path}.part').existsSync(), isFalse);
  });

  test('a file that does not match its SHA-256 is thrown away', () async {
    final wrong = _item('$base/release', hash: '0' * 64);
    await expectLater(
      downloadSoundLibraryItem(wrong, dir),
      throwsA(isA<SoundLibraryException>().having(
          (e) => e.reason, 'reason', SoundLibraryFailure.corrupted)),
    );
    expect(dir.listSync(), isEmpty);
  });

  test('a file of the wrong size is thrown away', () async {
    final shorter = _item('$base/release', size: _payload.length - 1);
    await expectLater(
      downloadSoundLibraryItem(shorter, dir),
      throwsA(isA<SoundLibraryException>().having(
          (e) => e.reason, 'reason', SoundLibraryFailure.corrupted)),
    );
    expect(dir.listSync(), isEmpty);
  });

  test('a server error is a network failure', () async {
    await expectLater(
      downloadSoundLibraryItem(_item('$base/missing'), dir),
      throwsA(isA<SoundLibraryException>().having(
          (e) => e.reason, 'reason', SoundLibraryFailure.network)),
    );
    expect(dir.listSync(), isEmpty);
  });

  test('a copy imported by hand under its original name counts as installed',
      () {
    final item = _item('$base/release');
    expect(item.isInstalledIn(['/data/soundfonts/Test Pack.sf2']), isTrue);
    expect(item.isInstalledIn([r'C:\sf\test_pack.sf2']), isTrue);
    expect(item.isInstalledIn(['/data/soundfonts/other.sf2']), isFalse);
  });

  test('the FG460s entry points at the project release and credits its author',
      () {
    expect(kFg460sFolkGuitar.url,
        startsWith('https://github.com/yakari/grooveforge/releases/download/'));
    expect(kFg460sFolkGuitar.sha256, hasLength(64));
    expect(kFg460sFolkGuitar.author, 'Mitrofanis George Gemitros');
    expect(kFg460sFolkGuitar.sourceUrl, contains('polyphone.io'));
  });
}
