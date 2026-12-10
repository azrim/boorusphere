import 'package:boorusphere/utils/logger.dart';
import 'package:flutter/services.dart';

/// Controls native Android system bar visibility via WindowInsetsControllerCompat.
class SystemBars {
  const SystemBars._();

  static const MethodChannel _channel = MethodChannel(
    'io.chaldeaprjkt.boorusphere/system_bars',
  );

  static Future<void> setFullscreen(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setFullscreen', {'enabled': enabled});
    } on MissingPluginException {
      // Test harnesses and unsupported platforms have no native window.
    } on PlatformException catch (e, stack) {
      mainLog.w('System bars: failed to set fullscreen=$enabled', e, stack);
    }
  }
}
