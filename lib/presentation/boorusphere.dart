import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/app_lock/secure_app_lock_repo.dart';
import 'package:boorusphere/data/repository/fallback_box.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/helper.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_boot_state.dart';
import 'package:boorusphere/presentation/provider/app_lock/app_lock_state.dart';
import 'package:boorusphere/presentation/provider/app_updater.dart';
import 'package:boorusphere/presentation/provider/data_backup/periodic_backup_runner.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/presentation/provider/download/downloader_handle.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/routes/app_route_observer.dart';
import 'package:boorusphere/presentation/routes/app_router.dart';
import 'package:boorusphere/presentation/routes/predictive_back_scope.dart';
import 'package:boorusphere/presentation/routes/route_visibility.dart';
import 'package:boorusphere/presentation/screens/app_lock/app_lock_screen.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_theme_builder.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/utils/http/overrides.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:boorusphere/utils/secure_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// What the app lost at boot, in terms the boot card can report.
enum BootProblem {
  /// The server list could not be loaded. A retry can still work.
  servers,

  /// The settings box never opened, so this run cannot keep preferences.
  settings,

  /// A storage box only opened as an empty stand-in, so this run starts
  /// without that data and cannot keep changes made to it.
  storage,

  /// The lock record could not be read even after retries, so this run has
  /// no lock at all. Only a restart can try the store again.
  lock,
}

class Boorusphere extends HookConsumerWidget {
  const Boorusphere({super.key});

  /// Runs the work that has to finish before the timeline is shown.
  ///
  /// [onCompleted] always runs: the boot gate waits on it, so a failure that
  /// skipped it would leave the spinner on screen for the rest of the session.
  /// The failure is handed back instead, so the app opens with an empty server
  /// list and a way to try again.
  Future<void> initializeAsyncStates(
    WidgetRef ref, {
    required void Function(BootProblem? problem) onCompleted,
  }) async {
    BootProblem? problem;
    try {
      await ref
          .read(serverStateProvider.notifier)
          .populate(seedDefaults: false);
    } catch (e, stack) {
      mainLog.e('Boot: failed to load the server list', e, stack);
      problem = BootProblem.servers;
    }

    // A box that only opened as an empty stand-in outranks the others: the run
    // starts without that data and anything written to it is left behind on
    // the next start, while a retry of the list above would only read the
    // stand-in and report success.
    //
    // The settings box can fail on its own while the server list loads fine.
    // The app then runs on defaults, so the failure is reported through the
    // same card instead of resetting the user's preferences without a word.
    if (degradedBoxNames.isNotEmpty) {
      problem = BootProblem.storage;
    } else if (ref.read(appLockRepoProvider) is DisabledAppLockRepo) {
      // The lock failed open: this run is unprotected, which the user has to
      // hear about even when everything else started fine. It outranks the
      // settings fallback but not lost data, and a retry from the snackbar
      // cannot reopen a store that was already retried at boot.
      problem = BootProblem.lock;
    } else if (!ref.read(settingsRepoProvider).isPersistent) {
      problem = BootProblem.settings;
    }

    try {
      final envRepo = ref.read(envRepoProvider);
      final appStateRepo = ref.read(appStateRepoProvider);
      final updater = ref.read(appUpdaterProvider.notifier);
      // A store that never opened reads as a fresh install on every launch;
      // clearing on that would delete an update downloaded in this run.
      if (appStateRepo.isPersistent &&
          envRepo.appVersion.isNewerThan(appStateRepo.version)) {
        await updater.clear();
      }
      // The plugin keeps its task across a restart. Reattaching to it is what
      // keeps Install on offer instead of deleting a finished APK on the next
      // tap of Download.
      await updater.restore();
    } catch (e, stack) {
      mainLog.e('Boot: failed to restore the update state', e, stack);
    }

    onCompleted(problem);
  }

  /// Reports a boot problem the app survived.
  ///
  /// Only a failed list load offers a retry: the boxes are opened before the
  /// app is built, so retrying them from here would report success while the
  /// run kept going on defaults or on a stand-in.
  void _reportBootFailure(
    BuildContext context,
    WidgetRef ref,
    GlobalKey<ScaffoldMessengerState> messenger,
    BootProblem problem,
  ) {
    final t = TranslationProvider.of(context).translations;
    final messengerState = messenger.currentState;
    if (messengerState == null) return;

    final message = switch (problem) {
      BootProblem.servers => t.error.serverListUnavailable,
      BootProblem.settings => t.error.settingsUnavailable,
      BootProblem.storage => t.error.storageUnavailable,
      BootProblem.lock => t.error.lockUnavailable,
    };
    final retryable = problem == BootProblem.servers;

    messengerState.hideCurrentSnackBar();
    showToastOn(
      messengerState,
      message,
      actionLabel: retryable ? t.retry : null,
      onAction: retryable
          ? () {
              ref
                  .read(serverStateProvider.notifier)
                  .populate(seedDefaults: false)
                  .catchError((Object error, StackTrace stack) {
                    mainLog.e(
                      'Boot: retrying the server list failed',
                      error,
                      stack,
                    );
                    if (!context.mounted) return;
                    _reportBootFailure(context, ref, messenger, problem);
                  });
            }
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(uiSettingStateProvider.select((ui) => ui.locale));
    final theme = ref.watch(
      uiSettingStateProvider.select((ui) => ui.themeMode),
    );
    final isMidnight = ref.watch(
      uiSettingStateProvider.select((ui) => ui.midnightMode),
    );
    final flagSecure = ref.watch(
      uiSettingStateProvider.select((ui) => ui.flagSecure),
    );
    final appLock = ref.watch(appLockProvider);
    final backDispatcher = useMemoized(
      () => _LockAwareBackButtonDispatcher(
        isLocked: () => ref.read(appLockProvider).isLocked,
      ),
      const [],
    );
    final envRepo = ref.watch(envRepoProvider);
    final cookieJar = ref.watch(cookieJarProvider);
    final router = useMemoized(AppRouter.new);
    final routerConfig = useMemoized(
      () => RouterConfig<UrlState>(
        routeInformationProvider: router.routeInfoProvider(),
        routeInformationParser: router.defaultRouteParser(),
        routerDelegate: router.delegate(
          navigatorObservers: () => [AppRouteObserver(ref), appRouteObserver],
        ),
        // Back must not reach the navigator under the lock cover: it would
        // pop pages the user cannot see, or close the app. The builder sits
        // above the Router, so a BackButtonListener cannot be used here.
        backButtonDispatcher: backDispatcher,
      ),
      [router, backDispatcher],
    );
    final messengerKey = useMemoized(
      GlobalKey<ScaffoldMessengerState>.new,
      const [],
    );
    final initialized = useState(false);
    final sdkVersion = envRepo.sdkVersion;

    // All hooks must run unconditionally on every build (`flutter_hooks`
    // requires a stable hook count). Don't reorder these or insert hooks below
    // the early `if (!initialized.value) return` guard.

    useEffect(() {
      initializeAsyncStates(
        ref,
        onCompleted: (problem) {
          // Whatever the outcome, the server list is settled now: the start
          // page may open the timeline.
          ref.read(appBootStateProvider.notifier).complete();
          initialized.value = true;
          if (problem != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!context.mounted) return;
              _reportBootFailure(context, ref, messengerKey, problem);
            });
          }
          // The interval check reads stored settings, so it waits for the
          // boxes to be open instead of running during the first frame.
          unawaited(ref.read(periodicBackupRunnerProvider).maybeRun());
        },
      );
      return null;
    }, const []);

    // Nothing runs while the app is in the background, so every return to the
    // foreground is a chance for a backup that came due to catch up. The same
    // transitions are what arm and fire the app lock.
    useEffect(() {
      final lock = ref.read(appLockProvider.notifier);
      final listener = AppLifecycleListener(
        onPause: lock.onAppPaused,
        onResume: () {
          lock.onAppResumed();
          ref.read(downloadFileRevisionProvider.notifier).bump();
          unawaited(ref.read(periodicBackupRunnerProvider).maybeRun());
        },
      );
      return listener.dispose;
    }, const []);

    useEffect(() {
      HttpOverrides.global = CustomHttpOverrides(cookieJar: cookieJar);
      return () {
        HttpOverrides.global = null;
      };
    }, [cookieJar]);

    useEffect(() {
      LocaleHelper.update(locale);
      return null;
    }, [locale]);

    useEffect(() {
      unawaited(SecureScreen.setFlagSecure(flagSecure));
      return null;
    }, [flagSecure]);

    useEffect(() {
      final downloader = ref.read(downloaderProvider);
      ref
          .read(downloaderHandleProvider)
          .listen(downloader.enqueueProgressEvent);
      unawaited(downloader.enqueueCatchUp());
      return null;
    }, const []);

    useEffect(() {
      if (sdkVersion > 28) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }
      return null;
    }, [sdkVersion]);

    return AppThemeBuilder(
      builder: (context, appTheme) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        title: 'Boorusphere',
        theme: appTheme.day,
        darkTheme: isMidnight ? appTheme.midnight : appTheme.night,
        themeMode: theme,
        routerConfig: routerConfig,
        locale: TranslationProvider.of(context).locale.digestedFlutterLocale,
        supportedLocales: AppLocaleUtils.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // The boot gate lives inside the app, so the frame that waits for
        // the servers carries the theme instead of a blank window.
        builder: (context, child) {
          final reduced = context.reducedMotion;
          final content = AnimatedSwitcher(
            duration: context.motionFadeDuration(AppMotion.durationMedium),
            switchInCurve: AppMotion.curveEnter,
            switchOutCurve: AppMotion.curveExit,
            child: initialized.value
                ? KeyedSubtree(
                    key: const ValueKey('app-content'),
                    child: child ?? const SizedBox.shrink(),
                  )
                : const _BootScreen(key: ValueKey('boot-screen')),
          );

          // The content keeps the same slot in the tree whether the cover is
          // up or not: only the properties around it change. Wrapping it in a
          // Stack on lock and unwrapping it on unlock would tear the navigator
          // down on every unlock, losing the page the user left and leaving a
          // Scaffold from the discarded subtree registered with the messenger,
          // which then throws on the next snackbar.
          //
          // The cover paints over every pixel; the tree beneath it is neither
          // reachable by touch nor read by a screen reader while it is up.
          //
          // Back is the one input the cover cannot block by painting: the
          // predictive gesture arrives on the binding, above the dispatcher
          // below, so the gate is published to the routes as well.
          return BackGate(
            allowed: !appLock.isLocked,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    excluding: appLock.isLocked,
                    child: IgnorePointer(
                      ignoring: appLock.isLocked,
                      child: content,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !appLock.isLocked,
                    child: AnimatedSwitcher(
                      duration: context.motionFadeDuration(
                        AppMotion.durationMicro,
                      ),
                      reverseDuration: AppMotion.durationFade,
                      switchInCurve: AppMotion.curveEnter,
                      switchOutCurve: AppMotion.curveExit,
                      transitionBuilder: (lockChild, animation) {
                        if (reduced ||
                            lockChild.key != const ValueKey('lock-cover')) {
                          return FadeTransition(
                            opacity: animation,
                            child: lockChild,
                          );
                        }
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 1.04,
                              end: 1.0,
                            ).animate(animation),
                            child: lockChild,
                          ),
                        );
                      },
                      child: appLock.isLocked
                          ? const AppLockScreen(key: ValueKey('lock-cover'))
                          : const SizedBox.shrink(
                              key: ValueKey('lock-unlocked'),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// First frame: the themed surface with a single progress ring, so the gap
/// between the native launch screen and the timeline is not a blank window.
class _BootScreen extends StatelessWidget {
  const _BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: const Center(
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
    );
  }
}

/// Swallows the back gesture while the lock cover is up.
///
/// The root dispatcher is the only place Android back can be intercepted from:
/// the app builder sits above the Router, so a [BackButtonListener] there has
/// no [Router] to register with. Reading the state when the press arrives, not
/// when the dispatcher is built, keeps a stale closure from answering.
///
/// This answers the button and any gesture no route accepted. A gesture a
/// route did accept never reaches here, so [BackGate] closes that path too.
class _LockAwareBackButtonDispatcher extends RootBackButtonDispatcher {
  _LockAwareBackButtonDispatcher({required this.isLocked});

  final bool Function() isLocked;

  @override
  Future<bool> didPopRoute() async {
    if (isLocked()) return true;
    return super.didPopRoute();
  }
}

// Convert slang locale to flutter locale
extension on AppLocale {
  Locale get digestedFlutterLocale {
    if (this == AppLocale.uwu) {
      return AppLocale.en.flutterLocale;
    }

    // Return the actual locale
    return flutterLocale;
  }
}
