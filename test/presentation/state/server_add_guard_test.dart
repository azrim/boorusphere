import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../utils/hive.dart';

/// A repo whose start-up healing fails on a write after the box itself opened
/// and still holds the user's entries.
class _FailingHealRepo extends UserServerRepo {
  _FailingHealRepo({required super.defaultServers, required super.box});

  @override
  Future<void> populate({bool seedDefaults = true}) async {
    throw Exception('heal pass failed to write');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HiveTestContainer hive;

  setUpAll(() async {
    hive = HiveTestContainer();
    await UserSettingsRepo.prepare();
    await UserServerRepo.prepare();
  });

  tearDownAll(() async => hive.dispose());

  test(
    'a stored entry is not replaced while the list failed to load',
    () async {
      const preset = Server(id: 'Danbooru', homepage: 'https://danbooru.test');
      final box = Hive.box<Server>(UserServerRepo.key);
      await box.put(preset.key, preset.copyWith(login: 'me', apiKey: 'key'));

      final container = ProviderContainer(
        overrides: [
          defaultServersProvider.overrideWithValue({preset.key: preset}),
          serverRepoProvider.overrideWith(
            (ref) => _FailingHealRepo(
              defaultServers: {preset.key: preset},
              box: box,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(serverStateProvider, (_, _) {}, fireImmediately: true);
      final servers = container.read(serverStateProvider.notifier);

      // The boot reports the failure and the home screen offers the presets.
      await expectLater(servers.populate(seedDefaults: false), throwsException);
      expect(container.read(serverStateProvider), isEmpty);

      await expectLater(
        servers.add(preset),
        throwsA(isA<ServerAlreadyExistsException>()),
      );
      expect(box.get(preset.key)?.login, 'me');
      expect(box.get(preset.key)?.apiKey, 'key');
    },
  );
}
