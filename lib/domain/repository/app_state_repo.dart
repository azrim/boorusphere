import 'package:boorusphere/data/repository/version/entity/app_version.dart';

abstract interface class AppStateRepo {
  /// Whether the stored state survives this run. A store that could not be
  /// opened answers [version] as [AppVersion.zero] every time.
  bool get isPersistent;

  AppVersion get version;
  Future<void> storeVersion(AppVersion version);
}
