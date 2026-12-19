import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';

extension HomeNavigation on StackRouter {
  /// Replaces the whole stack with a home page opened on [session].
  ///
  /// The stack is rebuilt instead of updated in place: the home route's page
  /// builder holds on to the page it was first built with, so an updated
  /// route keeps showing the session it opened on, which after the first
  /// server is added, or the active one removed, resolves no server at all.
  Future<void> resetToHome(SearchSession session) {
    return replaceAll([
      HomeRoute(session: session),
    ], updateExistingRoutes: false);
  }
}
