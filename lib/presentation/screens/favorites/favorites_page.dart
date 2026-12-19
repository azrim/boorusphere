import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/batch_download_provider.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/theme/app_surfaces.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/download_dialog.dart';
import 'package:boorusphere/presentation/widgets/empty_state.dart';
import 'package:boorusphere/presentation/widgets/favicon.dart';
import 'package:boorusphere/presentation/widgets/motion/chrome_visibility.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

/// One server's favorites, as one tab of the page.
typedef FavoriteTab = ({Server server, List<Post> posts});

/// Groups [posts] into one tab per server, dropping the ones whose server is
/// gone: a post id only means something with the booru that assigned it.
///
/// The page decides its empty state from the result, not from the record
/// count: favorites left behind by a deleted server cannot be shown, opened or
/// removed, so a list made only of them has nothing to page through.
@visibleForTesting
List<FavoriteTab> favoriteTabsOf(
  Iterable<Post> posts,
  Iterable<Server> servers,
) {
  return posts
      .groupListsBy((e) => servers.getById(e.serverId, or: Server.empty))
      .entries
      .where((it) => it.key != Server.empty)
      .sortedBy((it) => it.key.id)
      .map((it) => (server: it.key, posts: it.value))
      .toList();
}

@RoutePage()
class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key, this.session});
  final SearchSession? session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favoritePostState = ref.watch(favoritePostStateProvider);
    final tabs = favoriteTabsOf(
      favoritePostState,
      ref.watch(serverStateProvider),
    );
    final savedServerId = ref.read(
      serverSettingStateProvider.select((it) => it.lastActiveId),
    );
    final session = this.session ?? SearchSession(serverId: savedServerId);

    return ProviderScope(
      overrides: [
        searchSessionProvider.overrideWith((ref) => session),
        // Selection is a layer of state like the search bar's: a scope per
        // page keeps the ids of another feed from carrying over.
        postSelectionProvider.overrideWith(PostSelectionNotifier.new),
      ],
      child: tabs.isEmpty ? const _EmptyView() : _Pager(tabs),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t.favorites.title)),
      body: SafeArea(
        child: EmptyState(
          icon: const Icon(Icons.favorite),
          title: context.t.favorites.placeholder,
          body: context.t.favoritesHint,
          // The only way to fill this list is the feed behind the page.
          action: FilledButton(
            onPressed: () => context.navigator.maybePop(),
            child: Text(context.t.browseFeed),
          ),
        ),
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager(this.tabs);

  final List<FavoriteTab> tabs;

  @override
  Widget build(BuildContext context) {
    final flat = AppSurfacePolicy.of(context).flat;
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        extendBody: true,
        appBar: AppBar(title: Text(context.t.favorites.title)),
        body: TabBarView(
          children: [
            for (final tab in tabs)
              _Content(server: tab.server, posts: tab.posts),
          ],
        ),
        // One server's favorites need no switcher: a strip holding a single
        // tab only takes room from the grid.
        bottomNavigationBar: tabs.length < 2
            ? null
            : Material(
                // The strip floats over the grid in the lifted themes, but Midnight
                // keeps every surface on the page: black, no elevation, a hairline
                // for the edge. Asking the policy is what keeps it off black as a
                // grey slab with a shadow.
                color: flat
                    ? context.colorScheme.surface
                    : context.colorScheme.surfaceContainer,
                surfaceTintColor: context.colorScheme.surfaceTint,
                elevation: flat ? 0 : DesignTokens.elevationFloating,
                shadowColor: flat
                    ? Colors.transparent
                    : DesignTokens.shadowColor(context.colorScheme),
                child: SafeArea(
                  child: TabBar(
                    dividerColor: Colors.transparent,
                    labelStyle: context.theme.textTheme.labelMedium,
                    // The indicator is a primaryContainer fill, so the selected tab
                    // takes that fill's label role instead of the page's accent.
                    labelColor: context.colorScheme.onPrimaryContainer,
                    padding: const EdgeInsets.all(DesignTokens.spacingSm),
                    isScrollable: true,
                    labelPadding: const EdgeInsets.symmetric(
                      horizontal: DesignTokens.spacingSm,
                    ),
                    splashFactory: InkSparkle.splashFactory,
                    tabs: [
                      for (final tab in tabs)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: DesignTokens.spacingSm,
                          ),
                          child: Tab(
                            text: tab.server.name,
                            icon: Favicon(
                              url: tab.server.homepage,
                              size: 16,
                              shape: BoxShape.rectangle,
                            ),
                          ),
                        ),
                    ],
                    indicator: BoxDecoration(
                      color: context.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.radiusLg,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Content extends HookConsumerWidget {
  const _Content({required this.posts, required this.server});

  final Iterable<Post> posts;
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timelineController = ref.watch(timelineControllerProvider);
    final selection = ref.watch(postSelectionProvider);
    // Only this tab's posts count: the selection is page-wide, and a tab
    // that does not hold the picked ids has nothing to act on.
    final selectedPosts = [
      for (final post in posts)
        if (selection.contains(post.id)) post,
    ];

    // Batch progress lives in a notifier so the bar repaints on it without
    // rebuilding the grid behind it.
    final downloadProgress = useMemoized(
      () => ValueNotifier<BatchDownloadProgress?>(null),
      const [],
    );
    useEffect(() => downloadProgress.dispose, [downloadProgress]);

    return ProviderScope(
      overrides: [
        // One controller per tab. A controller shared by every tab shares its
        // tag map too: a neighbouring tab built during a cancelled swipe would
        // overwrite the visible tab's indices, and the viewer could no longer
        // scroll the feed it was opened from.
        timelineControllerProvider.overrideWith(
          (ref) => TimelineController(scrollController: AutoScrollController()),
        ),
      ],
      child: Stack(
        children: [
          CustomScrollView(
            controller: timelineController.scrollController,
            slivers: [
              SliverSafeArea(
                sliver: SliverPadding(
                  padding: const EdgeInsets.all(DesignTokens.spacingMd),
                  sliver: Timeline(posts: posts),
                ),
              ),
            ],
          ),
          Positioned(
            top: DesignTokens.spacingMd,
            left: DesignTokens.spacingMd,
            right: DesignTokens.spacingMd,
            child: ChromeVisibility(
              visible: selectedPosts.isNotEmpty,
              direction: ChromeHidingDirection.toTop,
              child: _SelectionActionBar(
                selectedCount: selectedPosts.length,
                progress: downloadProgress,
                onDownload: () => unawaited(
                  runBatchDownload(
                    context,
                    ref,
                    posts: selectedPosts,
                    progress: downloadProgress,
                  ),
                ),
                onUnfavorite: () async {
                  if (selectedPosts.isEmpty) return;
                  final favorites = ref.read(
                    favoritePostStateProvider.notifier,
                  );
                  // Raised before the rows leave: the removal empties the
                  // selection under the bar, and the undo has to outlive
                  // both anyway.
                  showToast(
                    context,
                    context.t.batch.unfavorited(n: selectedPosts.length),
                    duration: DesignTokens.durationUndo,
                    actionLabel: context.t.undo,
                    onAction: () {
                      for (final post in selectedPosts) {
                        favorites.save(post);
                      }
                    },
                  );
                  for (final post in selectedPosts) {
                    await favorites.remove(post);
                  }
                  if (context.mounted) {
                    ref.read(postSelectionProvider.notifier).clear();
                  }
                },
                onClear: () {
                  ref.read(postSelectionProvider.notifier).clear();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Contextual bar shown while favorites are selected: the count, the batch
/// save, the batch remove, and the way out.
class _SelectionActionBar extends StatelessWidget {
  const _SelectionActionBar({
    required this.selectedCount,
    required this.progress,
    required this.onDownload,
    required this.onUnfavorite,
    required this.onClear,
  });

  final int selectedCount;

  /// Progress of a running batch, null when nothing is downloading. The bar
  /// turns into the status of that batch while it is set, so the actions that
  /// would start another one are disabled.
  final ValueListenable<BatchDownloadProgress?> progress;

  final VoidCallback onDownload;
  final VoidCallback onUnfavorite;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BatchDownloadProgress?>(
      valueListenable: progress,
      builder: (context, value, _) {
        final colorScheme = context.colorScheme;

        return Card(
          elevation: DesignTokens.elevationFloating,
          shadowColor: DesignTokens.shadowColor(colorScheme),
          color: colorScheme.surfaceContainerHigh,
          // The grid below supplies its own padding, so the bar must not
          // pick up the Card's default margin on top of it.
          margin: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.spacingXs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesignTokens.spacingSm,
                        ),
                        child: Text(
                          value == null
                              ? context.t.batch.selected(n: selectedCount)
                              : '${value.done}/${value.total}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.theme.textTheme.titleMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          semanticsLabel: value == null
                              ? context.t.batch.selected(n: selectedCount)
                              : context.t.batch.downloading(n: value.total),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: value == null ? onDownload : null,
                      tooltip: context.t.batch.downloadFiles,
                      icon: value == null
                          ? const Icon(Icons.download_rounded)
                          : SizedBox.square(
                              dimension: DesignTokens.iconInline,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: value.fraction,
                              ),
                            ),
                    ),
                    IconButton(
                      onPressed: value == null ? onUnfavorite : null,
                      tooltip: context.t.postAction.unfavorite,
                      icon: const Icon(Icons.heart_broken_outlined),
                    ),
                    IconButton(
                      onPressed: value == null ? onClear : null,
                      tooltip: context.t.clearSelection,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              if (value != null)
                LinearProgressIndicator(
                  value: value.fraction,
                  minHeight: DesignTokens.spacingXs,
                  semanticsLabel: context.t.batch.downloading(n: value.total),
                ),
            ],
          ),
        );
      },
    );
  }
}
