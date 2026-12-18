import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final sessionProvider = Provider<String>((_) => 'initial');

// Guards the assumption behind HomePage's per-session ProviderScope key:
// when ProviderScope rebuilds with a new overrideWith closure, Riverpod
// does not re-run an override whose provider is already initialized, so a
// reused route page would keep answering with the session it was created
// under. The scope therefore has to be recreated (via its key) for a new
// session to take effect.
void main() {
  test('updateOverrides keeps the value of an initialized override', () {
    final container = ProviderContainer(
      overrides: [sessionProvider.overrideWith((_) => 'first')],
    );
    expect(container.read(sessionProvider), 'first');

    container.updateOverrides([sessionProvider.overrideWith((_) => 'second')]);
    expect(container.read(sessionProvider), 'first');
    container.dispose();
  });
}
