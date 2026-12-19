import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/constant/app.dart';
import 'package:boorusphere/data/repository/changelog/entity/changelog_data.dart';
import 'package:boorusphere/data/repository/version/app_version_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_updater.dart';
import 'package:boorusphere/presentation/provider/app_versions/app_versions_state.dart';
import 'package:boorusphere/presentation/provider/changelog_state.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/about/changelog_page.dart';
import 'package:boorusphere/presentation/theme/app_typography.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/download_dialog.dart';
import 'package:boorusphere/presentation/widgets/notice_card.dart';
import 'package:boorusphere/presentation/widgets/section_label.dart';
import 'package:boorusphere/presentation/widgets/tile_group.dart';
import 'package:boorusphere/presentation/widgets/wordmark.dart';
import 'package:boorusphere/utils/extensions/number.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// The app mark on the About page: one turn larger than the drawer's lockup,
/// because here it is the page's subject rather than its signature.
const double _kAboutLogoSize = 48.0;

/// How much of the screen the inline changelog may take before it scrolls.
/// The update action and its button have to stay reachable under it.
const double _kInlineChangelogMaxHeight = 320.0;

@RoutePage()
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appVersions = ref.watch(appVersionsStateProvider);
    // The installed version is local; only the update check needs the network.
    final version = ref.watch(envRepoProvider).appVersion;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.colorScheme.primaryContainer,
                ),
                padding: const EdgeInsets.all(DesignTokens.spacingXl),
                margin: const EdgeInsets.symmetric(
                  vertical: DesignTokens.spacingMd,
                ),
                child: Image.asset(
                  'assets/icons/exported/logo.png',
                  height: _kAboutLogoSize,
                  color: context.colorScheme.onPrimaryContainer,
                ),
              ),
              // The page is the app's own front door, so it signs with the
              // same lockup the drawer uses instead of a plain heading.
              Wordmark(textStyle: context.theme.textTheme.headlineSmall),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: DesignTokens.spacingCardInset,
                ),
                child: Text(
                  context.t.version(version: '$version - $kAppArch'),
                  style: context.theme.textTheme.labelSmall?.copyWith(
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              // A manual re-check has to look like one: keep the button in
              // its loading state instead of holding the previous answer.
              // Being current is a status, so it reads as quiet text that
              // still re-checks on tap; only an available update or a failed
              // check asks for action with a filled button.
              appVersions.when(
                skipLoadingOnRefresh: false,
                data: (data) {
                  return data.latest.isNewerThan(data.current)
                      ? _Updater(data.latest)
                      : TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor:
                                context.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            ref.invalidate(appVersionsStateProvider);
                          },
                          icon: const Icon(
                            Icons.done,
                            size: DesignTokens.iconInline,
                          ),
                          label: Text(context.t.updater.onLatest),
                        );
                },
                loading: () {
                  return TextButton.icon(
                    onPressed: null,
                    icon: const SizedBox.square(
                      dimension: DesignTokens.iconAction,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    label: Text(context.t.updater.checking),
                  );
                },
                error: (e, s) {
                  return FilledButton.icon(
                    onPressed: () {
                      ref.invalidate(appVersionsStateProvider);
                    },
                    icon: const Icon(Icons.update),
                    label: Text(context.t.updater.check),
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spacingMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeading(context.t.projectSection),
                    TileGroup(
                      children: [
                        ListTile(
                          title: Text(context.t.changelog.title),
                          leading: const Icon(Icons.list_alt_rounded),
                          trailing: const Icon(
                            Icons.chevron_right,
                            size: DesignTokens.iconInline,
                          ),
                          onTap: () {
                            context.router.push(
                              ChangelogRoute(type: ChangelogType.assets),
                            );
                          },
                        ),
                        ListTile(
                          title: Text(context.t.github),
                          leading: const FaIcon(FontAwesomeIcons.github),
                          // Leaves the app, so it takes the outgoing mark
                          // instead of the chevron that promises another
                          // screen.
                          trailing: const Icon(
                            Icons.open_in_new,
                            size: DesignTokens.iconInline,
                          ),
                          onTap: () {
                            launchUrlString(
                              AppVersionRepo.gitUrl,
                              mode: LaunchMode.externalApplication,
                            );
                          },
                        ),
                        ListTile(
                          title: Text(context.t.ossLicense),
                          leading: const Icon(Icons.collections_bookmark),
                          trailing: const Icon(
                            Icons.chevron_right,
                            size: DesignTokens.iconInline,
                          ),
                          onTap: () {
                            context.router.push(const LicensesRoute());
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Updater extends StatelessWidget {
  const _Updater(this.data);

  final AppVersion data;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingSm),
          child: Text(context.t.updater.onNewVersion),
        ),
        // Inline changelog for the new version. Sourced via
        // ChangelogType.git so the pre-release CHANGELOG.md changes for
        // an unreleased version (e.g. when CI delivers an APK to
        // Telegram before the GitHub Release exists) are still
        // surfaced. Falls back to a silent no-op if the network fetch
        // returns empty / errors; the user can still tap Download.
        _InlineChangelog(version: data),
        _Downloader(data),
      ],
    );
  }
}

/// Compact, scrollable card-style changelog rendered inline in the
/// updater flow. Uses the existing [ChangelogDataView] for rendering
/// so visuals stay consistent with the full-screen ChangelogPage.
class _InlineChangelog extends ConsumerWidget {
  const _InlineChangelog({required this.version});

  final AppVersion version;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final changelog = ref.watch(
      changelogStateProvider(ChangelogType.git, version),
    );

    return changelog.when(
      data: (entries) {
        if (entries.isEmpty || entries.first == ChangelogData.empty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spacingMd,
            vertical: DesignTokens.spacingSm,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: _kInlineChangelogMaxHeight,
            ),
            child: SingleChildScrollView(
              child: ChangelogDataView(
                changelog: entries.first,
                showVersion: false,
              ),
            ),
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: DesignTokens.spacingMd),
        child: SizedBox.square(
          dimension: DesignTokens.iconAction,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      // The notes for an unreleased version come from a network fetch, so a
      // failure here is a cause the code knows. It used to render nothing,
      // which left "could not load" indistinguishable from "no notes".
      error: (err, _) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spacingMd,
          vertical: DesignTokens.spacingSm,
        ),
        child: NoticeCard(
          icon: const Icon(Icons.cloud_off_outlined),
          children: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.t.changelog.loadFailed,
                textAlign: TextAlign.center,
                style: AppTextRoles.of(context).rowTitle,
              ),
              const SizedBox(height: DesignTokens.spacingMd),
              TextButton(
                onPressed: () => ref.invalidate(
                  changelogStateProvider(ChangelogType.git, version),
                ),
                child: Text(context.t.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Downloader extends ConsumerWidget {
  const _Downloader(this.version);

  final AppVersion version;

  /// Starts the update download.
  ///
  /// The notification permission only gates the notice a finished task shows,
  /// so a denial must not keep the download from starting.
  Future<void> _startUpdate(BuildContext context, WidgetRef ref) async {
    await checkNotificationPermission(context);
    if (!context.mounted) return;
    await ref.read(appUpdaterProvider.notifier).start(version);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateId = ref.watch(appUpdaterProvider);
    final progress = ref.watch(appUpdateProgressProvider);
    final entry = ref.watch(
      downloadEntryStateProvider.select((it) => it.getById(updateId)),
    );
    // The stored task may belong to an older release: only the APK this page
    // offers can be installed from here, anything else is downloaded again.
    final hasUpdateApk =
        progress.status.isDownloaded &&
        entry.dest == updateApkFileName(version);
    final inFlight = progress.status.isDownloading || progress.status.isPending;

    // The download and install states each own one button, so they are laid
    // out on their own. Holding them in the same Row as the progress bar gave
    // the button an intrinsic width, and a long translated label at a large
    // font scale pushed that Row past the screen.
    if (inFlight) {
      return Row(
        children: [
          const SizedBox(width: DesignTokens.spacingMd),
          if (progress.progress >= 0)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spacingSm,
              ),
              child: Text(
                '${progress.progress}%',
                textAlign: TextAlign.end,
                style: AppTextRoles.of(context).numeric,
              ),
            ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
              child: LinearProgressIndicator(
                // The track is as tall as the clip's radius, so the bar reads
                // as one pill instead of a rectangle with rounded corners.
                value: progress.status.isPending || progress.progress < 0
                    ? null
                    : progress.progress.ratio,
                minHeight: DesignTokens.radiusXl,
              ),
            ),
          ),
          IconButton(
            tooltip: context.t.cancel,
            onPressed: () {
              ref.read(appUpdaterProvider.notifier).clear();
            },
            icon: const Icon(Icons.close),
          ),
          const SizedBox(width: DesignTokens.spacingMd),
        ],
      );
    }

    return Center(
      child: hasUpdateApk
          ? FilledButton(
              onPressed: () {
                ref.read(appUpdaterProvider.notifier).install(version);
              },
              child: Text(context.t.updater.install),
            )
          : FilledButton(
              onPressed: () => unawaited(_startUpdate(context, ref)),
              child: Text(context.t.updater.download(version: version)),
            ),
    );
  }
}
