import 'dart:async';
import 'dart:io';

import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('shared_storage_handle_test');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'coalesces concurrent init calls behind one permission request',
    () async {
      var calls = 0;
      final gate = Completer<void>();
      final handle = SharedStorageHandle(
        downloadPath: tempDir.path,
        requestStoragePermission: () {
          calls++;
          return gate.future;
        },
      );

      final first = handle.init();
      final second = handle.init();
      await Future<void>.delayed(Duration.zero);

      expect(calls, 1);
      expect(Directory(handle.path).existsSync(), isFalse);

      gate.complete();
      expect(await Future.wait([first, second]), [true, true]);
      expect(Directory(handle.path).existsSync(), isTrue);
    },
  );

  test('retries permission request after a failure', () async {
    var calls = 0;
    final handle = SharedStorageHandle(
      downloadPath: tempDir.path,
      requestStoragePermission: () async {
        calls++;
        if (calls == 1) {
          throw StateError('transient permission error');
        }
      },
    );

    expect(await handle.init(), isTrue);
    expect(await handle.init(), isTrue);
    expect(calls, 2);
  });
}
