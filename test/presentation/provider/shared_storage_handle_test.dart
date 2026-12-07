import 'dart:io';

import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late SharedStorageHandle storage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('shared_storage_handle');
    storage = SharedStorageHandle(downloadPath: tempDir.path);
    Directory(storage.path).createSync(recursive: true);
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  File writeFile(String name, List<int> bytes) {
    final file = File(p.join(storage.path, name));
    file.writeAsBytesSync(bytes);
    return file;
  }

  group('SharedStorageHandle subfolders', () {
    test('createSubDir makes nested folders', () {
      final dir = storage.createSubDir('Server/Nested');

      expect(dir.existsSync(), isTrue);
      expect(p.isWithin(storage.path, dir.path), isTrue);
    });

    test('a file inside a subfolder is found and validated by its path', () {
      final dir = storage.createSubDir('Server');
      File(
        p.join(dir.path, 'photo.jpg'),
      ).writeAsBytesSync(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      expect(storage.fileExists('Server/photo.jpg'), isTrue);
      expect(storage.isValidMedia('Server/photo.jpg'), isTrue);
    });
  });

  group('SharedStorageHandle.fileSize', () {
    test('reports the number of bytes written', () {
      writeFile('photo.jpg', const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      expect(storage.fileSize('photo.jpg'), 6);
    });

    test('resolves a file inside a subfolder', () {
      final dir = storage.createSubDir('Server');
      File(
        p.join(dir.path, 'photo.jpg'),
      ).writeAsBytesSync(const [0xFF, 0xD8, 0xFF]);

      expect(storage.fileSize('Server/photo.jpg'), 3);
    });

    test('reports null for a missing file', () {
      expect(storage.fileSize('missing.jpg'), isNull);
    });

    test('accepts an absolute path outside the download folder', () {
      final file = File(p.join(tempDir.path, 'temp.m4v'))
        ..writeAsBytesSync(const [0, 1, 2, 3, 4]);

      expect(storage.fileSize(file.path), 5);
    });
  });

  group('SharedStorageHandle nomedia writes', () {
    test('the last toggle asked is the one that stands', () async {
      // Overlapped on purpose: the marker write used to read the file first,
      // so a second flip arriving before the first landed saw "not there" and
      // the folder stayed hidden after the switch said otherwise.
      final hiding = storage.writeNomedia(true);
      final showing = storage.writeNomedia(false);
      await Future.wait([hiding, showing]);

      expect(storage.isHidden, isFalse);
    });

    test('a toggle asked first is not lost by the one after it', () async {
      final showing = storage.writeNomedia(false);
      final hiding = storage.writeNomedia(true);
      await Future.wait([showing, hiding]);

      expect(storage.isHidden, isTrue);
    });

    test('asking twice in a row leaves one marker', () async {
      await storage.writeNomedia(true);
      await storage.writeNomedia(true);

      expect(storage.isHidden, isTrue);
      expect(
        Directory(
          storage.path,
        ).listSync().where((it) => p.basename(it.path) == '.nomedia'),
        hasLength(1),
      );
    });

    test('cachedIsHidden tracks disk reads and nomedia writes', () async {
      expect(storage.cachedIsHidden, isNull);
      expect(await storage.readIsHidden(), isFalse);
      expect(storage.cachedIsHidden, isFalse);

      await storage.writeNomedia(true);
      expect(storage.cachedIsHidden, isTrue);
      expect(await storage.readIsHidden(), isTrue);

      await storage.writeNomedia(false);
      expect(storage.cachedIsHidden, isFalse);
      expect(await storage.readIsHidden(), isFalse);
    });
  });

  group('SharedStorageHandle.isValidMedia', () {
    test('rejects an empty file', () {
      writeFile('empty.jpg', const []);

      expect(storage.isValidMedia('empty.jpg'), isFalse);
    });

    test('rejects a file that does not exist', () {
      expect(storage.isValidMedia('missing.jpg'), isFalse);
    });

    test('accepts a file with the jpeg signature', () {
      writeFile('photo.jpg', const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

      expect(storage.isValidMedia('photo.jpg'), isTrue);
    });

    test('accepts a signature even when the extension disagrees', () {
      writeFile('download.jpg', const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);

      expect(storage.isValidMedia('download.jpg'), isTrue);
    });

    test('rejects an HTML page served for a media extension', () {
      writeFile(
        'page.jpg',
        '<!DOCTYPE html><html><body>blocked</body>'.codeUnits,
      );

      expect(storage.isValidMedia('page.jpg'), isFalse);
    });

    test('rejects markup leading with whitespace', () {
      writeFile('spaced.jpg', '\n  <html></html>'.codeUnits);

      expect(storage.isValidMedia('spaced.jpg'), isFalse);
    });

    test('accepts unknown extensions unless the head is markup', () {
      writeFile('blob.dat', 'PLAINBYTES'.codeUnits);

      expect(storage.isValidMedia('blob.dat'), isTrue);
    });

    test('accepts an absolute path outside the download folder', () {
      final file = File(p.join(tempDir.path, 'temp.m4v'))
        ..writeAsBytesSync(const [
          0x00,
          0x00,
          0x00,
          0x18,
          0x66,
          0x74,
          0x79,
          0x70,
        ]);

      expect(storage.isValidMedia(file.path), isTrue);
    });

    test('accepts webm and mkv files with an EBML header', () {
      const ebmlHead = <int>[0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81];
      writeFile('clip.webm', ebmlHead);
      writeFile('clip.mkv', ebmlHead);

      expect(storage.isValidMedia('clip.webm'), isTrue);
      expect(storage.isValidMedia('clip.mkv'), isTrue);
    });

    test('rejects HTML served for webm and mkv extensions', () {
      const htmlHead = '<!DOCTYPE html><html><body>blocked</body>';
      writeFile('blocked.webm', htmlHead.codeUnits);
      writeFile('blocked.mkv', htmlHead.codeUnits);

      expect(storage.isValidMedia('blocked.webm'), isFalse);
      expect(storage.isValidMedia('blocked.mkv'), isFalse);
    });
  });
}
