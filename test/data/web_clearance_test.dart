import 'package:boorusphere/data/repository/web_clearance/web_clearance_repo.dart';
import 'package:boorusphere/utils/http/cloudflare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../utils/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final hiveContainer = HiveTestContainer();
  tearDownAll(hiveContainer.dispose);

  group('WebClearance', () {
    test('round-trips through the stored form', () {
      const clearance = WebClearance(
        userAgent: 'Mozilla/5.0 (Linux; Android 14)',
        cookies: 'cf_clearance=abc; __cf_bm=def',
      );

      expect(WebClearance.tryParse(clearance.encode()), clearance);
    });

    test('refuses what an older or hand-written entry could hold', () {
      expect(WebClearance.tryParse(null), isNull);
      expect(WebClearance.tryParse('not json'), isNull);
      expect(WebClearance.tryParse('{"ua": "x"}'), isNull);
      expect(WebClearance.tryParse('{"ua": "", "cookie": "a=1"}'), isNull);
      expect(WebClearance.tryParse('{"ua": "x", "cookie": ""}'), isNull);
    });
  });

  group('WebClearanceRepo', () {
    test('answers for the host that solved it and its subdomains', () async {
      final repo = WebClearanceRepo(null);
      await repo.save(
        host: 'danbooru.donmai.us',
        userAgent: 'agent',
        cookies: 'cf_clearance=abc',
      );

      expect(repo.forHost('danbooru.donmai.us')?.cookies, 'cf_clearance=abc');
      expect(repo.forHost('DANBOORU.donmai.us')?.cookies, 'cf_clearance=abc');
      expect(repo.forHost('safebooru.donmai.us'), isNull);
      expect(repo.forHost('example.com'), isNull);
    });

    test('prefers the most specific entry', () async {
      final repo = WebClearanceRepo(null);
      await repo.save(
        host: 'donmai.us',
        userAgent: 'site agent',
        cookies: 'site=1',
      );
      await repo.save(
        host: 'cdn.donmai.us',
        userAgent: 'cdn agent',
        cookies: 'cdn=1',
      );

      expect(repo.forHost('cdn.donmai.us')?.cookies, 'cdn=1');
      expect(repo.forHost('danbooru.donmai.us')?.cookies, 'site=1');
    });

    test('a host prefix does not count as a parent', () async {
      final repo = WebClearanceRepo(null);
      await repo.save(
        host: 'donmai.us',
        userAgent: 'agent',
        cookies: 'cf_clearance=abc',
      );

      expect(repo.forHost('notdonmai.us'), isNull);
    });

    test(
      'refuses an empty answer, which would clear a working session',
      () async {
        final repo = WebClearanceRepo(null);
        await repo.save(host: 'a.test', userAgent: 'agent', cookies: 'a=1');
        await repo.save(host: 'a.test', userAgent: '', cookies: 'b=2');
        await repo.save(host: 'a.test', userAgent: 'agent', cookies: '');

        expect(repo.forHost('a.test')?.cookies, 'a=1');
      },
    );

    test('persists to the box it was given', () async {
      final box = await Hive.openBox<String>(WebClearanceRepo.key);
      addTearDown(() async {
        await Hive.deleteBoxFromDisk(WebClearanceRepo.key);
      });

      final repo = WebClearanceRepo(box);
      await repo.save(
        host: 'danbooru.donmai.us',
        userAgent: 'agent',
        cookies: 'cf_clearance=abc',
      );

      final reopened = WebClearanceRepo(box);
      expect(reopened.forHost('danbooru.donmai.us')?.userAgent, 'agent');
      expect(
        reopened.forHost('danbooru.donmai.us')?.cookies,
        'cf_clearance=abc',
      );
    });

    test(
      'normalizes mixed-case host keys so updates do not get shadowed',
      () async {
        final box = await Hive.openBox<String>(WebClearanceRepo.key);
        addTearDown(() async {
          await Hive.deleteBoxFromDisk(WebClearanceRepo.key);
        });

        final repo = WebClearanceRepo(box);
        await repo.save(
          host: 'Danbooru.Donmai.US',
          userAgent: 'agent-1',
          cookies: 'cf_clearance=old',
        );
        await repo.save(
          host: 'danbooru.donmai.us',
          userAgent: 'agent-2',
          cookies: 'cf_clearance=new',
        );

        expect(repo.forHost('danbooru.donmai.us')?.cookies, 'cf_clearance=new');
        expect(repo.forHost('DANBOORU.DONMAI.US')?.userAgent, 'agent-2');

        final reopened = WebClearanceRepo(box);
        expect(
          reopened.forHost('danbooru.donmai.us')?.cookies,
          'cf_clearance=new',
        );
        expect(reopened.forHost('danbooru.donmai.us')?.userAgent, 'agent-2');
      },
    );
  });

  group('Cloudflare clearance origin and token helpers', () {
    test(
      'sameClearanceSite matches site subdomains while isolating ccTLDs, multi-tenant boards, and IPs',
      () {
        expect(
          sameClearanceSite(
            Uri.parse('https://danbooru.donmai.us'),
            Uri.parse('https://cdn.donmai.us'),
          ),
          isTrue,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://www.booru.co.jp'),
            Uri.parse('https://img.booru.co.jp'),
          ),
          isTrue,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://www.booru.co.jp'),
            Uri.parse('https://ads.other.co.jp'),
          ),
          isFalse,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://booru.co.uk'),
            Uri.parse('https://tracker.co.uk'),
          ),
          isFalse,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://board1.booru.org'),
            Uri.parse('https://img.board1.booru.org'),
          ),
          isTrue,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://board1.booru.org'),
            Uri.parse('https://board2.booru.org'),
          ),
          isFalse,
        );
        expect(
          sameClearanceSite(
            Uri.parse('https://board1.booru.org'),
            Uri.parse('https://booru.org'),
          ),
          isFalse,
        );
        expect(
          sameClearanceSite(
            Uri.parse('http://203.0.113.10'),
            Uri.parse('http://198.51.113.10'),
          ),
          isFalse,
        );
        expect(
          sameClearanceSite(
            Uri.parse('http://203.0.113.10:8080'),
            Uri.parse('http://203.0.113.10:9090'),
          ),
          isTrue,
        );
      },
    );

    test(
      'candidateClearanceOrigins includes sibling and custom apiSite while dropping third-party trackers',
      () {
        final origins = candidateClearanceOrigins(
          site: Uri.parse('https://www.rule34.xxx'),
          apiSite: Uri.parse('https://api.rule34.xxx'),
          resourceOrigins: [
            Uri.parse('https://img.rule34.xxx'),
            Uri.parse('https://analytics.example.net'),
          ],
        );

        expect(origins.map((it) => it.host).toSet(), {
          'www.rule34.xxx',
          'api.rule34.xxx',
          'img.rule34.xxx',
        });
      },
    );

    test('retainSites keeps the sessions of the servers still listed, CDN '
        'hosts included, and drops the rest', () async {
      final repo = WebClearanceRepo(null);
      for (final host in ['danbooru.donmai.us', 'cdn.donmai.us', 'e621.net']) {
        await repo.save(host: host, userAgent: 'agent', cookies: 'cf_x=1');
      }

      await repo.retainSites([Uri.parse('https://safebooru.donmai.us')]);

      expect(repo.forHost('danbooru.donmai.us'), isNotNull);
      expect(repo.forHost('cdn.donmai.us'), isNotNull);
      expect(repo.forHost('e621.net'), isNull);
    });

    test('retainSites removes the dropped entries from the box', () async {
      final box = await Hive.openBox<String>('${WebClearanceRepo.key}_retain');
      await WebClearanceRepo(
        box,
      ).save(host: 'e621.net', userAgent: 'agent', cookies: 'cf_x=1');

      await WebClearanceRepo(box).retainSites(const []);

      expect(box.isEmpty, isTrue);
      expect(WebClearanceRepo(box).forHost('e621.net'), isNull);
    });

    test('isClearanceCookieName keeps only the Cloudflare cookies', () {
      expect(isClearanceCookieName('cf_clearance'), isTrue);
      expect(isClearanceCookieName('__cf_bm'), isTrue);
      expect(isClearanceCookieName('cf_chl_rc_m'), isTrue);
      expect(isClearanceCookieName('_danbooru2_session'), isFalse);
    });

    test('extractClearanceTokens reads non-empty cf_clearance values', () {
      expect(
        extractClearanceTokens('session=1; cf_clearance=stale_tok; __cf_bm=2'),
        {'stale_tok'},
      );
      expect(extractClearanceTokens('session=1; cf_clearance='), isEmpty);
      expect(extractClearanceTokens(null), isEmpty);
    });
  });
}
