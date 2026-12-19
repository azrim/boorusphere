import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/app_surfaces.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/wordmark.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Brand header: the wordmark with the theme quick-action on the trailing
/// edge.
class HomeDrawerHeader extends ConsumerWidget {
  const HomeDrawerHeader({super.key});

  String _themeLabelOf(BuildContext context, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return context.t.sidebar.themeDark;
      case ThemeMode.light:
        return context.t.sidebar.themeLight;
      default:
        return context.t.sidebar.themeSystem;
    }
  }

  IconData _themeIconOf(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.dark:
        return Icons.brightness_2;
      case ThemeMode.light:
        return Icons.brightness_high;
      default:
        return Icons.brightness_auto;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = context.colorScheme;
    final flat = AppSurfacePolicy.of(context).flat;
    final themeMode = ref.watch(
      uiSettingStateProvider.select((ui) => ui.themeMode),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.spacingLg,
        DesignTokens.spacingMd,
        DesignTokens.spacingMd,
        DesignTokens.spacingXs,
      ),
      child: Row(
        children: [
          Expanded(
            // The wordmark is a lockup: when a large font scale outgrows the
            // drawer it shrinks as one piece instead of losing its tail to an
            // ellipsis.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.45,
                child: Wordmark(
                  textStyle: context.theme.textTheme.headlineSmall,
                ),
              ),
            ),
          ),
          const SizedBox(width: DesignTokens.spacingSm),
          IconButton(
            icon: AnimatedSwitcher(
              duration: context.motionFadeDuration(AppMotion.durationFade),
              switchInCurve: AppMotion.curveEnter,
              switchOutCurve: AppMotion.curveExit,
              child: Icon(_themeIconOf(themeMode), key: ValueKey(themeMode)),
            ),
            tooltip: _themeLabelOf(context, themeMode),
            onPressed: () {
              fireHaptic(ref, AppHaptics.of(context).select);
              ref.read(uiSettingStateProvider.notifier).cycleThemeMode();
            },
            style: IconButton.styleFrom(
              foregroundColor: scheme.primary,
              iconSize: DesignTokens.iconInline,
              side: flat
                  ? BorderSide(color: scheme.outlineVariant)
                  : BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
