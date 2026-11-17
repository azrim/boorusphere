import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:boorusphere/utils/apk_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('apk_file_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Uint8List buildZipBytes({String comment = ''}) {
    final archive = Archive()
      ..comment = comment
      ..addFile(ArchiveFile('classes.dex', 4, [1, 2, 3, 4]));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  test('accepts a valid zip archive', () {
    final file = File(p.join(tempDir.path, 'valid.apk'))
      ..writeAsBytesSync(buildZipBytes());

    expect(isValidApkFile(file), isTrue);
  });

  test('accepts a valid zip archive with a trailing comment', () {
    final file = File(p.join(tempDir.path, 'commented.apk'))
      ..writeAsBytesSync(buildZipBytes(comment: 'signed-release'));

    expect(isValidApkFile(file), isTrue);
  });

  test('rejects a truncated zip archive missing EOCD', () {
    final bytes = buildZipBytes();
    final truncated = bytes.sublist(0, bytes.length - 10);
    final file = File(p.join(tempDir.path, 'truncated.apk'))
      ..writeAsBytesSync(truncated);

    expect(isValidApkFile(file), isFalse);
  });

  test('rejects an HTML payload', () {
    final file = File(p.join(tempDir.path, 'error.apk'))
      ..writeAsStringSync('<!DOCTYPE html><html><body>502</body></html>');

    expect(isValidApkFile(file), isFalse);
  });

  test('rejects empty and missing files', () {
    final empty = File(p.join(tempDir.path, 'empty.apk'))..writeAsBytesSync([]);
    final missing = File(p.join(tempDir.path, 'missing.apk'));

    expect(isValidApkFile(empty), isFalse);
    expect(isValidApkFile(missing), isFalse);
  });
}
