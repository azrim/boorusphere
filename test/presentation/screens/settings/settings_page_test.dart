import 'dart:io';

import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/app_lock/secure_app_lock_repo.dart';
import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/screens/settings/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import '../../state/app_version_test.dart';

class _FakeSharedStorageHandle extends SharedStorageHandle {
  _FakeSharedStorageHandle() : super(downloadPath: Directory.systemTemp.path);

  @override
  Future<bool> readIsHidden() async => false;
}

class _MockMediaCache extends Mock implements MediaCache {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserSettingsRepo settings;
  late _MockMediaCache cache;

  setUp(() {
    settings = UserSettingsRepo(null);
    cache = _MockMediaCache();
    when(
      () => cache.stats(),
    ).thenAnswer((_) async => const MediaCacheStats(bytes: 0, count: 0));
  });

  Widget harness({required Widget child}) {
    return ProviderScope(
      overrides: [
        envRepoProvider.overrideWithValue(FakeEnvRepo()),
        settingsRepoProvider.overrideWithValue(settings),
        sharedStorageHandleProvider.overrideWithValue(
          _FakeSharedStorageHandle(),
        ),
        appLockRepoProvider.overrideWithValue(const DisabledAppLockRepo()),
        mediaCacheProvider.overrideWithValue(cache),
      ],
      child: TranslationProvider(child: MaterialApp(home: child)),
    );
  }

  testWidgets('SettingsPage renders all sections when pushed on a route', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsPage(),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(t.settings.hideMedia.title), findsOneWidget);
    expect(find.text(t.downloads.quality), findsOneWidget);
    expect(find.text(t.settings.interface.toUpperCase()), findsOneWidget);
  });
}
