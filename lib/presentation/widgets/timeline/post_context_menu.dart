import 'dart:math' as math;
import 'dart:ui';

import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/app_surfaces.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:flutter/material.dart';

/// Actions offered by the long-press context menu on a timeline card.
enum PostContextMenuAction { select, favorite, download, share, source }

/// One tappable row in the [showPostContextMenu] card.
class PostContextMenuEntry {
  const PostContextMenuEntry({
    required this.action,
    required this.icon,
    required this.label,
    this.enabled = true,
  });

  final PostContextMenuAction action;
  final IconData icon;
  final String label;

  /// Dimmed and non-tappable when false (e.g. share/source without a link).
  final bool enabled;
}

const double _kCardRadius = DesignTokens.radiusXl;
const double _kCardMaxWidth = 232;
const double _kChipSize = 24;
const double _kBackdropBlur = 11;
const double _kBackdropOpacity = 0.16;

/// Shows the post context menu as a floating card over a blurred,
/// tap-to-dismiss backdrop, resolving to the tapped action (or `null` when
/// dismissed).
Future<PostContextMenuAction?> showPostContextMenu(
  BuildContext context, {
  required List<List<PostContextMenuEntry>> groups,
  Offset? position,
}) {
  final reduced = context.reducedMotion;
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);

  return navigator.push<PostContextMenuAction>(
    _ContextMenuRoute(
      groups: groups,
      position: position,
      reducedMotion: reduced,
      themes: themes,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}

class _ContextMenuRoute extends PopupRoute<PostContextMenuAction> {
  _ContextMenuRoute({
    required this.groups,
    required this.position,
    required this.reducedMotion,
    required this.themes,
    required this.barrierLabel,
  });

  final List<List<PostContextMenuEntry>> groups;
  final Offset? position;
  final bool reducedMotion;
  final CapturedThemes themes;

  @override
  final String? barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  Duration get transitionDuration =>
      reducedMotion ? AppMotion.durationFade : AppMotion.durationMedium;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? AppMotion.durationFade : AppMotion.durationMicro;

  late final CurvedAnimation _fade;

  @override
  void install() {
    super.install();
    _fade = CurvedAnimation(
      parent: animation!,
      curve: AppMotion.curveEnter,
      reverseCurve: AppMotion.curveExit,
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return themes.wrap(
      _ContextMenuView(
        animation: animation,
        groups: groups,
        position: position,
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, inner) =>
          Opacity(opacity: _fade.value.clamp(0.0, 1.0), child: inner),
      child: child,
    );
  }
}

double _clamp01(double value) => value < 0 ? 0 : (value > 1 ? 1 : value);

class _ContextMenuView extends StatefulWidget {
  const _ContextMenuView({
    required this.animation,
    required this.groups,
    this.position,
  });

  final Animation<double> animation;
  final List<List<PostContextMenuEntry>> groups;
  final Offset? position;

  @override
  State<_ContextMenuView> createState() => _ContextMenuViewState();
}

class _ContextMenuViewState extends State<_ContextMenuView> {
  late final CurvedAnimation _card = CurvedAnimation(
    parent: widget.animation,
    curve: AppMotion.curveSpringSoft,
    reverseCurve: AppMotion.curveExit,
  );

  @override
  void dispose() {
    _card.dispose();
    super.dispose();
  }

  Alignment _originAlignment(
    Size screenSize,
    double cardWidth,
    double estimatedHeight,
  ) {
    final point = widget.position;
    if (point == null) return Alignment.center;

    final flippedX =
        point.dx + _MenuLayout._gap + cardWidth >
        screenSize.width - DesignTokens.spacingMd;
    final flippedY =
        point.dy + _MenuLayout._gap + estimatedHeight >
        screenSize.height - DesignTokens.spacingMd;
    return Alignment(flippedX ? 1.0 : -1.0, flippedY ? 1.0 : -1.0);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.reducedMotion;
    final travel = reduced ? 0.0 : AppMotion.chromeTravel;
    final screenSize = context.mqSize;
    final cardWidth = math.min(
      screenSize.width - DesignTokens.spacingXl,
      _kCardMaxWidth,
    );
    final rowCount = widget.groups.fold<int>(0, (sum, g) => sum + g.length);
    final estimatedHeight =
        rowCount * DesignTokens.controlHeightMin +
        math.max(0, widget.groups.length - 1) +
        DesignTokens.spacingXs * 2;
    final originAlignment = _originAlignment(
      screenSize,
      cardWidth,
      estimatedHeight,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: _MenuBackdrop(onTap: () => Navigator.of(context).pop()),
        ),
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _MenuLayout(
              anchor: widget.position,
              margin: DesignTokens.spacingMd,
            ),
            child: AnimatedBuilder(
              animation: _card,
              builder: (context, child) {
                if (reduced) return child!;
                final t = _card.value;
                return Transform.translate(
                  offset: Offset(0, travel * (1 - t)),
                  child: Transform.scale(
                    alignment: originAlignment,
                    scale: 0.94 + 0.06 * t,
                    child: child,
                  ),
                );
              },
              child: _MenuCard(
                animation: widget.animation,
                groups: widget.groups,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MenuBackdrop extends StatelessWidget {
  const _MenuBackdrop({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scrim = context.colorScheme.scrim;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: _kBackdropBlur,
          sigmaY: _kBackdropBlur,
        ),
        child: ColoredBox(color: scrim.withValues(alpha: _kBackdropOpacity)),
      ),
    );
  }
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({required this.anchor, required this.margin});

  final Offset? anchor;
  final double margin;

  static const double _gap = 6;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final point = anchor;
    if (point == null) {
      return Offset(
        (size.width - childSize.width) / 2,
        (size.height - childSize.height) / 2,
      );
    }

    var dx = point.dx + _gap;
    var dy = point.dy + _gap;
    if (dx + childSize.width > size.width - margin) {
      dx = point.dx - childSize.width - _gap;
    }
    if (dy + childSize.height > size.height - margin) {
      dy = point.dy - childSize.height - _gap;
    }

    final maxX = math.max(margin, size.width - childSize.width - margin);
    final maxY = math.max(margin, size.height - childSize.height - margin);
    return Offset(dx.clamp(margin, maxX), dy.clamp(margin, maxY));
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.margin != margin;
}

class _MenuCard extends StatefulWidget {
  const _MenuCard({required this.animation, required this.groups});

  final Animation<double> animation;
  final List<List<PostContextMenuEntry>> groups;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  late final List<CurvedAnimation> _rowOpacities = _buildRowOpacities();
  late final List<CurvedAnimation> _rowMotions = _buildRowMotions();

  List<CurvedAnimation> _buildRowOpacities() {
    final count = widget.groups.fold<int>(0, (sum, it) => sum + it.length);
    return [for (var i = 0; i < count; i++) _rowCurve(i, AppMotion.curveEnter)];
  }

  List<CurvedAnimation> _buildRowMotions() {
    final count = widget.groups.fold<int>(0, (sum, it) => sum + it.length);
    return [
      for (var i = 0; i < count; i++) _rowCurve(i, AppMotion.curveSpringSoft),
    ];
  }

  @override
  void dispose() {
    for (final animation in _rowOpacities) {
      animation.dispose();
    }
    for (final animation in _rowMotions) {
      animation.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final flat = AppSurfacePolicy.of(context).flat;
    final width = math.min(
      context.mqSize.width - DesignTokens.spacingXl,
      _kCardMaxWidth,
    );

    final children = <Widget>[];
    var rowIndex = 0;
    for (var g = 0; g < widget.groups.length; g++) {
      if (g > 0) {
        children.add(
          Divider(
            height: 1,
            thickness: 1,
            indent: DesignTokens.spacingSm,
            endIndent: DesignTokens.spacingSm,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
        );
      }
      for (final entry in widget.groups[g]) {
        final index = rowIndex++;
        children.add(
          _MenuRowTile(
            entry: entry,
            routeAnimation: widget.animation,
            opacity: _rowOpacities[index],
            motion: _rowMotions[index],
            onTap: () => Navigator.of(context).pop(entry.action),
          ),
        );
      }
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_kCardRadius),
          boxShadow: [
            BoxShadow(
              color: DesignTokens.shadowColor(scheme),
              blurRadius: 40,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_kCardRadius),
          child: Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(_kCardRadius),
              border: flat
                  ? Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                    )
                  : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.spacingXs),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _rowStart(int index) {
    const starts = [0.03, 0.11, 0.175, 0.225, 0.265];
    if (index < starts.length) return starts[index];
    return math.min(0.265 + (index - starts.length + 1) * 0.03, 0.40);
  }

  CurvedAnimation _rowCurve(int index, Curve curve) {
    final start = _rowStart(index);
    final end = math.min(start + 0.50, 1.0);
    return CurvedAnimation(
      parent: widget.animation,
      curve: Interval(start, end, curve: curve),
    );
  }
}

class _MenuRowTile extends StatelessWidget {
  const _MenuRowTile({
    required this.entry,
    required this.routeAnimation,
    required this.opacity,
    required this.motion,
    required this.onTap,
  });

  final PostContextMenuEntry entry;
  final Animation<double> routeAnimation;
  final Animation<double> opacity;
  final Animation<double> motion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final enabled = entry.enabled;
    final labelColor = enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.38);
    final iconBackground = enabled
        ? scheme.secondaryContainer
        : scheme.onSurface.withValues(alpha: 0.08);
    final iconColor = enabled
        ? scheme.onSecondaryContainer
        : scheme.onSurface.withValues(alpha: 0.38);

    final reduced = context.reducedMotion;
    final effectiveOpacity = reduced ? kAlwaysCompleteAnimation : opacity;
    final effectiveMotion = reduced ? kAlwaysCompleteAnimation : motion;

    return AnimatedBuilder(
      animation: Listenable.merge([
        routeAnimation,
        effectiveOpacity,
        effectiveMotion,
      ]),
      builder: (context, child) {
        final exiting =
            routeAnimation.status == AnimationStatus.reverse ||
            routeAnimation.status == AnimationStatus.dismissed;
        final op = exiting ? 1.0 : _clamp01(effectiveOpacity.value);
        final t = exiting ? 1.0 : effectiveMotion.value;
        return IgnorePointer(
          ignoring: op == 0 || exiting,
          child: ExcludeSemantics(
            excluding: op == 0,
            child: Opacity(
              opacity: op,
              child: reduced
                  ? child
                  : Transform.translate(
                      offset: Offset(0, AppMotion.chromeTravel * 0.6 * (1 - t)),
                      child: child,
                    ),
            ),
          ),
        );
      },
      child: Semantics(
        button: true,
        enabled: enabled,
        child: InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DesignTokens.controlHeightMin,
            ),
            child: Row(
              children: [
                const SizedBox(width: DesignTokens.spacingSm),
                Container(
                  width: _kChipSize,
                  height: _kChipSize,
                  decoration: BoxDecoration(
                    color: iconBackground,
                    borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                  ),
                  child: Icon(entry.icon, size: 16, color: iconColor),
                ),
                const SizedBox(width: DesignTokens.spacingSm),
                Expanded(
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.theme.textTheme.labelLarge?.copyWith(
                      color: labelColor,
                    ),
                  ),
                ),
                const SizedBox(width: DesignTokens.spacingSm),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
