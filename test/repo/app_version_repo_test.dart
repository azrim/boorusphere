import 'package:boorusphere/data/repository/env/fallback_env_repo.dart';
import 'package:boorusphere/data/repository/version/app_version_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the releases API with [apiError] and serves a newer pubspec.
class _FakeGithub extends Interceptor {
  _FakeGithub(this.apiError);

  final DioException Function(RequestOptions) apiError;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.uri.host == 'api.github.com') {
      handler.reject(apiError(options));
      return;
    }
    handler.resolve(
      Response(
        requestOptions: options,
        statusCode: 200,
        data: 'name: boorusphere\nversion: 9.9.9+1\n',
      ),
    );
  }
}

AppVersionRepo _repo(DioException Function(RequestOptions) apiError) {
  final client = Dio()..interceptors.add(_FakeGithub(apiError));
  return AppVersionRepo(envRepo: const FallbackEnvRepo(), client: client);
}

void main() {
  test('a rate-limited releases API does not fall back to pubspec', () async {
    final repo = _repo(
      (options) => DioException.badResponse(
        statusCode: 403,
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 403),
      ),
    );

    expect(await repo.fetch(), AppVersion.zero);
  });

  test('an unreachable releases API still falls back to pubspec', () async {
    final repo = _repo(
      (options) => DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
    );

    expect(await repo.fetch(), AppVersion.fromString('9.9.9+1'));
  });
}
