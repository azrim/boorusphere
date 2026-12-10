import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/settings/gesture_setting_state.dart';
import 'package:boorusphere/presentation/screens/settings/widgets/settings_section.dart';
import 'package:boorusphere/presentation/utils/gestures/swipe_mode.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/in_block_note.dart';
import 'package:boorusphere/presentation/widgets/row_subtitle.dart';
import 'package:boorusphere/presentation/widgets/sectioned_list.dart';
import 'package:boorusphere/presentation/widgets/settings_sheet.dart';
import 'package:boorusphere/presentation/widgets/styled_overlay_region.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

@RoutePage()
class GestureSettingsPage extends ConsumerWidget {
  const GestureSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gestureSettings = ref.watch(gestureSettingStateProvider);
    final gestureNotifier = ref.read(gestureSettingStateProvider.notifier);
    final swipeMode = gestureSettings.swipeMode;
    final isVertical = swipeMode == SwipeMode.vertical;

    return Scaffold(
      appBar: AppBar(title: Text(context.t.settingsPage.gestureSettings)),
      body: StyledOverlayRegion(
        child: SafeArea(
          child: SectionedList(
            children: [
              SettingsSection(
                title: context.t.settingsPage.swipeMode,
                children: [
                  InBlockNote(text: context.t.settingsPage.swipeModeDesc),
                  ListTile(
                    // The mode in force is the row's name, so the block states
                    // one value rather than offering two radio rows — the only
                    // pair of their kind, in a page family that asks for one
                    // value out of a short list through a sheet.
                    title: Text(
                      swipeMode == SwipeMode.horizontal
                          ? context.t.settingsPage.horizontal
                          : context.t.settingsPage.vertical,
                    ),
                    subtitle: RowSubtitle(
                      Text(
                        swipeMode == SwipeMode.horizontal
                            ? context.t.settingsPage.horizontalDesc
                            : context.t.settingsPage.verticalDesc,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final t = context.t;
                      final picked = await showChoiceSheet<SwipeMode>(
                        context: context,
                        title: t.settingsPage.swipeMode,
                        selected: swipeMode,
                        choices: [
                          Choice(
                            value: SwipeMode.horizontal,
                            label: t.settingsPage.horizontal,
                            detail: t.settingsPage.horizontalDesc,
                            leading: const Icon(Icons.swap_horiz),
                          ),
                          Choice(
                            value: SwipeMode.vertical,
                            label: t.settingsPage.vertical,
                            detail: t.settingsPage.verticalDesc,
                            leading: const Icon(Icons.swap_vert),
                          ),
                        ],
                      );
                      if (picked == null) return;
                      await gestureNotifier.updateSwipeMode(picked.value);
                    },
                  ),
                ],
              ),
              SettingsSection(
                title: context.t.settingsPage.swipeActions,
                children: [
                  SwitchListTile(
                    title: Text(context.t.settingsPage.swipeToDetails),
                    subtitle: RowSubtitle(
                      Text(
                        isVertical
                            ? context.t.settingsPage.unavailableInVerticalMode
                            : context.t.settingsPage.swipeToDetailsDesc,
                      ),
                    ),
                    value: gestureSettings.enableSwipeToDetails,
                    onChanged: isVertical
                        ? null
                        : (_) => gestureNotifier.toggleSwipeToDetails(),
                  ),
                  SwitchListTile(
                    title: Text(context.t.settingsPage.swipeToDismiss),
                    subtitle: RowSubtitle(
                      Text(
                        isVertical
                            ? context.t.settingsPage.unavailableInVerticalMode
                            : context.t.settingsPage.swipeToDismissDesc,
                      ),
                    ),
                    value: gestureSettings.enableSwipeToDismiss,
                    onChanged: isVertical
                        ? null
                        : (_) => gestureNotifier.toggleSwipeToDismiss(),
                  ),
                ],
              ),
              SettingsSection(
                title: context.t.settingsPage.sensitivity,
                children: [
                  SettingsSliderTile(
                    title: context.t.settingsPage.swipeDownThreshold,
                    enabled:
                        !isVertical && gestureSettings.enableSwipeToDismiss,
                    value: gestureSettings.swipeDownThreshold,
                    // The bounds come from the state, which clamps a stored
                    // threshold back into them.
                    min: GestureSettingStateNotifier.minSwipeDownThreshold,
                    max: GestureSettingStateNotifier.maxSwipeDownThreshold,
                    divisions: 15,
                    labelFor: (value) => context.t.unitPx(value: value.round()),
                    helperFor: (value) => context.t.settingsPage
                        .swipeDownThresholdDesc(threshold: value.round()),
                    // Once per drag, not once per step: the threshold is only
                    // interesting after the finger leaves the thumb.
                    onChangeEnd: gestureNotifier.updateSwipeDownThreshold,
                  ),
                ],
              ),
              // An action is a row, like every other immediate action in
              // settings; a button floating inside a block was the only one of
              // its kind.
              SettingsSection(
                title: context.t.settingsPage.reset,
                children: [
                  ListTile(
                    title: Text(context.t.resetToDefault),
                    leading: const Icon(Icons.restore),
                    onTap: () async {
                      final t = context.t;
                      final kept = await gestureNotifier.reset();
                      if (!context.mounted) return;
                      // The row used to promise the defaults before the writes
                      // had even answered, and on a run whose settings box
                      // never opened they were gone again with the process.
                      showToast(
                        context,
                        kept
                            ? t.settingsPage.resetSuccess
                            : t.settingsPage.resetNotSaved,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
