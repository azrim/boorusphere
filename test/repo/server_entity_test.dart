import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Server.searchUrlOf', () {
    test('standard rating appends rating: tag', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us',
        searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.safe);
      final url = server.searchUrlOf(option, page: 1);
      expect(url, contains('rating%3Asafe'));
      expect(url, contains('test'));
      expect(url, contains('page=1'));
    });

    test('szurubooru rating uses safety: prefix', () {
      const server = Server(
        homepage: 'https://szurubooru.test',
        searchUrl:
            'api/posts?offset={post-offset}&limit={post-limit}&tags={tags}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.safe);
      final url = server.searchUrlOf(option, page: 1);
      expect(url, contains('safety%3Asafe'));
    });

    test('philomena strips rating prefix', () {
      const server = Server(
        homepage: 'https://test.philomena.org',
        searchUrl:
            'api/v1/json/search/images?q={tags}&per_page={post-limit}&page={page-id}',
      );
      const option = PageOption(
        query: 'rating:explicit test',
        searchRating: BooruRating.explicit,
      );
      final url = server.searchUrlOf(option, page: 1);
      expect(url, isNot(contains('rating:')));
      expect(url, contains('test'));
    });

    test('paheal sends no rating filter it would read as a tag', () {
      const server = Server(
        homepage: 'https://rule34.paheal.net',
        searchUrl:
            'api/danbooru/find_posts?tags={tags}&limit={post-limit}&page={page-num}',
      );
      const browse = PageOption(searchRating: BooruRating.safe);
      final browseUrl = server.searchUrlOf(browse, page: 0);
      // The board runs no rating extension: `rating:safe` is a tag no post
      // carries, and the endpoint answered every search with count="0".
      expect(browseUrl, isNot(contains('rating')));
      expect(browseUrl, contains('tags=&'));

      const search = PageOption(query: 'cat', searchRating: BooruRating.safe);
      expect(server.searchUrlOf(search, page: 0), contains('tags=cat&'));
    });

    test('another Shimmie board keeps the filter it may understand', () {
      const server = Server(
        homepage: 'https://shimmie.example',
        searchUrl:
            'api/danbooru/find_posts?tags={tags}&limit={post-limit}&page={page-num}',
      );
      const option = PageOption(query: 'cat', searchRating: BooruRating.safe);
      // Only Paheal was measured without the extension; a Shimmie board that
      // has it must keep filtering.
      expect(server.searchUrlOf(option, page: 0), contains('rating%3Asafe'));
    });

    test('empty query sends no tag filter', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us',
        searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
      );
      const option = PageOption(query: '', searchRating: BooruRating.all);
      final url = server.searchUrlOf(option, page: 1);
      // A wildcard makes slow engines (Gelbooru) scan every tag before
      // answering, while an empty tag already means "everything".
      expect(url, contains('tags=&'));
      expect(url, isNot(contains('*')));
    });

    test('appends credentials when configured', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us',
        searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
        login: 'testuser',
        apiKey: 'testkey',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.safe);
      final url = server.searchUrlOf(option, page: 1);
      expect(url, contains('user_id=testuser'));
      expect(url, contains('api_key=testkey'));
    });

    test('does not append credentials when empty', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us',
        searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.safe);
      final url = server.searchUrlOf(option, page: 1);
      expect(url, isNot(contains('user_id=')));
      expect(url, isNot(contains('api_key=')));
    });

    test('requests use the api address when configured', () {
      const server = Server(
        id: 'Rule34',
        homepage: 'https://rule34.xxx',
        apiAddr: 'https://api.rule34.xxx',
        searchUrl:
            'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}',
        tagSuggestionUrl:
            'index.php?page=dapi&s=tag&q=index&name_pattern=%{tag-part}%&limit={post-limit}',
        postUrl: 'index.php?page=post&s=view&id={post-id}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.safe);

      expect(
        server.searchUrlOf(option, page: 1),
        startsWith('https://api.rule34.xxx/index.php?'),
      );
      expect(
        server.suggestionUrlsOf('cat'),
        startsWith('https://api.rule34.xxx/index.php?'),
      );
      // Post links stay on the homepage, the API host does not serve them.
      expect(
        server.postUrlOf(1),
        'https://rule34.xxx/index.php?page=post&s=view&id=1',
      );
    });

    test('szurubooru questionable maps to sketchy', () {
      const server = Server(
        homepage: 'https://szurubooru.test',
        searchUrl:
            'api/posts?offset={post-offset}&limit={post-limit}&tags={tags}',
      );
      const option = PageOption(
        query: 'cat',
        searchRating: BooruRating.questionable,
      );
      final url = server.searchUrlOf(option, page: 2);
      expect(url, contains('safety%3Asketchy'));
      // szurubooru uses offset, not page-id; offset = page * limit = 2 * 40 = 80
      expect(url, contains('offset=80'));
    });

    test('szurubooru explicit maps to unsafe', () {
      const server = Server(
        homepage: 'https://szurubooru.test',
        searchUrl:
            'api/posts?offset={post-offset}&limit={post-limit}&tags={tags}',
      );
      const option = PageOption(
        query: 'test',
        searchRating: BooruRating.explicit,
      );
      final url = server.searchUrlOf(option, page: 1);
      expect(url, contains('safety%3Aunsafe'));
    });

    test('substitutes post-offset for szurubooru', () {
      const server = Server(
        homepage: 'https://szurubooru.test',
        searchUrl:
            'api/posts?offset={post-offset}&limit={post-limit}&tags={tags}',
      );
      const option = PageOption(
        query: 'test',
        limit: 20,
        searchRating: BooruRating.safe,
      );
      final url = server.searchUrlOf(option, page: 3);
      // offset = page * limit = 3 * 20 = 60
      expect(url, contains('offset=60'));
      expect(url, contains('limit=20'));
    });

    test('one-based engines get the page number, not the index', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us',
        searchUrl: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.all);
      // The app counts from zero; these engines count from one, and feeding
      // them the index made the first two pages identical.
      expect(server.searchUrlOf(option, page: 0), contains('page=1'));
      expect(server.searchUrlOf(option, page: 1), contains('page=2'));
    });

    test('zero-based engines keep the raw index', () {
      const server = Server(
        homepage: 'https://safebooru.org',
        searchUrl:
            'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}',
      );
      const option = PageOption(query: 'test', searchRating: BooruRating.all);
      expect(server.searchUrlOf(option, page: 0), contains('pid=0'));
      expect(server.searchUrlOf(option, page: 1), contains('pid=1'));
    });

    test('trailing slashes on homepage or apiAddr never produce // paths', () {
      const server = Server(
        homepage: 'https://danbooru.donmai.us/',
        apiAddr: 'https://api.donmai.us///',
        searchUrl: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
        tagSuggestionUrl:
            'autocomplete.json?search[query]={tag-part}&limit={post-limit}',
        postUrl: 'posts/{post-id}',
      );
      const option = PageOption(query: 'cat', searchRating: BooruRating.all);

      expect(
        server.searchUrlOf(option, page: 0),
        startsWith('https://api.donmai.us/posts.json?'),
      );
      expect(
        server.suggestionUrlsOf('ca'),
        startsWith('https://api.donmai.us/autocomplete.json?'),
      );
      expect(server.postUrlOf(42), 'https://danbooru.donmai.us/posts/42');
    });

    test('searchUrlOf handles literal percent characters without throwing', () {
      const server = Server(
        homepage: 'https://custom.test',
        searchUrl:
            'search?tags={tags}&pattern=%25%foo%&page={page-id}&limit={post-limit}',
      );
      const option = PageOption(query: 'cat', searchRating: BooruRating.all);

      final url = server.searchUrlOf(option, page: 0);
      expect(url, contains('tags=cat'));
      expect(url, contains('pattern=%25%foo%'));
    });

    test('philomena and paheal strip negated rating qualifiers cleanly', () {
      const philomena = Server(
        homepage: 'https://test.philomena.org',
        searchUrl:
            'api/v1/json/search/images?q={tags}&per_page={post-limit}&page={page-num}',
      );
      const paheal = Server(
        homepage: 'https://rule34.paheal.net',
        searchUrl:
            'api/danbooru/find_posts?tags={tags}&limit={post-limit}&page={page-num}',
      );
      const option = PageOption(
        query: '-rating:explicit test',
        searchRating: BooruRating.all,
      );

      final philoUrl = philomena.searchUrlOf(option, page: 0);
      final pahealUrl = paheal.searchUrlOf(option, page: 0);
      expect(philoUrl, contains('q=test&'));
      expect(pahealUrl, contains('tags=test&'));
    });
  });
}
