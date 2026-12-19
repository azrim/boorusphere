import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/routes/app_page_route.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:flutter/widgets.dart';

@AutoRouterConfig()
class AppRouter extends RootStackRouter {
  static PageRoute<T> _routeBuilder<T>(
    BuildContext context,
    Widget child,
    RouteSettings? settings,
  ) {
    return AppPageRoute(settings: settings, builder: (context) => child);
  }

  static PageRoute<T> _homeRouteBuilder<T>(
    BuildContext context,
    Widget child,
    RouteSettings? settings,
  ) {
    return AppPageRoute(
      settings: settings,
      builder: (context) => child,
      motion: AppPageMotion.root,
    );
  }

  @override
  final List<AutoRoute> routes = [
    AutoRoute(page: InitialDirectorRoute.page, path: '/'),
    CustomRoute(page: HomeRoute.page, customRouteBuilder: _homeRouteBuilder),
    CustomRoute(page: DownloadsRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(
      page: ServerEditorRoute.page,
      customRouteBuilder: _routeBuilder,
    ),
    CustomRoute(page: ServerAddRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: ServerRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(
      page: ServerPresetRoute.page,
      customRouteBuilder: _routeBuilder,
    ),
    CustomRoute(page: TagsBlockerRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: SettingsRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(
      page: SettingsCategoryRoute.page,
      customRouteBuilder: _routeBuilder,
    ),
    CustomRoute(
      page: GestureSettingsRoute.page,
      customRouteBuilder: _routeBuilder,
    ),
    CustomRoute(page: DataBackupRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: AppLockRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: AboutRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: ChangelogRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: LicensesRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(page: FavoritesRoute.page, customRouteBuilder: _routeBuilder),
    CustomRoute(
      page: WebChallengeRoute.page,
      customRouteBuilder: _routeBuilder,
    ),
  ];
}
