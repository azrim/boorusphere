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

  Widget opener(Widget page) {
    return harness(
      child: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => page));
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('SettingsPage lists every category when pushed on a route', (
    tester,
  ) async {
    await tester.pumpWidget(opener(const SettingsPage()));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final title in [
      t.settings.categories.appearance,
      t.settings.categories.browsing,
      t.settings.viewer.title,
      t.settings.categories.safety,
      t.downloads.title,
      t.settings.categories.storage,
      t.settings.categories.about,
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
  });

  for (final category in SettingsCategory.values) {
    testWidgets('$category page renders when pushed on a route', (
      tester,
    ) async {
      await tester.pumpWidget(opener(SettingsCategoryPage(category: category)));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ListTile), findsWidgets);
    });
  }

  testWidgets('the downloads page holds its two rows', (tester) async {
    await tester.pumpWidget(
      opener(const SettingsCategoryPage(category: SettingsCategory.downloads)),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text(t.settings.hideMedia.title), findsOneWidget);
    expect(find.text(t.downloads.quality), findsOneWidget);
  });
}
