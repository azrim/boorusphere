import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/media_cache/media_cache.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_lock/app_lock_state.dart';
import 'package:boorusphere/presentation/provider/cache.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/download_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/entity/content_setting.dart';
import 'package:boorusphere/presentation/provider/settings/entity/download_quality.dart';
import 'package:boorusphere/presentation/provider/settings/entity/ui_setting.dart';
import 'package:boorusphere/presentation/provider/settings/gesture_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/settings/widgets/settings_section.dart';
import 'package:boorusphere/presentation/theme/app_typography.dart';
import 'package:boorusphere/presentation/theme/color_palettes.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/gestures/swipe_mode.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/confirm_destructive.dart';
import 'package:boorusphere/presentation/widgets/row_subtitle.dart';
import 'package:boorusphere/presentation/widgets/sectioned_list.dart';
import 'package:boorusphere/presentation/widgets/settings_sheet.dart';
import 'package:boorusphere/presentation/widgets/tile_group.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:boorusphere/utils/serial_queue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The groups the settings are filed under. The first page lists only these,
/// each with a line naming what it holds, so the page fits one screen and a
/// setting is found by its group rather than by scrolling past the rest.
enum SettingsCategory {
  appearance,
  browsing,
  viewer,
  safety,
  downloads,
  storage,
}

@RoutePage()
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;

    Widget category(SettingsCategory category) => _CategoryRow(
      icon: category.icon,
      title: category.title(context),
      description: category.description(context),
      onTap: () =>
          context.router.push(SettingsCategoryRoute(category: category)),
    );

    return Scaffold(
      appBar: AppBar(title: Text(t.settings.title)),
      body: SafeArea(
        child: SectionedList(
          children: [
            const SizedBox(height: DesignTokens.spacingLg),
            TileGroup(
              children: [
                category(SettingsCategory.appearance),
                category(SettingsCategory.browsing),
                category(SettingsCategory.viewer),
              ],
            ),
            const SizedBox(height: DesignTokens.spacingLg),
            TileGroup(
              children: [
                category(SettingsCategory.safety),
                category(SettingsCategory.downloads),
                category(SettingsCategory.storage),
              ],
            ),
            const SizedBox(height: DesignTokens.spacingLg),
            TileGroup(
              children: [
                _CategoryRow(
                  icon: Icons.info_outline,
                  title: t.settings.categories.about,
                  description: t.settings.categoryDesc.about,
                  onTap: () => context.router.push(const AboutRoute()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on SettingsCategory {
  IconData get icon => switch (this) {
    SettingsCategory.appearance => Icons.palette_outlined,
    SettingsCategory.browsing => Icons.grid_view_outlined,
    SettingsCategory.viewer => Icons.slideshow_outlined,
    SettingsCategory.safety => Icons.shield_outlined,
    SettingsCategory.downloads => Icons.download_outlined,
    SettingsCategory.storage => Icons.storage_outlined,
  };

  String title(BuildContext context) => switch (this) {
    SettingsCategory.appearance => context.t.settings.categories.appearance,
    SettingsCategory.browsing => context.t.settings.categories.browsing,
    SettingsCategory.viewer => context.t.settings.viewer.title,
    SettingsCategory.safety => context.t.settings.categories.safety,
    SettingsCategory.downloads => context.t.downloads.title,
    SettingsCategory.storage => context.t.settings.categories.storage,
  };

  /// What the group holds, named by its settings rather than their values:
  /// the line tells a reader which door to open, and a value is read on the
  /// page behind it.
  String description(BuildContext context) => switch (this) {
    SettingsCategory.appearance => context.t.settings.categoryDesc.appearance,
    SettingsCategory.browsing => context.t.settings.categoryDesc.browsing,
    SettingsCategory.viewer => context.t.settings.categoryDesc.viewer,
    SettingsCategory.safety => context.t.settings.categoryDesc.safety,
    SettingsCategory.downloads => context.t.settings.categoryDesc.downloads,
    SettingsCategory.storage => context.t.settings.categoryDesc.storage,
  };
}

/// One group on the first settings page: its glyph, its name and a line
/// naming what it holds.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        ),
        child: SizedBox.square(
          dimension: DesignTokens.iconChipSize + DesignTokens.spacingXs,
          child: Icon(
            icon,
            size: DesignTokens.iconAction,
            color: scheme.primary,
          ),
        ),
      ),
      title: Text(title),
      subtitle: RowSubtitle(Text(description)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// One group of settings on a page of its own. Every page files its rows
/// under section headings, even a page of few rows, so each page opens the
/// same way: the first heading at the same height, every block in its place.
@RoutePage()
class SettingsCategoryPage extends StatelessWidget {
  const SettingsCategoryPage({super.key, required this.category});

  final SettingsCategory category;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final groups = t.settings.groups;
    final children = switch (category) {
      SettingsCategory.appearance => [
        SettingsSection(
          title: groups.theme,
          children: const [_ColorPalette(), _MidnightMode(), _UiBlur()],
        ),
        SettingsSection(
          title: t.settings.interface,
          children: const [_Language(), _Haptics()],
        ),
      ],
      SettingsCategory.browsing => [
        SettingsSection(
          title: groups.feed,
          children: const [_FeedMode(), _PostLimit(), _LoadOriginal()],
        ),
        SettingsSection(
          title: groups.gestures,
          children: const [_GestureSettings()],
        ),
      ],
      SettingsCategory.viewer => [
        SettingsSection(
          title: groups.slideshow,
          children: const [_SlideshowDirection(), _SlideshowInterval()],
        ),
        SettingsSection(
          title: groups.video,
          children: const [_VideoSeekStep()],
        ),
        SettingsSection(
          title: groups.navigation,
          children: const [_VolumeKeyNavigation()],
        ),
      ],
      SettingsCategory.safety => [
        SettingsSection(
          title: t.settings.safeMode,
          children: const [
            _BlurContent(),
            _BlurTimelineOnly(),
            _HideFavorited(),
            _HideDownloaded(),
          ],
        ),
        SettingsSection(
          title: t.settings.privacy,
          children: const [_Privacy(), _ImeIncognito()],
        ),
      ],
      SettingsCategory.downloads => [
        SettingsSection(
          title: groups.quality,
          children: const [_DownloadQuality()],
        ),
        SettingsSection(title: groups.gallery, children: const [_HideMedia()]),
      ],
      SettingsCategory.storage => [
        const _CacheSection(),
        SettingsSection(
          title: groups.backup,
          children: const [_BackupRestore()],
        ),
      ],
    };

    return Scaffold(
      appBar: AppBar(title: Text(category.title(context))),
      body: SafeArea(child: SectionedList(children: children)),
    );
  }
}

class _HideMedia extends HookConsumerWidget {
  const _HideMedia();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharedStorageHandle = ref.watch(sharedStorageHandleProvider);
    final hidden = useState(sharedStorageHandle.cachedIsHidden ?? false);
    final toggleEpoch = useRef(0);
    final animation = ModalRoute.of(context)?.animation;

    useEffect(() {
      var cancelled = false;

      Future<void> syncFromDisk() async {
        final epoch = toggleEpoch.value;
        final actual = await sharedStorageHandle.readIsHidden();
        if (cancelled || !context.mounted || toggleEpoch.value != epoch) {
          return;
        }
        hidden.value = actual;
      }

      if (animation == null || animation.isCompleted) {
        unawaited(syncFromDisk());
        return () => cancelled = true;
      }

      void onStatus(AnimationStatus status) {
        if (status != AnimationStatus.completed) return;
        animation.removeStatusListener(onStatus);
        unawaited(syncFromDisk());
      }

      animation.addStatusListener(onStatus);
      return () {
        cancelled = true;
        animation.removeStatusListener(onStatus);
      };
    }, [sharedStorageHandle, animation]);

    return SwitchListTile(
      title: Text(context.t.settings.hideMedia.title),
      subtitle: RowSubtitle(Text(context.t.settings.hideMedia.desc)),
      value: hidden.value,
      onChanged: (value) async {
        final epoch = ++toggleEpoch.value;
        hidden.value = value;
        await sharedStorageHandle.hide(value);
        final actual = await sharedStorageHandle.readIsHidden();
        if (!context.mounted || toggleEpoch.value != epoch) return;
        hidden.value = actual;
      },
    );
  }
}

class _DownloadQuality extends ConsumerWidget {
  const _DownloadQuality();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quality = ref.watch(
      downloadSettingStateProvider.select((it) => it.quality),
    );
    return ListTile(
      title: Text(context.t.downloads.quality),
      subtitle: RowSubtitle(Text(quality.describe(context))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<DownloadQuality>(
          context: context,
          title: context.t.downloads.quality,
          selected: quality,
          choices: DownloadQuality.values
              .map((it) => Choice(value: it, label: it.describe(context)))
              .toList(),
        );
        if (picked == null) return;
        await ref
            .read(downloadSettingStateProvider.notifier)
            .setQuality(picked.value);
      },
    );
  }
}

class _CurrentLanguage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(uiSettingStateProvider.select((ui) => ui.locale));

    return Text(locale == null ? context.t.auto : context.t.languageName);
  }
}

class _MidnightMode extends ConsumerWidget {
  const _MidnightMode();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.midnightTheme.title),
      subtitle: RowSubtitle(Text(context.t.settings.midnightTheme.desc)),
      value: ref.watch(uiSettingStateProvider.select((ui) => ui.midnightMode)),
      onChanged: (value) {
        ref.read(uiSettingStateProvider.notifier).setMidnightMode(value);
      },
    );
  }
}

class _ColorPalette extends ConsumerWidget {
  const _ColorPalette();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPalette = ref.watch(
      uiSettingStateProvider.select((ui) => ui.colorPalette),
    );

    return ListTile(
      title: Text(context.t.settingsPage.colorPalette),
      subtitle: RowSubtitle(Text(_paletteLabel(context, currentPalette))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<ColorPalette>(
          context: context,
          title: context.t.settingsPage.colorPalette,
          selected: currentPalette,
          choices: ColorPalette.values
              .map(
                (it) => Choice(
                  value: it,
                  label: _paletteLabel(context, it),
                  leading: _PaletteSwatch(palette: it),
                ),
              )
              .toList(),
        );
        if (picked == null) return;
        await ref
            .read(uiSettingStateProvider.notifier)
            .setColorPalette(picked.value);
      },
    );
  }
}

/// A palette's own name is a brand; the two generated modes are UI words and
/// follow the app's language instead of being hard-coded English.
String _paletteLabel(BuildContext context, ColorPalette palette) {
  return switch (palette) {
    ColorPalette.system => context.t.settingsPage.paletteSystem,
    ColorPalette.materialYou => context.t.settingsPage.paletteMaterialYou,
    _ => palette.displayName,
  };
}

/// Previews a palette with its own page and accent colours, so the list reads
/// as themes rather than as a row of dots.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({required this.palette});

  final ColorPalette palette;

  @override
  Widget build(BuildContext context) {
    final colors = paletteColorsFor(palette, Theme.of(context).brightness);
    final accent = palette.accentColor;

    if (colors == null) {
      // A generated palette has no page colour of its own: it shows its seed
      // on the current page, in the same ring as every named palette. The
      // system palette has no seed either, so its ring holds the mark for
      // following the device instead, and its label lines up with the rest.
      final scheme = Theme.of(context).colorScheme;
      return _SwatchRing(
        background: scheme.surface,
        border: scheme.outlineVariant,
        dot: accent,
        child: accent == null
            ? Icon(
                Icons.brightness_auto_outlined,
                size: DesignTokens.iconChipSize / 2,
                color: scheme.onSurfaceVariant,
              )
            : null,
      );
    }

    return _SwatchRing(
      background: colors.background,
      border: colors.border,
      dot: colors.primary,
    );
  }
}

class _SwatchRing extends StatelessWidget {
  const _SwatchRing({
    required this.background,
    required this.border,
    this.dot,
    this.child,
  });

  final Color background;
  final Color border;
  final Color? dot;

  /// Drawn in place of [dot] when set.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: DesignTokens.iconChipSize,
      height: DesignTokens.iconChipSize,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child:
          child ??
          Container(
            width: DesignTokens.iconChipSize / 2,
            height: DesignTokens.iconChipSize / 2,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
    );
  }
}

class _UiBlur extends ConsumerWidget {
  const _UiBlur();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.uiBlur.title),
      subtitle: RowSubtitle(Text(context.t.settings.uiBlur.desc)),
      value: ref.watch(uiSettingStateProvider.select((ui) => ui.blur)),
      onChanged: (value) {
        ref.read(uiSettingStateProvider.notifier).showBlur(value);
      },
    );
  }
}

class _Haptics extends ConsumerWidget {
  const _Haptics();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.haptics.title),
      subtitle: RowSubtitle(Text(context.t.settings.haptics.desc)),
      value: ref.watch(uiSettingStateProvider.select((ui) => ui.haptics)),
      onChanged: (value) {
        ref.read(uiSettingStateProvider.notifier).setHaptics(value);
      },
    );
  }
}

String _slideshowDirectionLabel(
  BuildContext context,
  SlideshowDirection direction,
) {
  return switch (direction) {
    SlideshowDirection.forward => context.t.settings.viewer.slideshowForward,
    SlideshowDirection.backward => context.t.settings.viewer.slideshowBackward,
    SlideshowDirection.random => context.t.settings.viewer.slideshowRandom,
  };
}

class _SlideshowDirection extends ConsumerWidget {
  const _SlideshowDirection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final direction = ref.watch(
      contentSettingStateProvider.select((it) => it.slideshowDirection),
    );

    return ListTile(
      title: Text(context.t.settings.viewer.slideshowDirection),
      subtitle: RowSubtitle(Text(_slideshowDirectionLabel(context, direction))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<SlideshowDirection>(
          context: context,
          title: context.t.settings.viewer.slideshowDirection,
          selected: direction,
          choices: [
            for (final value in SlideshowDirection.values)
              Choice(
                value: value,
                label: _slideshowDirectionLabel(context, value),
                leading: Icon(switch (value) {
                  SlideshowDirection.forward => Icons.arrow_forward,
                  SlideshowDirection.backward => Icons.arrow_back,
                  SlideshowDirection.random => Icons.shuffle,
                }),
              ),
          ],
        );
        if (picked == null) return;
        await ref
            .read(contentSettingStateProvider.notifier)
            .setSlideshowDirection(picked.value);
      },
    );
  }
}

class _SlideshowInterval extends ConsumerWidget {
  const _SlideshowInterval();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interval = ref.watch(
      contentSettingStateProvider.select((it) => it.slideshowInterval),
    );

    return SettingsSliderTile(
      title: context.t.settings.viewer.slideshowInterval,
      value: interval.toDouble(),
      min: ContentSettingState.minSlideshowInterval.toDouble(),
      max: ContentSettingState.maxSlideshowInterval.toDouble(),
      divisions:
          ContentSettingState.maxSlideshowInterval -
          ContentSettingState.minSlideshowInterval,
      // The unit belongs on the readout: a bare "6" next to a slider says
      // nothing about what it counts.
      labelFor: (value) => context.t.unitSec(value: value.round()),
      helperFor: (value) => context.t.settings.viewer.slideshowIntervalDesc(
        seconds: value.round(),
      ),
      onChangeEnd: (value) {
        ref
            .read(contentSettingStateProvider.notifier)
            .setSlideshowInterval(value.round());
      },
    );
  }
}

class _VideoSeekStep extends ConsumerWidget {
  const _VideoSeekStep();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seconds = ref.watch(
      contentSettingStateProvider.select((it) => it.videoSeekSeconds),
    );

    return SettingsSliderTile(
      title: context.t.settings.viewer.doubleTapSeek,
      value: seconds.toDouble(),
      min: ContentSettingState.minVideoSeekSeconds.toDouble(),
      max: ContentSettingState.maxVideoSeekSeconds.toDouble(),
      divisions:
          ContentSettingState.maxVideoSeekSeconds -
          ContentSettingState.minVideoSeekSeconds,
      labelFor: (value) => context.t.unitSec(value: value.round()),
      helperFor: (value) =>
          context.t.settings.viewer.doubleTapSeekDesc(seconds: value.round()),
      onChangeEnd: (value) {
        ref
            .read(contentSettingStateProvider.notifier)
            .setVideoSeekSeconds(value.round());
      },
    );
  }
}

class _VolumeKeyNavigation extends ConsumerWidget {
  const _VolumeKeyNavigation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.viewer.volumeKeys),
      subtitle: RowSubtitle(Text(context.t.settings.viewer.volumeKeysDesc)),
      value: ref.watch(
        contentSettingStateProvider.select((it) => it.volumeKeyNavigation),
      ),
      onChanged: (value) {
        ref
            .read(contentSettingStateProvider.notifier)
            .setVolumeKeyNavigation(value);
      },
    );
  }
}

class _BlurContent extends ConsumerWidget {
  const _BlurContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.blurContent.title),
      subtitle: RowSubtitle(Text(context.t.settings.blurContent.desc)),
      value: ref.watch(
        contentSettingStateProvider.select((it) => it.blurExplicit),
      ),
      onChanged: (value) {
        ref
            .read(contentSettingStateProvider.notifier)
            .setBlurExplicitPost(value);
      },
    );
  }
}

class _BlurTimelineOnly extends ConsumerWidget {
  const _BlurTimelineOnly();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contentSettings = ref.watch(contentSettingStateProvider);

    setBlurTimelineOnly(value) {
      ref.read(contentSettingStateProvider.notifier).setBlurTimelineOnly(value);
    }

    return SwitchListTile(
      title: Text(context.t.settings.blurTimelineOnly.title),
      subtitle: RowSubtitle(Text(context.t.settings.blurTimelineOnly.desc)),
      value: contentSettings.blurTimelineOnly,
      onChanged: contentSettings.blurExplicit ? setBlurTimelineOnly : null,
    );
  }
}

class _HideFavorited extends ConsumerWidget {
  const _HideFavorited();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.hideFavorited.title),
      subtitle: RowSubtitle(Text(context.t.settings.hideFavorited.desc)),
      value: ref.watch(
        contentSettingStateProvider.select((it) => it.hideFavorited),
      ),
      onChanged: (value) {
        ref.read(contentSettingStateProvider.notifier).setHideFavorited(value);
      },
    );
  }
}

class _HideDownloaded extends ConsumerWidget {
  const _HideDownloaded();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.hideDownloaded.title),
      subtitle: RowSubtitle(Text(context.t.settings.hideDownloaded.desc)),
      value: ref.watch(
        contentSettingStateProvider.select((it) => it.hideDownloaded),
      ),
      onChanged: (value) {
        ref.read(contentSettingStateProvider.notifier).setHideDownloaded(value);
      },
    );
  }
}

class _Privacy extends ConsumerWidget {
  const _Privacy();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockProvider);

    return ListTile(
      title: Text(context.t.appLock.title),
      subtitle: RowSubtitle(
        Text(
          lock.isActive
              ? context.t.appLock.summaryOn
              : context.t.appLock.summaryOff,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        context.router.push(const AppLockRoute());
      },
    );
  }
}

class _ImeIncognito extends ConsumerWidget {
  const _ImeIncognito();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.imeIncognito.title),
      subtitle: RowSubtitle(Text(context.t.settings.imeIncognito.desc)),
      value: ref.watch(uiSettingStateProvider.select((ui) => ui.imeIncognito)),
      onChanged: (value) {
        ref.read(uiSettingStateProvider.notifier).setImeIncognito(value);
      },
    );
  }
}

class _Language extends ConsumerWidget {
  const _Language();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(uiSettingStateProvider.select((ui) => ui.locale));

    return ListTile(
      title: Text(context.t.settings.lang.title),
      subtitle: RowSubtitle(_CurrentLanguage()),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<AppLocale?>(
          context: context,
          title: context.t.settings.lang.title,
          selected: locale,
          choices: [
            Choice(
              value: null,
              label: context.t.auto,
              detail: context.t.settings.lang.auto,
            ),
            ...AppLocale.values.map((it) {
              final name = it.translations.languageName;
              final alias = it.translations.languageAlias;
              return Choice(
                value: it,
                label: name,
                // The alias repeats the name for several locales; only show
                // it when it adds a second spelling.
                detail: alias == name ? null : alias,
              );
            }),
          ],
        );
        if (picked == null) return;
        await ref.read(uiSettingStateProvider.notifier).setLocale(picked.value);
      },
    );
  }
}

class _FeedMode extends ConsumerWidget {
  const _FeedMode();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(uiSettingStateProvider.select((it) => it.feedMode));

    return ListTile(
      title: Text(context.t.settings.feedMode.title),
      subtitle: RowSubtitle(
        Text(
          mode == FeedMode.infinite
              ? context.t.settings.feedMode.infinite
              : context.t.settings.feedMode.paged,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<FeedMode>(
          context: context,
          title: context.t.settings.feedMode.title,
          selected: mode,
          choices: [
            Choice(
              value: FeedMode.paged,
              label: context.t.settings.feedMode.paged,
              detail: context.t.settings.feedMode.pagedDesc,
              leading: const Icon(Icons.swap_horiz),
            ),
            Choice(
              value: FeedMode.infinite,
              label: context.t.settings.feedMode.infinite,
              detail: context.t.settings.feedMode.infiniteDesc,
              leading: const Icon(Icons.expand_more),
            ),
          ],
        );
        if (picked == null) return;
        await ref
            .read(uiSettingStateProvider.notifier)
            .setFeedMode(picked.value);
      },
    );
  }
}

class _GestureSettings extends ConsumerWidget {
  const _GestureSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final swipeMode = ref.watch(
      gestureSettingStateProvider.select((it) => it.swipeMode),
    );

    return ListTile(
      title: Text(context.t.settingsPage.gestureSettings),
      subtitle: RowSubtitle(
        Text(
          swipeMode == SwipeMode.horizontal
              ? context.t.settingsPage.swipeHorizontal
              : context.t.settingsPage.swipeVertical,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        context.router.push(const GestureSettingsRoute());
      },
    );
  }
}

class _LoadOriginal extends ConsumerWidget {
  const _LoadOriginal();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SwitchListTile(
      title: Text(context.t.settings.loadOg.title),
      subtitle: RowSubtitle(Text(context.t.settings.loadOg.desc)),
      value: ref.watch(
        contentSettingStateProvider.select((it) => it.loadOriginal),
      ),
      onChanged: (value) {
        ref
            .read(contentSettingStateProvider.notifier)
            .setLoadOriginalPost(value);
      },
    );
  }
}

class _PostLimit extends ConsumerWidget {
  const _PostLimit();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final limit = ref.watch(
      serverSettingStateProvider.select((it) => it.postLimit),
    );

    return ListTile(
      // The count the setting stands at is read without opening anything, the
      // way a slider shows its value, and the row itself is the tap target: an
      // inline menu could name only about three of the ten counts and left the
      // title and description dead to the touch.
      title: Row(
        children: [
          Expanded(child: Text(t.settings.postLimit.title)),
          Text('$limit', style: AppTextRoles.of(context).numeric),
        ],
      ),
      subtitle: RowSubtitle(Text(t.settings.postLimit.desc)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showChoiceSheet<int>(
          context: context,
          title: t.settings.postLimit.title,
          selected: limit,
          choices: [
            // The state owns the counts, because it is the one that snaps a
            // stored limit back to them.
            for (final value in ServerSettingState.postLimitChoices)
              Choice(
                value: value,
                label: t.unitPosts(value: value),
              ),
          ],
        );
        if (picked == null) return;
        await ref
            .read(serverSettingStateProvider.notifier)
            .setPostLimit(picked.value);
      },
    );
  }
}

class _BackupRestore extends StatelessWidget {
  const _BackupRestore();

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(context.t.dataBackup.title),
      subtitle: RowSubtitle(Text(context.t.dataBackup.desc)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        context.router.push(const DataBackupRoute());
      },
    );
  }
}

/// Storage management for the viewer cache in one place: what is stored, how
/// large it may grow, and the single action that empties it.
///
/// The stored size is a directory walk, so it is read when the page opens and
/// after a change rather than on every rebuild.
class _CacheSection extends ConsumerStatefulWidget {
  const _CacheSection();

  @override
  ConsumerState<_CacheSection> createState() => _CacheSectionState();
}

class _CacheSectionState extends ConsumerState<_CacheSection> {
  MediaCacheStats? _stats;
  bool _didScheduleInitialRefresh = false;
  Animation<double>? _routeAnimation;
  AnimationStatusListener? _routeStatusListener;

  /// The walk, the clear and a new limit share one queue. A size read while an
  /// action is still running describes a cache that is about to change, and it
  /// can answer after the next read and leave the row showing a number that
  /// nobody has any more.
  final _actions = SerialQueue();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didScheduleInitialRefresh) return;
    _didScheduleInitialRefresh = true;

    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      unawaited(_refresh());
      return;
    }

    _routeAnimation = animation;
    void onStatus(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(onStatus);
      _routeStatusListener = null;
      _routeAnimation = null;
      unawaited(_refresh());
    }

    _routeStatusListener = onStatus;
    animation.addStatusListener(onStatus);
  }

  @override
  void dispose() {
    final listener = _routeStatusListener;
    if (listener != null) {
      _routeAnimation?.removeStatusListener(listener);
    }
    _routeStatusListener = null;
    _routeAnimation = null;
    super.dispose();
  }

  Future<void> _refresh() => _actions.run(_readStats);

  /// Kept out of the queue on its own, so an action can re-read the size
  /// without waiting for itself to finish.
  Future<void> _readStats() async {
    if (!mounted) return;
    try {
      final stats = await ref.read(mediaCacheProvider).stats();
      if (!mounted) return;
      setState(() => _stats = stats);
    } on Object catch (e, stack) {
      // A walk that cannot run leaves the last number on screen: the row has
      // nothing to say about a size it never measured.
      mainLog.w('CacheSection: the cache size could not be read', e, stack);
    }
  }

  Future<void> _clear() async {
    final t = context.t;
    final confirmed = await confirmDestructive(
      context,
      title: t.settings.cache.clearTitle,
      message: t.settings.cache.clearMessage,
      confirmLabel: t.clear,
    );
    if (!confirmed || !mounted) return;

    final mediaCache = ref.read(mediaCacheProvider);
    await _actions.run(() async {
      if (mounted) {
        showToast(context, t.clearing);
      }
      var failed = false;
      // One store refusing to empty must not skip the others, and a run that
      // could not finish has to end with something other than "cleared".
      try {
        await BooruCacheManager.instance.emptyCache();
      } catch (e, stack) {
        failed = true;
        mainLog.w('CacheSection: failed to empty the image cache', e, stack);
      }
      try {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      } catch (e, stack) {
        failed = true;
        mainLog.w('CacheSection: failed to empty the memory cache', e, stack);
      }
      try {
        await mediaCache.clear();
      } catch (e, stack) {
        failed = true;
        mainLog.w('CacheSection: failed to empty the video cache', e, stack);
      }
      if (!mounted) return;
      await _readStats();
      if (!mounted) return;
      showToast(
        context,
        failed ? t.settings.cache.clearFailed : t.settings.cache.done,
      );
    });
  }

  Future<void> _pickLimit() async {
    final t = context.t;
    final bytes = ref.read(contentSettingStateProvider).videoCacheMaxBytes;
    final megabytes = bytes ~/ (1024 * 1024);
    final picked = await showChoiceSheet<int>(
      context: context,
      title: t.settings.cache.limit,
      selected: ContentSettingState.videoCacheLimitMegabytes.contains(megabytes)
          ? megabytes
          : null,
      choices: [
        for (final value in ContentSettingState.videoCacheLimitMegabytes)
          Choice(value: value, label: _formatMegabytes(context, value)),
      ],
    );
    if (picked == null || !mounted) return;

    final limit = picked.value * 1024 * 1024;
    final contentNotifier = ref.read(contentSettingStateProvider.notifier);
    final mediaCache = ref.read(mediaCacheProvider);
    final formattedSize = _formatMegabytes(context, picked.value);
    await _actions.run(() async {
      await contentNotifier.setMediaCacheMaxBytes(limit);
      await mediaCache.applyMaxBytes(limit);
      if (!mounted) return;
      await _readStats();
      if (mounted) {
        showToast(context, t.settings.cache.limitDone(size: formattedSize));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Null means the walk has not answered yet. Collapsing that into an empty
    // cache told a reader their videos were gone while the count was still
    // running, so the three cases stay three different subtitles.
    final stats = _stats;
    final limit = ref.watch(
      contentSettingStateProvider.select((it) => it.videoCacheMaxBytes),
    );

    return SettingsSection(
      title: context.t.settings.cache.title,
      children: [
        ListTile(
          title: Text(context.t.settings.cache.stored),
          subtitle: RowSubtitle(
            Text(
              stats == null
                  ? context.t.settings.cache.counting
                  : stats.count == 0
                  ? context.t.settings.cache.empty
                  : context.t.settings.cache.storedCount(count: stats.count),
            ),
          ),
          trailing: stats == null || stats.bytes <= 0
              ? null
              : Text(
                  _formatBytes(context, stats.bytes),
                  style: AppTextRoles.of(context).numeric,
                ),
        ),
        ListTile(
          title: Text(context.t.settings.cache.limit),
          subtitle: RowSubtitle(
            Text(
              context.t.settings.cache.limitDesc(
                size: _formatMegabytes(context, limit ~/ (1024 * 1024)),
              ),
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickLimit,
        ),
        ListTile(
          title: Text(context.t.settings.cache.clear),
          subtitle: RowSubtitle(Text(context.t.settings.cache.clearDesc)),
          onTap: _clear,
        ),
      ],
    );
  }
}

/// Byte sizes go through i18n so the unit is a word the locale owns, and the
/// caller pairs them with `AppTextRoles.numeric` so a column of them lines up.
String _formatBytes(BuildContext context, int bytes) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  final t = context.t;
  if (bytes < mb) return t.unitKb(value: (bytes / kb).ceil());
  if (bytes < gb) return t.unitMb(value: (bytes / mb).toStringAsFixed(1));
  return t.unitGb(value: (bytes / gb).toStringAsFixed(1));
}

String _formatMegabytes(BuildContext context, int megabytes) {
  final t = context.t;
  if (megabytes >= 1024 && megabytes % 1024 == 0) {
    return t.unitGb(value: '${megabytes ~/ 1024}');
  }
  return t.unitMb(value: '$megabytes');
}
