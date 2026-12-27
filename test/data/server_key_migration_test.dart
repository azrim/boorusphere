import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';

class FakeBox extends Mock implements Box<Server> {}

void main() {
  test('legacy key survives when writing migrated key fails', () async {
    const server = Server(id: 'legacy', homepage: 'https://example.test');
    final rows = <String, Server>{'legacy': server};
    final box = FakeBox();
    when(() => box.isEmpty).thenAnswer((_) => rows.isEmpty);
    when(box.toMap).thenAnswer((_) => Map<dynamic, Server>.from(rows));
    when(() => box.delete('legacy')).thenAnswer((_) async {
      rows.remove('legacy');
    });
    when(
      () => box.put('@legacy', server),
    ).thenThrow(StateError('write failed'));
    final repo = UserServerRepo(defaultServers: {'@preset': server}, box: box);
    await expectLater(repo.populate(), throwsStateError);
    expect(rows, {'legacy': server});
  });

  test('a conflicting migrated key keeps both servers', () async {
    const legacy = Server(id: 'legacy', homepage: 'https://old.test');
    const current = Server(id: 'legacy', homepage: 'https://new.test');
    final rows = <String, Server>{'legacy': legacy, '@legacy': current};
    final box = FakeBox();
    when(() => box.isEmpty).thenReturn(false);
    when(box.toMap).thenAnswer((_) => Map<dynamic, Server>.from(rows));
    when(() => box.get('@legacy')).thenReturn(current);
    when(box.flush).thenAnswer((_) async {});
    final repo = UserServerRepo(defaultServers: {'@preset': current}, box: box);
    await repo.populate();
    expect(rows, {'legacy': legacy, '@legacy': current});
    verifyNever(() => box.delete('legacy'));
  });
}
