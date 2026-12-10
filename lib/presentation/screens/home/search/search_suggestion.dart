import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/data/repository/booru/entity/tag_category.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/entity/fetch_result.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/search_history_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar_controller.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/theme/app_actions.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_typography.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/theme/tag_category_accents.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/strings.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/blur_backdrop.dart';
import 'package:boorusphere/presentation/widgets/confirm_destructive.dart';
import 'package:boorusphere/presentation/widgets/drag_handle.dart';
import 'package:boorusphere/presentation/widgets/error_info.dart';
import 'package:boorusphere/presentation/widgets/section_label.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/http/auth_error.dart';
import 'package:boorusphere/utils/http/cloudflare.dart';
import 'package:boorusphere/utils/number_format.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The mark that opens an empty state: a step above every inline icon size, so
/// it reads as the block's own object instead of a glyph beside a row.
const double _kEmptyGlyphSize = 48.0;

class SearchSuggestion extends HookConsumerWidget {
  const SearchSuggestion({
    super.key,
    required this.animator,
    required this.searchBar,
    required this.scrollController,
    required this.onSettle,
  });

  final AnimationController animator;
  final SearchBarController searchBar;

  /// Owned by the search screen, not this panel: the panel is unmounted while
  /// closed, and the list should come back where the reader left it.
  final ScrollController scrollController;

  /// Settles the panel with a velocity-aware spring to open (`true`) or
  /// dismissed (`false`).
  final void Function(bool open, double velocityPxPerSec) onSettle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canBeDragged = useRef(false);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final dragRange = screenHeight > 0 ? screenHeight * 0.35 : 300.0;
    final isDragging = useRef(false);
    final dragStartY = useRef(0.0);
    final activePointer = useRef<int?>(null);
    final velocityTracker = useRef<VelocityTracker?>(null);
    final enableBlur = ref.watch(uiSettingStateProvider.select((s) => s.blur));
    final backgroundColor = context.theme.scaffoldBackgroundColor;

    // Check if at top of scroll
    bool isAtTop() =>
        !scrollController.hasClients || scrollController.offset <= 0;

    return BlurBackdrop(
      blur: enableBlur,
      sigmaX: 20,
      sigmaY: 20,
      child: ColoredBox(
        color: enableBlur
            ? backgroundColor.withValues(alpha: 0.85)
            : backgroundColor,
        child: SafeArea(
          // The spacer at the end of the list clears the measured bar, and that
          // height already includes the bottom inset. Reserving the inset here
          // as well left a dead band above the bar on gesture-nav phones.
          bottom: false,
          // The panel paints an opaque pane above the scaffold's Material, so
          // the rows need their own transparent Material to draw ink on.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Swipe handle with gesture detection - positioned below status bar
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (details) {
                    canBeDragged.value = searchBar.isOpen;
                    if (canBeDragged.value) animator.stop();
                  },
                  onVerticalDragUpdate: (details) {
                    if (!canBeDragged.value) return;

                    final delta = details.primaryDelta;
                    if (delta == null) return;

                    animator.value = (animator.value - delta / dragRange).clamp(
                      0.0,
                      1.0,
                    );
                  },
                  onVerticalDragEnd: (details) {
                    if (!canBeDragged.value) return;
                    canBeDragged.value = false;

                    final velocity = details.velocity.pixelsPerSecond.dy;
                    final shouldClose = velocity > 320 || animator.value < 0.72;
                    onSettle(!shouldClose, velocity);
                  },
                  onVerticalDragCancel: () {
                    if (!canBeDragged.value) return;
                    canBeDragged.value = false;
                    onSettle(true, 0);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: DesignTokens.spacingSm,
                    ),
                    child: DragHandle(
                      margin: EdgeInsets.only(
                        top: DesignTokens.spacingXs,
                        bottom: DesignTokens.spacingCardInset,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Listener(
                    onPointerDown: (event) {
                      if (activePointer.value == null && searchBar.isOpen) {
                        activePointer.value = event.pointer;
                      }
                    },
                    onPointerMove: (event) {
                      if (!searchBar.isOpen) return;
                      if (activePointer.value != null &&
                          event.pointer != activePointer.value) {
                        return;
                      }

                      if (!isDragging.value && isAtTop()) {
                        // Start drag if at top and moving down
                        if (event.delta.dy > 2) {
                          isDragging.value = true;
                          activePointer.value = event.pointer;
                          dragStartY.value = event.position.dy;
                          velocityTracker.value = VelocityTracker.withKind(
                            event.kind,
                          )..addPosition(event.timeStamp, event.position);
                          animator.stop();
                        }
                      }

                      if (isDragging.value) {
                        velocityTracker.value?.addPosition(
                          event.timeStamp,
                          event.position,
                        );
                        final delta = event.position.dy - dragStartY.value;
                        animator.value = (1.0 - (delta / dragRange)).clamp(
                          0.0,
                          1.0,
                        );
                      }
                    },
                    onPointerUp: (event) {
                      if (event.pointer != activePointer.value) return;
                      activePointer.value = null;
                      if (isDragging.value) {
                        isDragging.value = false;
                        final velocity =
                            velocityTracker.value
                                ?.getVelocity()
                                .pixelsPerSecond
                                .dy ??
                            0.0;
                        velocityTracker.value = null;
                        final shouldClose =
                            velocity > 320 || animator.value < 0.72;
                        onSettle(!shouldClose, velocity);
                      }
                    },
                    onPointerCancel: (event) {
                      if (event.pointer != activePointer.value) return;
                      activePointer.value = null;
                      velocityTracker.value = null;
                      if (isDragging.value) {
                        isDragging.value = false;
                        onSettle(true, 0);
                      }
                    },
                    child: CustomScrollView(
                      scrollCacheExtent: const ScrollCacheExtent.pixels(100),
                      controller: scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        const _SearchHistoryHeader(),
                        const _SearchHistory(),
                        const _SuggestionHeader(),
                        const _Suggestion(),
                        // The measured height of the bar, not a guessed one: with
                        // the rating row open the last suggestion sat under it.
                        SliverToBoxAdapter(
                          child: ValueListenableBuilder<double>(
                            valueListenable: HomeSearchBar.height,
                            builder: (context, height, _) => SizedBox(
                              height: height + DesignTokens.spacingMd,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchHistoryHeader extends HookConsumerWidget {
  const _SearchHistoryHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final searchBar = ref.watch(searchBarControllerProvider(session));
    final query = useListenableSelector(
      searchBar.textEditingController,
      () => searchBar.textEditingController.text,
    );
    final history = ref.watch(filterHistoryProvider(query));

    // Show header immediately when search is open, even with empty query
    if (!searchBar.isOpen || history.isEmpty) {
      return const SliverToBoxAdapter();
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(
        vertical: DesignTokens.spacingSm,
        horizontal: DesignTokens.spacingMd,
      ),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            SectionLabel(context.t.recently),
            const Spacer(),
            TextButton(
              onPressed: () => _confirmClearHistory(context, ref),
              child: Text(context.t.clear),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref) async {
  final confirmed = await confirmDestructive(
    context,
    icon: Icons.delete_sweep_outlined,
    title: context.t.suggestion.clearHistory,
    message: context.t.suggestion.clearHistoryWarning,
    confirmLabel: context.t.clear,
  );
  if (!confirmed) return;
  await ref.read(searchHistoryStateProvider.notifier).clear();
}

class _SearchHistory extends HookConsumerWidget {
  const _SearchHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final searchBar = ref.watch(searchBarControllerProvider(session));
    final query = useListenableSelector(
      searchBar.textEditingController,
      () => searchBar.textEditingController.text,
    );

    // Already ordered best match first; the provider also handles the
    // unfiltered case.
    final history = ref.watch(filterHistoryProvider(query));

    // Don't show history if search bar is closed
    if (!searchBar.isOpen) {
      return const SliverToBoxAdapter();
    }

    // An empty history only speaks for an empty field. Once something is
    // typed, the suggestion section below answers the query; a "no matching
    // history" block sitting above it would deny matches the list right under
    // it is showing.
    if (history.isEmpty) {
      if (query.trim().isNotEmpty) return const SliverToBoxAdapter();

      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingXl),
          child: Column(
            children: [
              // Full `onSurfaceVariant`, not a thinned version of it: the
              // panel is translucent over whatever artwork the timeline is
              // showing, so a hand-picked alpha would leave the glyph's
              // contrast up to what happens to be behind it.
              Icon(
                Icons.history,
                size: _kEmptyGlyphSize,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: DesignTokens.spacingMd),
              Text(
                context.t.suggestion.historyEmpty,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DesignTokens.spacingSm),
              Text(
                context.t.suggestion.historyHint,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final historyList = history.entries.toList();
    final itemCount = historyList.length.clamp(0, 15);

    return SliverList.builder(
      itemCount: itemCount,
      itemBuilder: (context, index) {
        final entry = historyList[index];
        return RepaintBoundary(
          child: Dismissible(
            key: Key(entry.key.toString()),
            direction: DismissDirection.endToStart,
            onDismissed: (direction) {
              // The swipe is destructive like removing a server: the row leaves
              // at once, and the toast carries the one window to put it back
              // with its count instead of asking before a deliberate gesture.
              fireHaptic(ref, AppHaptics.of(context).commit);
              final history = ref.read(searchHistoryStateProvider.notifier);
              unawaited(history.delete(entry.key));
              showToast(
                context,
                context.t.suggestion.historyRemoved(query: entry.value.query),
                actionLabel: context.t.undo,
                duration: DesignTokens.durationUndo,
                onAction: () =>
                    unawaited(history.restore(entry.key, entry.value)),
              );
            },
            background: Container(
              color: context.colorScheme.error,
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsetsDirectional.only(
                end: DesignTokens.spacingMd,
              ),
              child: Icon(Icons.delete, color: context.colorScheme.onError),
            ),
            child: _SuggestionEntryTile(
              data: _SuggestionEntry(
                isHistory: true,
                text: entry.value.query,
                server: entry.value.server,
                usageCount: entry.value.count,
              ),
              onTap: (str) {
                searchBar.submit(context, str);
              },
              onAdded: searchBar.appendTyped,
            ),
          ),
        );
      },
    );
  }
}

class _SuggestionHeader extends HookConsumerWidget {
  const _SuggestionHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final server = ref.watch(serverStateProvider).getById(session.serverId);
    final searchBar = ref.watch(searchBarControllerProvider(session));
    final query = useListenableSelector(
      searchBar.textEditingController,
      () => searchBar.textEditingController.text,
    );

    // Only show suggestion header when user starts typing. A query ending in
    // a space has no word left to complete (it is what appending a tag
    // leaves behind), so the header would sit over an empty list.
    if (!searchBar.isOpen || query.trim().length < 2 || query.endsWith(' ')) {
      return const SliverToBoxAdapter();
    }

    if (!server.canSuggestTags) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingMd),
          child: Column(
            children: [
              const Icon(Icons.search_off, size: 32),
              const SizedBox(height: DesignTokens.spacingSm),
              Text(
                context.t.suggestion.notSupported(serverName: server.name),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.spacingMd,
        DesignTokens.spacingMd,
        DesignTokens.spacingMd,
        DesignTokens.spacingSm,
      ),
      sliver: SliverToBoxAdapter(
        child: SectionLabel(
          context.t.suggestion.suggested(serverName: server.name),
        ),
      ),
    );
  }
}

class _Suggestion extends HookConsumerWidget {
  const _Suggestion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final server = ref.watch(serverStateProvider).getById(session.serverId);
    final searchBar = ref.watch(searchBarControllerProvider(session));
    final suggestion = ref.watch(suggestionStateProvider);
    final query = useListenableSelector(
      searchBar.textEditingController,
      () => searchBar.textEditingController.text,
    );
    final words = query.toWordList();
    final lastWord = query.endsWith(' ') || words.isEmpty ? '' : words.last;
    final selected = useState(<String>{});

    // A new word is a new shortlist. Keeping a tag selected from the previous
    // one would append something the reader can no longer see.
    useEffect(() {
      if (selected.value.isNotEmpty) selected.value = <String>{};
      return null;
    }, [lastWord]);

    void toggleSelected(String name) {
      final next = {...selected.value};
      if (!next.remove(name)) next.add(name);
      selected.value = next;
    }

    void clearSelected() => selected.value = <String>{};

    void addSelected() {
      searchBar.appendTypedTags(selected.value);
      clearSelected();
    }

    if (!server.canSuggestTags) {
      return const SliverToBoxAdapter();
    }

    // Show suggestions when user has typed at least 2 characters. A trailing
    // space starts the next tag, so the previous word's list no longer applies.
    if (query.trim().length < 2 || query.endsWith(' ')) {
      return const SliverToBoxAdapter();
    }

    return switch (suggestion) {
      // Nothing to say yet: the list only appears once a query has been
      // submitted, so an idle state renders no panel at all.
      IdleFetchResult() => const SliverToBoxAdapter(),
      // Keep the list that is already on screen while the next one is on the
      // wire; replacing it with a spinner on every keystroke makes the panel
      // flash.
      LoadingFetchResult(:final data) when data.isNotEmpty => _SuggestionList(
        data: data,
        selected: selected.value,
        onTap: (str) => searchBar.submit(context, str),
        onAdded: searchBar.appendTyped,
        onToggleSelected: toggleSelected,
        onAddSelected: addSelected,
        onClearSelected: clearSelected,
      ),
      DataFetchResult(:final data) => _SuggestionList(
        data: data,
        selected: selected.value,
        onTap: (str) => searchBar.submit(context, str),
        onAdded: searchBar.appendTyped,
        onToggleSelected: toggleSelected,
        onAddSelected: addSelected,
        onClearSelected: clearSelected,
      ),
      LoadingFetchResult() => const SliverToBoxAdapter(
        child: SizedBox(
          height: DesignTokens.controlHeightMin,
          child: Center(
            child: SizedBox.square(
              dimension: DesignTokens.iconAction,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ),
      ErrorFetchResult(:final error) => _ErrorSuggestion(
        error: error,
        query: query,
        serverName: server.name,
      ),
    };
  }
}

/// The suggestion rows themselves. A suggestion list is a shortlist, not a
/// catalogue: ten entries is as far as anyone reads before typing more.
class _SuggestionList extends StatelessWidget {
  const _SuggestionList({
    required this.data,
    required this.selected,
    required this.onTap,
    required this.onAdded,
    required this.onToggleSelected,
    required this.onAddSelected,
    required this.onClearSelected,
  });

  static const _maxSuggestions = 10;

  final Iterable<Suggestion> data;
  final Set<String> selected;
  final void Function(String entry) onTap;
  final void Function(String entry) onAdded;
  final void Function(String entry) onToggleSelected;
  final VoidCallback onAddSelected;
  final VoidCallback onClearSelected;

  @override
  Widget build(BuildContext context) {
    final items = data.take(_maxSuggestions).toList();
    final selecting = selected.isNotEmpty;

    return SliverMainAxisGroup(
      slivers: [
        if (selecting)
          SliverToBoxAdapter(
            child: _SelectionBar(
              count: selected.length,
              onAdd: onAddSelected,
              onClear: onClearSelected,
            ),
          ),
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, index) {
            final suggestion = items[index];
            return RepaintBoundary(
              child: _SuggestionEntryTile(
                data: _SuggestionEntry(
                  isHistory: false,
                  text: suggestion.name,
                  postCount: suggestion.count,
                  category: suggestion.category,
                ),
                selecting: selecting,
                selected: selected.contains(suggestion.name),
                onTap: onTap,
                onAdded: onAdded,
                onLongPress: () => onToggleSelected(suggestion.name),
                onSelectedChanged: (_) => onToggleSelected(suggestion.name),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Header for a multi-select: says how many are picked and offers the two ways
/// out: append all of them, or drop the selection without touching the query.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.count,
    required this.onAdd,
    required this.onClear,
  });

  final int count;
  final VoidCallback onAdd;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.spacingMd,
        DesignTokens.spacingXs,
        DesignTokens.spacingSm,
        0,
      ),
      // The count owns its line and the actions wrap under it: at a large font
      // scale, or with a longer translation, a single row used to clip the
      // button that commits the selection.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DesignTokens.spacingSm,
            ),
            child: Text(
              context.t.suggestion.selected(count: count),
              style: AppTextRoles.of(context).rowSupporting.copyWith(
                color: AppActionRoles.of(context).primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: DesignTokens.spacingXs),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DesignTokens.spacingXs,
            runSpacing: DesignTokens.spacingXs,
            children: [
              TextButton(
                onPressed: onClear,
                child: Text(context.t.suggestion.clearSelection),
              ),
              FilledButton(
                onPressed: onAdd,
                child: Text(context.t.suggestion.addSelected),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorSuggestion extends StatelessWidget {
  const _ErrorSuggestion({
    required this.query,
    required this.serverName,
    required this.error,
  });

  final String query;
  final String serverName;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final err = error;
    Object? msg;

    if (err == BooruError.empty) {
      msg = context.t.suggestion.empty(query: query);
    } else if (isCloudflareChallenge(err)) {
      // The same check that stops the timeline shows up here, and a status
      // code would read like the server refused the tag.
      msg = context.t.pageStatus.cloudflareChallenge(serverName: serverName);
    } else if (isAuthRequired(err)) {
      // Suggestions come from the same API that wants a key: the reader needs
      // to know the tag list is missing credentials, not missing tags.
      msg = context.t.pageStatus.unauthorized(serverName: serverName);
    } else if (err is DioException && err.response?.statusCode != null) {
      // The three statuses that ask for a different action than "try again"
      // get their own wording; the rest keep the query and the code.
      msg = switch (err.response!.statusCode) {
        401 => context.t.pageStatus.unauthorized(serverName: serverName),
        403 => context.t.pageStatus.forbidden(serverName: serverName),
        429 => context.t.pageStatus.rateLimited(serverName: serverName),
        _ =>
          context.t.suggestion
              .httpError(query: query, serverName: serverName)
              .withDioExceptionCode(err),
      };
    } else {
      msg = err;
    }

    return SliverPadding(
      padding: const EdgeInsets.all(DesignTokens.spacingMd),
      sliver: SliverToBoxAdapter(child: ErrorInfo(error: msg)),
    );
  }
}

class _SuggestionEntry {
  _SuggestionEntry({
    this.text = '',
    this.postCount = 0,
    this.server = '',
    this.category,
    this.usageCount = 0,
    required this.isHistory,
  });

  final String text;
  final int postCount;
  final String server;
  final TagCategory? category;
  final int usageCount;
  final bool isHistory;
}

class _SuggestionEntryTile extends StatelessWidget {
  const _SuggestionEntryTile({
    required this.data,
    required this.onTap,
    required this.onAdded,
    this.selecting = false,
    this.selected = false,
    this.onLongPress,
    this.onSelectedChanged,
  });

  final _SuggestionEntry data;
  final Function(String entry) onTap;
  final Function(String entry) onAdded;
  final bool selecting;
  final bool selected;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onSelectedChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final category = data.category;
    final supporting = [
      if (data.server.isNotEmpty)
        context.t.suggestion.desc(serverName: data.server),
      if (data.usageCount > 0)
        context.t.suggestion.usageCount(count: data.usageCount),
    ].join(' · ');

    // Ink rather than a colored Container: the splash still paints above the
    // selection tint instead of being hidden by it.
    return Semantics(
      selected: selecting ? selected : null,
      child: Ink(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        // Much lighter implementation - no ListTile overhead
        child: InkWell(
          onTap: selecting
              ? () => onSelectedChanged?.call(!selected)
              : () => onTap.call(data.text),
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DesignTokens.spacingMd,
              vertical: DesignTokens.spacingSm,
            ),
            child: Row(
              children: [
                Icon(
                  data.isHistory ? Icons.history : category?.icon ?? Icons.tag,
                  size: DesignTokens.iconAction,
                  color: data.isHistory
                      ? scheme.onSurfaceVariant
                      : category?.accentOf(scheme) ?? scheme.onSurfaceVariant,
                ),
                const SizedBox(width: DesignTokens.spacingCardInset),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        data.text,
                        style: Theme.of(context).textTheme.bodyLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (supporting.isNotEmpty)
                        Text(
                          supporting,
                          style: AppTextRoles.of(context).rowSupporting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (data.postCount > 0) ...[
                  Text(
                    // A six-digit count pushes the tag it belongs to aside; the
                    // same compact form the timeline score uses keeps the row
                    // readable at a glance.
                    compactCount(data.postCount),
                    style: AppTextRoles.of(context).rowSupporting.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: DesignTokens.spacingSm),
                ],
                if (selecting)
                  Semantics(
                    container: true,
                    label: data.text,
                    child: Checkbox(
                      value: selected,
                      onChanged: (value) =>
                          onSelectedChanged?.call(value ?? false),
                    ),
                  )
                else
                  // An IconButton instead of a bare InkWell: the append action
                  // gets its 48 dp target and a spoken name without a
                  // hand-built semantics wrapper around the icon.
                  IconButton(
                    onPressed: () => onAdded.call(data.text),
                    tooltip: context.t.actionTag.append,
                    iconSize: DesignTokens.iconAction,
                    color: scheme.primary,
                    icon: const Icon(Icons.add),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
