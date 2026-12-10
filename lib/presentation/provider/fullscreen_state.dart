import 'dart:async';

import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/utils/system_bars.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'fullscreen_state.g.dart';

@riverpod
class FullscreenState extends _$FullscreenState {
  List<DeviceOrientation> _lastOrientations = [];

  @override
  bool build() {
    // The dispose callback must not touch `ref`, so the platform check it needs
    // is resolved while the provider is still alive.
    final sdkVersion = ref.read(envRepoProvider).sdkVersion;
    ref.onDispose(() => _reset(sdkVersion));
    _lastOrientations = [];
    return false;
  }

  Future<void> toggle({bool shouldLandscape = false}) async {
    state = !state;
    final orientations = state && shouldLandscape
        ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : <DeviceOrientation>[];

    if (orientations != _lastOrientations) {
      _lastOrientations = orientations;
      await SystemChrome.setPreferredOrientations(orientations);
    }

    if (state) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemBars.setFullscreen(true);
    } else {
      await unfullscreen();
    }
  }

  Future<void> unfullscreen() {
    return _unfullscreen(ref.read(envRepoProvider).sdkVersion);
  }

  static Future<void> _unfullscreen(int sdkVersion) async {
    if (sdkVersion < 29) {
      // SDK 28 and below ignores edgeToEdge, so we have to manually reenable them
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
      );
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    await SystemBars.setFullscreen(false);
  }

  void reset() {
    // Restoring the platform state is not enough: this provider can outlive
    // the page that asked for fullscreen (the viewer is non-opaque and stays
    // mounted under a pushed route), and a stacked viewer reads the same flag.
    // Dropping it here keeps the toggle honest with the system bars.
    state = false;
    _reset(ref.read(envRepoProvider).sdkVersion);
  }

  void _reset(int sdkVersion) {
    unawaited(SystemChrome.setPreferredOrientations([]));
    unawaited(_unfullscreen(sdkVersion));
  }
}
