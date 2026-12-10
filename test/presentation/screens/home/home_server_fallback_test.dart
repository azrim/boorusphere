import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/routes/app_route_observer.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _StubServerState extends ServerState {
  _StubServerState(this._servers);

  final List<Server> _servers;

  @override
  Iterable<Server> build() => _servers;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const alpha = Server(id: 'Alpha', homepage: 'https://alpha.test');

  testWidgets('AppRouteObserver does not restore a deleted server on pop', (
    tester,
  ) async {
    late WidgetRef capturedRef;
    final ref = ProviderContainer(
      overrides: [
        settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
        serverStateProvider.overrideWith(() => _StubServerState([alpha])),
      ],
    );
    final sub = ref.listen(serverSettingStateProvider, (_, _) {});
    await ref
        .read(serverSettingStateProvider.notifier)
        .setLastActiveId('Alpha');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ref,
        child: MaterialApp(
          home: Consumer(
            builder: (context, widgetRef, _) {
              capturedRef = widgetRef;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final observer = AppRouteObserver(capturedRef);
    final staleHomeRoute = PageRouteBuilder<void>(
      settings: const RouteSettings(
        name: HomeRoute.name,
        arguments: HomeRouteArgs(session: SearchSession(serverId: 'Beta')),
      ),
      pageBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    final topRoute = PageRouteBuilder<void>(
      settings: const RouteSettings(name: ServerRoute.name),
      pageBuilder: (_, _, _) => const SizedBox.shrink(),
    );

    observer.didPop(topRoute, staleHomeRoute);
    await tester.pump();

    expect(ref.read(serverSettingStateProvider).lastActiveId, 'Alpha');

    await tester.pumpWidget(const SizedBox.shrink());
    sub.close();
    ref.dispose();
    await tester.pump();
  });
}
