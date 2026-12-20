import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/repository/app_state_repo.dart';
import 'package:hive_ce/hive.dart';

class CurrentAppStateRepo implements AppStateRepo {
  CurrentAppStateRepo(this.box);

  /// The open box, or null when boot could not open it.
  ///
  /// The box only holds the installed-version stamp, so a missing one costs
  /// the "What's new" sheet and the post-upgrade cleanup for that run, never
  /// the screen that reads it.
  final Box? box;

  @override
  bool get isPersistent => box != null;

  @override
  AppVersion get version {
    final vstr = box?.get(_versionKey);
    if (vstr == null) {
      return AppVersion.zero;
    }

    return AppVersion.fromString(vstr);
  }

  @override
  Future<void> storeVersion(AppVersion version) async {
    await box?.put(_versionKey, version.toString());
  }

  static const _boxName = 'app_state';
  static const _versionKey = 'installed_version';

  /// The box boot opened, or null when that failed.
  static Box? openBox() {
    return Hive.isBoxOpen(_boxName) ? Hive.box(_boxName) : null;
  }

  static Future<void> prepare() async {
    await Hive.openBox(_boxName);
  }
}
