import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:flutter/material.dart';

/// Narrowest a dialog gets, as Material's own dialogs: short prompts still
/// read as a card rather than a tooltip.
const double _kDialogMinWidth = 280;

/// Widest a dialog gets on a large screen, so a line of text stays readable.
const double _kDialogMaxWidth = 560;

/// Space kept between a dialog and the screen edges.
const EdgeInsets _kDialogInset = EdgeInsets.symmetric(
  horizontal: 40,
  vertical: DesignTokens.spacingLg,
);

/// A dialog shell on a pane of [SurfaceGlass]: the same placement as
/// Material's [Dialog] (centred, held clear of the keyboard and the screen
/// edges), with the page's own glass in place of the opaque card.
///
/// The glass is drawn in the page's tone, so the theme's text and buttons sit
/// on it as they do on the page; its rim, not a drop shadow, lifts it off
/// the dimmed screen, since a shadow under a translucent card would show
/// through it as a smudge.
class GlassDialog extends StatelessWidget {
  const GlassDialog({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return AnimatedPadding(
      padding: media.viewInsets + _kDialogInset,
      duration: AppMotion.durationMicro,
      curve: AppMotion.curveEnter,
      child: MediaQuery.removeViewInsets(
        removeLeft: true,
        removeTop: true,
        removeRight: true,
        removeBottom: true,
        context: context,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: _kDialogMinWidth,
              maxWidth: _kDialogMaxWidth,
            ),
            child: SurfaceGlass(
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// An alert on glass: an optional [icon], a [title], the [content] and a row
/// of [actions], laid out on Material's alert dialog grid inside a
/// [GlassDialog].
///
/// The content scrolls when it outgrows the screen, so a long report never
/// pushes the actions out of reach.
class GlassAlertDialog extends StatelessWidget {
  const GlassAlertDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    this.actions = const [],
  });

  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dialogTheme = theme.dialogTheme;
    const edge = DesignTokens.spacingLg;
    const gap = DesignTokens.spacingMd;

    final icon = this.icon;
    final title = this.title;
    final content = this.content;

    return GlassDialog(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: title == null,
        label: title == null
            ? MaterialLocalizations.of(context).alertDialogLabel
            : null,
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (icon != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(edge, edge, edge, gap),
                  child: IconTheme.merge(
                    data: IconThemeData(
                      color: dialogTheme.iconColor ?? scheme.secondary,
                      size: 24,
                    ),
                    child: Center(child: icon),
                  ),
                ),
              if (title != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    edge,
                    icon == null ? edge : 0,
                    edge,
                    content == null ? edge : 0,
                  ),
                  child: DefaultTextStyle(
                    style:
                        (dialogTheme.titleTextStyle ??
                                theme.textTheme.headlineSmall)!
                            .copyWith(color: scheme.onSurface),
                    textAlign: icon == null
                        ? TextAlign.start
                        : TextAlign.center,
                    child: Semantics(
                      namesRoute: true,
                      container: true,
                      child: title,
                    ),
                  ),
                ),
              if (content != null)
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      edge,
                      title == null ? edge : gap,
                      edge,
                      edge,
                    ),
                    child: DefaultTextStyle(
                      style:
                          (dialogTheme.contentTextStyle ??
                                  theme.textTheme.bodyMedium)!
                              .copyWith(color: scheme.onSurfaceVariant),
                      child: content,
                    ),
                  ),
                ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(edge, 0, edge, edge),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: DesignTokens.spacingSm,
                    overflowAlignment: OverflowBarAlignment.end,
                    overflowSpacing: DesignTokens.spacingSm,
                    children: actions,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
