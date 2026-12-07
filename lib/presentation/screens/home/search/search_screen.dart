import 'package:boorusphere/presentation/screens/home/search/search_bar.dart';
import 'package:boorusphere/presentation/screens/home/search/search_bar_controller.dart';
import 'package:boorusphere/presentation/screens/home/search/search_suggestion.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class SearchScreen extends HookConsumerWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(searchSessionProvider);
    final searchBar = ref.watch(searchBarControllerProvider(session));
    final isOpen = searchBar.isOpen;
    final reduced = context.reducedMotion;
    final animator = useAnimationController(initialValue: isOpen ? 1.0 : 0.0);
    final pendingCloseVelocity = useRef<double?>(null);

    void settlePanel(bool open, {double velocityPxPerSec = 0}) {
      final target = open ? 1.0 : 0.0;
      if (reduced) {
        animator.animateTo(
          target,
          duration: AppMotion.durationFade,
          curve: AppMotion.curveEnter,
        );
        return;
      }

      final height = MediaQuery.sizeOf(context).height;
      final dragRange = height > 0 ? height * 0.35 : 300.0;
      // Downward pointer velocity reduces panel progress (towards 0.0).
      final normalizedVelocity = -velocityPxPerSec / dragRange;

      animator.animateWith(
        SpringSimulation(
          AppMotion.springCriticallyDamped,
          animator.value,
          target,
          normalizedVelocity,
        ),
      );
    }

    useEffect(() {
      final velocity = !isOpen ? (pendingCloseVelocity.value ?? 0.0) : 0.0;
      pendingCloseVelocity.value = null;
      settlePanel(isOpen, velocityPxPerSec: velocity);
      return null;
    }, [isOpen, reduced]);

    final dismissed = useListenableSelector(
      animator,
      () => animator.value <= 0.001 && !animator.isAnimating,
    );
    final scrollController = useScrollController();

    return SizedBox.expand(
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          if (isOpen || !dismissed)
            AnimatedBuilder(
              animation: animator,
              builder: (context, child) {
                final t = animator.value.clamp(0.0, 1.0);
                final opacity = reduced
                    ? AppMotion.curveEnter.transform(t)
                    : (0.25 + 0.75 * AppMotion.curveEnter.transform(t)).clamp(
                        0.0,
                        1.0,
                      );
                if (reduced) {
                  return Opacity(opacity: opacity, child: child);
                }
                return Opacity(
                  opacity: opacity,
                  child: FractionalTranslation(
                    translation: Offset(0, 1.0 - t),
                    child: child,
                  ),
                );
              },
              child: SearchSuggestion(
                animator: animator,
                searchBar: searchBar,
                scrollController: scrollController,
                onSettle: (open, velocity) {
                  if (!open) {
                    pendingCloseVelocity.value = velocity;
                    searchBar.close();
                  } else {
                    settlePanel(true, velocityPxPerSec: velocity);
                  }
                },
              ),
            ),
          const HomeSearchBar(),
        ],
      ),
    );
  }
}
