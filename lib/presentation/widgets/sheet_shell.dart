import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/drag_handle.dart';
import 'package:flutter/material.dart';

/// Opens a modal sheet built on [SheetShell].
Future<T?> showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AnimationStyle(
      duration: context.motionDuration(AppMotion.durationMedium),
      reverseDuration: context.motionDuration(AppMotion.durationMicro),
      curve: AppMotion.curveEnter,
      reverseCurve: AppMotion.curveExit,
    ),
    builder: builder,
  );
}

/// The chrome every sheet in the app shares.
///
/// A drag handle, a title with its dismiss control, an optional tab strip, the
/// active panel and an optional pinned footer. The shell owns the height cap
/// and the system insets, so a panel only describes its own content.
class SheetShell extends StatelessWidget {
  const SheetShell({
    super.key,
    required this.title,
    this.tabs,
    this.child,
    this.footer,
    this.maxHeightFactor = 0.78,
  });

  final String title;

  /// A [SheetTabs] strip, placed directly under the title.
  final Widget? tabs;

  final Widget? child;
  final Widget? footer;

  /// Share of the screen height the sheet may take before its panel scrolls.
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.theme.textTheme;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // The IME already limits the viewport. Let the form use every remaining
    // pixel, including while Android animates the keyboard into place.
    final cap = keyboard > 0
        ? double.infinity
        : media.size.height * maxHeightFactor;

    return Padding(
      // A text field inside the sheet has to clear the keyboard.
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: cap),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Reserve room for a two-line heading, a field, an action and
              // their insets. When space runs out the whole sheet scrolls.
              // Keep the field mounted across inset changes to preserve focus.
              final minimum =
                  4 * DesignTokens.controlHeightMin +
                  3 * media.textScaler.scale(textTheme.titleMedium!.fontSize!);
              final compact = constraints.maxHeight < minimum;
              return SingleChildScrollView(
                primary: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: compact
                        ? double.infinity
                        : constraints.maxHeight,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DragHandle(),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: DesignTokens.spacingMd,
                          right: DesignTokens.spacingXs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: DesignTokens.iconAction,
                              ),
                              tooltip: context.t.dismiss,
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ),
                      if (tabs case final tabs?) tabs,
                      if (child case final child?) Flexible(child: child),
                      if (footer case final footer?) ...[
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: context.colorScheme.outlineVariant,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            DesignTokens.spacingMd,
                            DesignTokens.spacingMd,
                            DesignTokens.spacingMd,
                            DesignTokens.spacingMd,
                          ),
                          child: footer,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One label in a [SheetTabs] strip.
class SheetTab {
  const SheetTab(this.label, {this.count});

  final String label;

  /// A muted readout on the trailing edge, such as how many items the tab
  /// holds, so the size of a panel is known before it is opened.
  final String? count;
}

/// Segmented strip that puts one panel in front of the visitor at a time.
///
/// It sits directly under the title, inside thumb reach, and the active label
/// carries a hairline-thin underline so the strip reads as a divider that
/// happens to be tappable rather than as a second toolbar. Labels size to
/// their own text and the underline hugs the word, so a short label does not
/// leave a bar hanging under empty space.
///
/// The tabs share the strip's width instead of scrolling: the sheet already
/// owns the horizontal gesture for moving between panels, and a scrollable
/// strip would claim that gesture back on the line where the swipe starts.
class SheetTabs extends StatelessWidget {
  const SheetTabs({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<SheetTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: DesignTokens.spacingXs),
      // The sheet's own surface is opaque, and the nearest Material above it
      // belongs to the page behind: without a transparent one here the tab's
      // ink would be painted under the sheet and never seen.
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _SheetTabButton(
                  tab: tabs[i],
                  selected: i == index,
                  onTap: () => onChanged(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SheetTabButton extends StatelessWidget {
  const _SheetTabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final SheetTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.theme.textTheme;
    final duration = context.motionDuration(AppMotion.durationMicro);
    final style = textTheme.labelLarge?.copyWith(
      color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    );

    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: DesignTokens.controlHeightMin,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth = constraints.maxWidth.isFinite
                  ? (constraints.maxWidth - DesignTokens.spacingCardInset * 2)
                        .clamp(0.0, double.infinity)
                  : double.infinity;
              final count = tab.count;
              final countStyle = textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              );
              const gap = DesignTokens.spacingXs + 2;
              var showCount = false;
              if (count != null) {
                final metrics = TextPainter(
                  text: TextSpan(
                    children: [
                      TextSpan(text: tab.label, style: style),
                      TextSpan(text: count, style: countStyle),
                    ],
                  ),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout();
                showCount = metrics.width + gap <= contentWidth;
                metrics.dispose();
              }

              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentWidth),
                  // The column takes the label's width, so the underline marks
                  // the word rather than the tab's third of the strip.
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: AnimatedDefaultTextStyle(
                                duration: duration,
                                curve: AppMotion.curveEnter,
                                style: style ?? const TextStyle(),
                                child: Text(
                                  tab.label,
                                  semanticsLabel: !showCount && count != null
                                      ? '${tab.label} $count'
                                      : null,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (showCount && count != null) ...[
                              const SizedBox(width: gap),
                              Text(count, maxLines: 1, style: countStyle),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: selected ? 1.0 : 0.0),
                          duration: duration,
                          curve: selected
                              ? context.motionCurve(AppMotion.curveSpringSoft)
                              : AppMotion.curveExit,
                          builder: (context, value, child) {
                            final scaleX = value < 0 ? 0.0 : value;
                            return Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.diagonal3Values(
                                scaleX,
                                1.0,
                                1.0,
                              ),
                              child: child,
                            );
                          },
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
