import 'dart:async';

import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Named haptic feedback slots wired through the theme so events stay at a
/// deliberate intensity ceiling and any silence is explicit (`null`).
@immutable
class AppHaptics extends ThemeExtension<AppHaptics> {
  const AppHaptics({
    this.select,
    this.commit,
    this.reject,
    this.contextMenu,
    this.success,
  });

  /// Default event-to-intensity map for interactive feedback.
  static const AppHaptics standard = AppHaptics(
    select: HapticFeedback.selectionClick,
    commit: HapticFeedback.lightImpact,
    reject: HapticFeedback.lightImpact,
    contextMenu: HapticFeedback.mediumImpact,
    success: HapticFeedback.mediumImpact,
  );

  /// Light tick for selection, toggle, or stepper changes.
  final Future<void> Function()? select;

  /// Tactile confirmation when a state mutation commits.
  final Future<void> Function()? commit;

  /// Light acknowledgment for rejected input (never heavyImpact).
  final Future<void> Function()? reject;

  /// Deliberate long-press acknowledgment opening a context menu.
  final Future<void> Function()? contextMenu;

  /// Stronger routine feedback for milestone completion such as unlock.
  final Future<void> Function()? success;

  static AppHaptics of(BuildContext context) {
    return Theme.of(context).extension<AppHaptics>() ?? standard;
  }

  @override
  AppHaptics copyWith({
    Future<void> Function()? select,
    Future<void> Function()? commit,
    Future<void> Function()? reject,
    Future<void> Function()? contextMenu,
    Future<void> Function()? success,
  }) {
    return AppHaptics(
      select: select ?? this.select,
      commit: commit ?? this.commit,
      reject: reject ?? this.reject,
      contextMenu: contextMenu ?? this.contextMenu,
      success: success ?? this.success,
    );
  }

  @override
  AppHaptics lerp(ThemeExtension<AppHaptics>? other, double t) {
    if (other is! AppHaptics) return this;
    return t < 0.5 ? this : other;
  }

  @override
  bool operator ==(Object other) {
    return other is AppHaptics &&
        other.select == select &&
        other.commit == commit &&
        other.reject == reject &&
        other.contextMenu == contextMenu &&
        other.success == success;
  }

  @override
  int get hashCode => Object.hash(select, commit, reject, contextMenu, success);
}

/// Fires [slot] once when in-app haptic feedback is enabled.
void fireHaptic(WidgetRef ref, Future<void> Function()? slot) {
  if (!ref.read(uiSettingStateProvider).haptics) return;
  if (slot != null) unawaited(slot());
}
