import 'dart:async';

import 'package:async/async.dart';
import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/page_state.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/routes/home_navigation.dart';
import 'package:boorusphere/presentation/screens/home/drawer/home_drawer.dart';
import 'package:boorusphere/presentation/screens/home/home_content.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar_controller.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/home/whats_new_bottom_sheet.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/styled_overlay_region.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

@RoutePage()
class HomePage extends HookConsumerWidget {
  const HomePage({super.key, this.session});

  final SearchSession? session;

  /// Keeps the scroll target above the bottom bar, whose height is measured
  /// rather than assumed (it grows with font scaling).
  Rect _timelineBoundary() {
    return Rect.fromLTRB(0, 0, 0, HomeSearchBar.height.value);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedServerId = ref.read(
      serverSettingStateProvider.select((it) => it.lastActiveId),
    );
    final session = this.session ?? SearchSession(serverId: savedServerId);
    final envRepo = ref.read(envRepoProvider);
    final appStateRepo = ref.read(appStateRepoProvider);

    useEffect(() {
      SchedulerBinding.instance.addPostFrameCallback((timeStamp) async {
        final previousVersion = appStateRepo.version;
        if (envRepo.appVersion.isNewerThan(previousVersion)) {
          await appStateRepo.storeVersion(envRepo.appVersion);
          if (previousVersion != AppVersion.zero && context.mounted) {
            WhatsNewBottomSheet.show(context);
          }
        }
      });
      return null;
    }, const []);

    return ProviderScope(
      // The same route page can be reused with different session arguments
      // (a replaceAll lands on it), and an already-initialized override keeps
      // answering with the session it was created under: Riverpod does not
      // re-run it. Keying the scope by the session rebuilds it, so the
      // providers below always resolve the session actually on screen.
      key: ValueKey(session),
      overrides: [
        searchSessionProvider.overrideWith((ref) => session),
        pageStateProvider.overrideWith(() => PageState(session: session)),
        suggestionStateProvider.overrideWith(
          () => SuggestionState(session: session),
        ),
        // The controller asks the suggestion provider for results, so it has
        // to live in this scope too. Left to the root it would resolve the
        // default, session-less suggestion state and type into a list this
        // page never sees.
        searchBarControllerProvider.overrideWith(
          (ref, session) => SearchBarController(ref, session: session),
        ),
        // A selection belongs to the feed it was made on; a scope per page
        // keeps the ids of the previous server or query from carrying over.
        postSelectionProvider.overrideWith(PostSelectionNotifier.new),
        timelineControllerProvider.overrideWith(
          (_) => TimelineController(
            scrollController: AutoScrollController(
              viewportBoundaryGetter: _timelineBoundary,
            ),
          ),
        ),
      ],
      // Toasts are laid over the page, so they need the measured bar height to
      // sit above it rather than over the query field.
      child: ValueListenableBuilder<double>(
        valueListenable: HomeSearchBar.height,
        builder: (context, bottom, child) =>
            ToastInset(bottom: bottom, child: child!),
        child: const _Home(),
      ),
    );
  }
}

class _Home extends HookConsumerWidget {
  const _Home();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final servers = ref.watch(serverStateProvider);
    final redirecting = useRef(false);
    useEffect(() {
      if (servers.isEmpty ||
          servers.any((it) => it.id == session.serverId) ||
          redirecting.value) {
        return null;
      }
      redirecting.value = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final currentServers = ref.read(serverStateProvider);
        if (currentServers.isEmpty ||
            currentServers.any((it) => it.id == session.serverId)) {
          redirecting.value = false;
          return;
        }
        final lastActiveId = ref.read(serverSettingStateProvider).lastActiveId;
        final fallbackId = currentServers.any((it) => it.id == lastActiveId)
            ? lastActiveId
            : currentServers.first.id;
        unawaited(
          context.router.resetToHome(SearchSession(serverId: fallbackId)),
        );
      });
      return null;
    }, [servers, session.serverId]);

    final searchBar = ref.watch(searchBarControllerProvider(session));
    // Selection is a layer of state like the open search bar: Back unwinds it
    // before it leaves the screen.
    final hasSelection = ref.watch(
      postSelectionProvider.select((it) => it.isNotEmpty),
    );
    final scaffoldKey = useMemoized(GlobalKey<ScaffoldState>.new, const []);
    final drawerWidth =
        MediaQuery.sizeOf(
          context,
        ).width.clamp(0.0, DesignTokens.drawerMaxWidth) -
        DesignTokens.drawerContentPeek;
    final allowPop = useState(false);
    const maybePopTimeout = Duration(seconds: 3);
    final maybePopTimer = useMemoized(
      () => RestartableTimer(maybePopTimeout, () {
        if (context.mounted) allowPop.value = false;
      })..cancel(),
      const [],
    );
    useEffect(() => maybePopTimer.cancel, [maybePopTimer]);

    return Scaffold(
      key: scaffoldKey,
      extendBody: true,
      drawer: servers.isEmpty ? null : HomeDrawer(maxWidth: drawerWidth),
      // The whole width is draggable while the search bar is closed. A narrow
      // edge zone loses the gesture race to the system back gesture on
      // gesture-nav devices, so the drawer could not be swiped open at all;
      // the grid has no competing horizontal drag to lose here.
      drawerEdgeDragWidth: (searchBar.isOpen || servers.isEmpty)
          ? 0
          : MediaQuery.sizeOf(context).width,
      body: StyledOverlayRegion(
        child: PopScope(
          canPop:
              (allowPop.value || context.router.canPop()) &&
              !searchBar.isOpen &&
              !hasSelection,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;

            if (scaffoldKey.currentState?.isDrawerOpen ?? false) {
              maybePopTimer.cancel();
              allowPop.value = false;
              context.scaffoldMessenger.hideCurrentSnackBar();
              scaffoldKey.currentState?.closeDrawer();
              return;
            }

            if (hasSelection) {
              maybePopTimer.cancel();
              context.scaffoldMessenger.hideCurrentSnackBar();
              ref.read(postSelectionProvider.notifier).clear();
              return;
            }

            if (searchBar.isOpen) {
              maybePopTimer.cancel();
              context.scaffoldMessenger.hideCurrentSnackBar();
              searchBar.close();
              return;
            }

            if (!allowPop.value && !context.router.canPop()) {
              allowPop.value = true;
              showToast(
                context,
                context.t.retryPopBack,
                duration: maybePopTimeout,
              );
              maybePopTimer.cancel();
              maybePopTimer.reset();
            }
          },
          child: const HomeContent(),
        ),
      ),
    );
  }
}
