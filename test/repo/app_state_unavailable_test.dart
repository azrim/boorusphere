import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../utils/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final hiveContainer = HiveTestContainer();

  tearDownAll(() async {
    await hiveContainer.dispose();
  });

  test('a store boot could not open still answers the home page', () async {
    final ref = ProviderContainer();
    addTearDown(ref.dispose);

    final repo = ref.read(appStateRepoProvider);
    expect(repo.isPersistent, isFalse);
    expect(repo.version, AppVersion.zero);
    await expectLater(
      repo.storeVersion(AppVersion.fromString('3.0.0')),
      completes,
    );
    expect(repo.version, AppVersion.zero);
  });
}
