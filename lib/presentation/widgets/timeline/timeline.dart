import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/pigeon/storage_util.pi.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/post_selection_provider.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/gesture_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/screens/post/enhanced_post_viewer.dart';
import 'package:boorusphere/presentation/theme/app_haptics.dart';
import 'package:boorusphere/presentation/theme/app_media_chrome.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/entity/content.dart';
import 'package:boorusphere/presentation/utils/extensions/booru_rating.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/download_dialog.dart';
import 'package:boorusphere/presentation/widgets/media_glass.dart';
import 'package:boorusphere/presentation/widgets/motion/tactile_press.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_context_menu.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:boorusphere/utils/number_format.dart';
import 'package:boorusphere/utils/url_validator.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// Selection border width for multi-select mode on timeline thumbnails.
const double _kSelectionBorderWidth = 3.0;

/// The on-image overlays paint over arbitrary artwork, so their scrim, plate
/// and label shadows come from [AppMediaChrome]: the theme's media role set,
/// built from the palette's neutral pair rather than from a per-widget literal.

/// Tile width at which the on-image overlays render at full size, and the floor
/// they shrink to however dense the grid gets.
const double _kOverlayBaseWidth = 130;
const double _kOverlayMinScale = 0.7;

/// Scale for the on-image overlay type and icons, derived from the tile width
/// so a dense grid shrinks the labels instead of clipping them away.
double _overlayScale(double tileWidth) =>
    (tileWidth / _kOverlayBaseWidth).clamp(_kOverlayMinScale, 1.0).toDouble();

/// The theme's small label style resized for the current overlay [scale], so
/// every on-image label shrinks by the same amount.
TextStyle _overlayLabelStyle(BuildContext context, double scale) {
  final base = context.theme.textTheme.labelSmall ?? const TextStyle();
  return base.copyWith(fontSize: (base.fontSize ?? 11) * scale);
}

/// Shared explicit-content blur for thumbnails. A single top-level
/// [ImageFilter] avoids allocating one per visible thumbnail per build.
final ImageFilter _kExplicitBlur = ImageFilter.blur(
  sigmaX: 5,
  sigmaY: 5,
  tileMode: TileMode.decal,
);

/// Hero flight builder shared by every thumbnail, so a single function
/// reference is used instead of one closure per visible item. The aspect
/// ratio is read off the source [_ThumbnailImage] at flight time.
Widget _thumbnailHeroShuttleBuilder(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final toHero = toHeroContext.widget as Hero;
  final fromHero = fromHeroContext.widget as Hero;
  final fromChild = fromHero.child;
  final aspectRatio = fromChild is _ThumbnailImage
      ? fromChild.post.aspectRatio
      : 1.0;
  final isLong = aspectRatio < 0.5;
  final isPop = flightDirection == HeroFlightDirection.pop;

  return Stack(
    alignment: Alignment.center,
    children: [
      AspectRatio(
        aspectRatio: isPop && isLong ? 0.5 : aspectRatio,
        child: isPop ? ClipRect(child: toHero.child) : toHero.child,
      ),
    ],
  );
}

/// First safe http(s) target for the "open source" action: the post's own
/// source page, then the booru post page, then the raw file.
String? _sourceLinkOf(Post post) {
  if (isSafeUrl(post.source)) return post.source;
  if (isSafeUrl(post.postUrl)) return post.postUrl;
  if (isSafeUrl(post.originalFile)) return post.originalFile;
  return null;
}

/// The most identifying tag for the card placard: artist first, then the
/// copyright (manga/anime/game), character and finally general tag.
String? _topTagOf(Post post) {
  if (post.tagsArtist.isNotEmpty) return post.tagsArtist.first;
  if (post.tagsCopyright.isNotEmpty) return post.tagsCopyright.first;
  if (post.tagsCharacter.isNotEmpty) return post.tagsCharacter.first;
  if (post.tagsGeneral.isNotEmpty) return post.tagsGeneral.first;
  if (post.tags.isNotEmpty && post.tags.first.isNotEmpty) {
    return post.tags.first;
  }
  return null;
}

/// Accessible name for a timeline card: the identifying tag, the rating and
/// the score. Everything the card draws on the image is folded in here, so the
/// card reads as one item instead of a set of loose chips.
String _cardSemanticsLabel(BuildContext context, Post post) {
  final tag = _topTagOf(post);
  final rating = post.rating.describe(context);

  final ext = post.originalFile.fileExt.toUpperCase();
  final dimensions = post.width > 0 && post.height > 0
      ? '${post.width}×${post.height}'
      : '';

  // Everything the card draws is folded in here, so the overlays can stay out
  // of the semantics tree. A post with no tag, rating or score still needs a
  // name, hence the id fallback.
  final parts = [
    if (tag != null) tag,
    if (rating.isNotEmpty) rating,
    if (post.score != 0) '${context.t.score} ${post.score}',
    if (ext.isNotEmpty) ext,
    if (dimensions.isNotEmpty) dimensions,
  ];

  return parts.isEmpty ? '#${post.id}' : parts.join(', ');
}

class Timeline extends ConsumerWidget {
  const Timeline({super.key, required this.posts, this.enableSelection = true});

  final Iterable<Post> posts;

  /// Whether cards can enter multi-select mode. Disabled on screens without a
  /// batch action bar (e.g. Favorites), where selecting would be a dead end.
  final bool enableSelection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grid = ref.watch(uiSettingStateProvider.select((ui) => ui.grid));
    // Aspect-scoped read: invalidate this build only on a DPR change, not on
    // keyboard insets, brightness, etc.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final scrollController = ref.watch(
      timelineControllerProvider.select((it) => it.scrollController),
    );
    final blurExplicit = ref.watch(
      contentSettingStateProvider.select((it) => it.blurExplicit),
    );

    // Convert to list once for better performance
    final postsList = posts is List<Post>
        ? posts as List<Post>
        : posts.toList();

    // The base constructor is used instead of `SliverMasonryGrid.count` so
    // the child delegate can turn off the automatic keep-alive and repaint
    // boundary wrappers: the masonry render object ignores keep-alives and
    // every item is already wrapped in a RepaintBoundary below, so the
    // wrappers are pure overhead. (`count` exposes neither flag.)
    //
    // A sliver layout builder runs again whenever its constraints change, and
    // the scroll offset is one of them, so it runs on every frame of a
    // scroll. The grid depends on the cross-axis extent alone: the grid built
    // for an extent is handed back as the same widget until the extent
    // changes, so a scroll frame neither rebuilds the grid nor relays out
    // every visible tile.
    double? builtExtent;
    Widget? builtGrid;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final extent = constraints.crossAxisExtent;
        if (builtGrid != null && extent == builtExtent) return builtGrid!;
        builtExtent = extent;
        // Columns, tile width and decode size all come from the extent this
        // sliver is actually handed, which already excludes the caller's grid
        // padding. Counting columns from the screen width instead made the
        // thumbnails decode wider than they render on every device.
        final columns = ((constraints.crossAxisExtent / 200).round() + grid)
            .clamp(1, 100)
            .toInt();
        // The overlays are sized from the width the grid actually hands each
        // tile, so a dense grid shrinks them instead of clipping the labels.
        final tileWidth =
            (constraints.crossAxisExtent -
                DesignTokens.spacingSm * (columns - 1)) /
            columns;
        final overlayScale = _overlayScale(tileWidth);
        final cacheBaseWidth = (tileWidth * dpr).round();

        // Unkeyed, so a change in the column count (the grid button, a
        // rotation) re-places the tiles in the new columns and keeps the
        // first visible one where it was, instead of starting a new grid.
        return builtGrid = SliverMasonryGrid(
          gridDelegate: SliverSimpleGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
          ),
          mainAxisSpacing: DesignTokens.spacingSm,
          crossAxisSpacing: DesignTokens.spacingSm,
          // Every tile's height follows from its post, so the grid places the
          // tiles without building them: a jump deep into a long timeline or
          // a change in the column count no longer builds every tile before
          // the ones in view.
          mainAxisExtentBuilder: (index, crossAxisExtent) =>
              index < postsList.length
              ? _ThumbnailImage.extentOf(postsList[index], crossAxisExtent)
              : null,
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              return RepaintBoundary(
                child: _ThumbnailCard(
                  tileWidth: tileWidth,
                  overlayScale: overlayScale,
                  cacheBaseWidth: cacheBaseWidth,
                  postdata: (index, postsList[index]),
                  controller: scrollController,
                  blurExplicit: blurExplicit,
                  enableSelection: enableSelection,
                  onTap: () {
                    context.scaffoldMessenger.removeCurrentSnackBar();

                    // Use enhanced post viewer with configurable swipe mode
                    final gestureSettings = ref.read(
                      gestureSettingStateProvider,
                    );
                    EnhancedPostViewer.open(
                      context,
                      index: index,
                      posts: postsList,
                      swipeMode: gestureSettings.swipeMode,
                      swipeThreshold: gestureSettings.swipeDownThreshold,
                      enableSwipeToDetails:
                          gestureSettings.enableSwipeToDetails,
                      enableSwipeToDismiss:
                          gestureSettings.enableSwipeToDismiss,
                    );
                  },
                ),
              );
            },
            childCount: postsList.length,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: false,
          ),
        );
      },
    );
  }
}

class _ThumbnailCard extends HookConsumerWidget {
  const _ThumbnailCard({
    required this.postdata,
    required this.controller,
    required this.blurExplicit,
    required this.enableSelection,
    this.onTap,
    required this.tileWidth,
    required this.overlayScale,
    required this.cacheBaseWidth,
  });

  final (int, Post) postdata;
  final AutoScrollController controller;
  final bool blurExplicit;
  final bool enableSelection;
  final void Function()? onTap;
  final double tileWidth;
  final double overlayScale;
  final int cacheBaseWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (index, post) = postdata;
    final isSelected = ref.watch(
      postSelectionProvider.select((sel) => sel.contains(post.id)),
    );
    final effectiveRatio = post.aspectRatio < 0.5 ? 0.5 : post.aspectRatio;
    final estimatedTileHeight = tileWidth / effectiveRatio;
    final showBottomOverlays = tileWidth >= 140 && estimatedTileHeight >= 64;
    // The ring and the corner check are opacity changes, never movement, so
    // reduced motion keeps them at the short fade instead of dropping them.
    final overlayFade = context.motionFadeDuration(AppMotion.durationMicro);

    void handleTap() {
      if (enableSelection && ref.read(postSelectionProvider).isNotEmpty) {
        // If selection mode is active, toggle selection
        fireHaptic(ref, AppHaptics.of(context).select);
        ref.read(postSelectionProvider.notifier).toggle(post.id);
      } else if (onTap != null) {
        // Otherwise, open the post viewer
        onTap!();
      }
    }

    void handleLongPress(Offset? position) {
      fireHaptic(ref, AppHaptics.of(context).contextMenu);
      unawaited(_showCardMenu(context, ref, position));
    }

    return AutoScrollTag(
      key: ValueKey(post.viewId),
      controller: controller,
      index: index,
      highlightColor: context.theme.colorScheme.surfaceTint,
      // One node per card. The visible overlays are excluded from the
      // semantics tree (their text is folded into the label below), so a
      // screen reader announces the post and its state once instead of
      // reading a handful of unlabelled chips.
      child: Semantics(
        container: true,
        button: true,
        selected: enableSelection ? isSelected : null,
        label: _cardSemanticsLabel(context, post),
        onTap: handleTap,
        // A screen-reader long-press carries no finger position, so the menu
        // falls back to placing itself beside the card.
        onLongPress: () => handleLongPress(null),
        child: ExcludeSemantics(
          child: GestureDetector(
            // Opaque so taps anywhere on the card (including the overlay
            // labels) open the viewer like taps on the thumbnail do.
            behavior: HitTestBehavior.opaque,
            onTap: handleTap,
            onLongPressStart: (details) =>
                handleLongPress(details.globalPosition),
            child: TactilePress(
              enabled: !isSelected,
              pressedScale: 0.96,
              child: AnimatedScale(
                // Picking a tile settles it back inside its own slot: the
                // reader is taking hold of an object rather than sticking a
                // badge on a picture. Transform only, so the grid never
                // re-lays out around a selection.
                scale: isSelected ? AppMotion.pickScale : 1.0,
                duration: context.motionDuration(AppMotion.durationMicro),
                curve: context.motionCurve(AppMotion.curveSpringPop),
                // Passthrough keeps the grid slot's tight constraints, so the
                // ring can be a sibling of the clipped thumbnail without
                // changing the tile's size.
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusMd,
                        ),
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: Stack(
                        children: [
                          Hero(
                            tag: post.viewId,
                            curve: context.motionCurve(
                              AppMotion.curveSpringSoft,
                            ),
                            flightShuttleBuilder: _thumbnailHeroShuttleBuilder,
                            child: _ThumbnailImage(
                              post: post,
                              blurExplicit: blurExplicit,
                              cacheBaseWidth: cacheBaseWidth,
                            ),
                          ),
                          // Top-left corner: the rating tab, handing its
                          // corner to the selection check below.
                          Positioned(
                            top: 0,
                            left: 0,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: overlayFade,
                                curve: AppMotion.curveEnter,
                                opacity: isSelected ? 0 : 1,
                                child: _RatingTab(
                                  post: post,
                                  scale: overlayScale,
                                ),
                              ),
                            ),
                          ),
                          // Top-right corner: the score, across the tile from
                          // the rating tab.
                          Positioned(
                            top: DesignTokens.spacingXs,
                            right: DesignTokens.spacingXs,
                            child: IgnorePointer(
                              child: _ScorePlacard(
                                post: post,
                                scale: overlayScale,
                              ),
                            ),
                          ),
                          // Bottom: the top tag pinned left when the tile has
                          // room for it, the facts placard pinned right.
                          Positioned(
                            left: DesignTokens.spacingXs,
                            right: DesignTokens.spacingXs,
                            bottom: DesignTokens.spacingXs,
                            child: IgnorePointer(
                              child: _BottomPlacards(
                                post: post,
                                scale: overlayScale,
                                roomy: showBottomOverlays,
                              ),
                            ),
                          ),
                          // Selection check. It takes the same corner inset as
                          // the score it replaces, so the card does not shift
                          // when the selection starts, and it stays mounted so
                          // the two cross-fade instead of cutting.
                          Positioned(
                            top: DesignTokens.spacingXs,
                            left: DesignTokens.spacingXs,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: overlayFade,
                                curve: AppMotion.curveEnter,
                                opacity: isSelected ? 1 : 0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: context.theme.colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  padding: const EdgeInsets.all(
                                    DesignTokens.spacingXs,
                                  ),
                                  child: Icon(
                                    Icons.check,
                                    // A curated palette can have a light primary,
                                    // so the glyph comes from the scheme instead
                                    // of being white.
                                    color: context.theme.colorScheme.onPrimary,
                                    size: DesignTokens.iconInline,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // The ring sits outside the clip: a border painted inside
                    // it would lose half its width to the rounded corner. At
                    // zero opacity it paints nothing, so an unselected tile
                    // carries no border cost.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          duration: overlayFade,
                          curve: AppMotion.curveEnter,
                          opacity: isSelected ? 1 : 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusMd,
                              ),
                              border: Border.all(
                                color: context.theme.colorScheme.primary,
                                width: _kSelectionBorderWidth,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Opens the card's quick-action menu (select, favorite, download, share,
  /// open source) as a floating glass card over the timeline.
  Future<void> _showCardMenu(
    BuildContext context,
    WidgetRef ref,
    Offset? position,
  ) async {
    final (_, post) = postdata;
    final isSelected = ref.read(postSelectionProvider).contains(post.id);
    final isFavorite = ref
        .read(favoritePostStateProvider.notifier)
        .isFavorite(post);
    final shareLink = post.postUrl.isNotEmpty
        ? post.postUrl
        : post.originalFile;
    final sourceLink = _sourceLinkOf(post);
    final canShare = isSafeUrl(shareLink);

    final action = await showPostContextMenu(
      context,
      position: position,
      groups: [
        [
          if (enableSelection)
            PostContextMenuEntry(
              action: PostContextMenuAction.select,
              icon: isSelected
                  ? Icons.check_circle
                  : Icons.check_circle_outline,
              label: isSelected
                  ? context.t.postAction.deselect
                  : context.t.postAction.select,
            ),
          PostContextMenuEntry(
            action: PostContextMenuAction.favorite,
            icon: isFavorite ? Icons.favorite : Icons.favorite_border,
            label: isFavorite
                ? context.t.postAction.unfavorite
                : context.t.postAction.favorite,
          ),
        ],
        [
          PostContextMenuEntry(
            action: PostContextMenuAction.download,
            icon: Icons.download_outlined,
            label: context.t.postAction.download,
          ),
          PostContextMenuEntry(
            action: PostContextMenuAction.share,
            icon: Icons.share_outlined,
            label: context.t.postAction.share,
            enabled: canShare,
          ),
        ],
        [
          PostContextMenuEntry(
            action: PostContextMenuAction.source,
            icon: Icons.link_outlined,
            label: context.t.postAction.openSource,
            enabled: sourceLink != null,
          ),
        ],
      ],
    );

    if (action == null || !context.mounted) return;

    switch (action) {
      case PostContextMenuAction.select:
        ref.read(postSelectionProvider.notifier).toggle(post.id);
      case PostContextMenuAction.favorite:
        final favorites = ref.read(favoritePostStateProvider.notifier);
        if (isFavorite) {
          // The toast is raised before the row leaves the grid: the card's
          // own context goes with it, and the messenger that carries the
          // undo outlives this page anyway.
          showToast(
            context,
            context.t.postAction.unfavorited,
            duration: DesignTokens.durationUndo,
            actionLabel: context.t.undo,
            onAction: () {
              favorites.save(post);
            },
          );
          unawaited(favorites.remove(post));
        } else {
          unawaited(favorites.save(post));
        }
      case PostContextMenuAction.download:
        final started = await DownloaderDialog.show(context, ref, post);
        // A dismissed picker reports null: nothing was asked for, so nothing
        // failed.
        if (started == false && context.mounted) {
          showToast(context, context.t.downloads.failedToStart);
        }
      case PostContextMenuAction.share:
        unawaited(StorageUtil().shareText(shareLink, null));
      case PostContextMenuAction.source:
        if (sourceLink != null) {
          unawaited(
            launchUrlString(sourceLink, mode: LaunchMode.externalApplication),
          );
        }
    }
  }
}

/// The placard: the one shape a fact takes when it is set on the artwork. A
/// pill of dark glass (a solid neutral plate with a lit rim and a soft sheen)
/// rather than a gradient across the tile, because a plate is the only backing
/// that keeps a small label above 4.5:1 over the brightest page a booru serves.
/// The glass is drawn, not blurred: a backdrop filter per label would cost the
/// grid its scroll.
class _Placard extends StatelessWidget {
  const _Placard({required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final chrome = AppMediaChrome.of(context);
    const radius = BorderRadius.all(Radius.circular(DesignTokens.radiusFull));
    return CustomPaint(
      foregroundPainter: MediaGlassRim(
        borderRadius: radius,
        rim: chrome.glassRim,
        rimLow: chrome.glassRimLow,
        sheen: chrome.glassSheen,
        strokeWidth: scale,
      ),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 7 * scale,
          vertical: 2 * scale,
        ),
        decoration: BoxDecoration(color: chrome.plate, borderRadius: radius),
        child: DefaultTextStyle.merge(
          style: _overlayLabelStyle(
            context,
            scale,
          ).copyWith(color: chrome.foreground, fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          child: IconTheme.merge(
            data: IconThemeData(size: 12 * scale, color: chrome.foreground),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Top-left corner: the rating as a tab in the rating's own colour, set flush
/// into the tile's corner so it reads as part of the print rather than a
/// sticker on it. Every rated post carries one, so the corner is never blank;
/// an unrated post has none.
class _RatingTab extends StatelessWidget {
  const _RatingTab({required this.post, required this.scale});

  final Post post;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final badge = ratingBadgeOf(post.rating, context.colorScheme);
    if (badge == null) return const SizedBox.shrink();

    return Container(
      constraints: BoxConstraints(minWidth: 20 * scale),
      padding: EdgeInsets.symmetric(horizontal: 6 * scale, vertical: 2 * scale),
      decoration: BoxDecoration(
        color: badge.color,
        borderRadius: const BorderRadius.only(
          bottomRight: Radius.circular(DesignTokens.radiusMd),
        ),
      ),
      child: Text(
        badge.label,
        semanticsLabel: post.rating.describe(context),
        textAlign: TextAlign.center,
        textScaler: TextScaler.noScaling,
        style: _overlayLabelStyle(
          context,
          scale,
        ).copyWith(color: badge.onColor, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Top-right corner: the score on a placard of its own. A board that reports
/// no score leaves the corner empty rather than showing a zero, and the file
/// facts below never move to fill it.
class _ScorePlacard extends StatelessWidget {
  const _ScorePlacard({required this.post, required this.scale});

  final Post post;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (post.score == 0) return const SizedBox.shrink();
    return _Placard(
      scale: scale,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded),
          SizedBox(width: 2 * scale),
          Text(
            compactCount(post.score),
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom edge: the top tag pinned left and the file's facts pinned right,
/// measured together so each is shown whole or not at all: a "fushi…" or a
/// "1280×…" tells nothing. The format always stays; when the row runs short
/// the size goes first, being asked about last, and then the tag.
class _BottomPlacards extends StatelessWidget {
  const _BottomPlacards({
    required this.post,
    required this.scale,
    required this.roomy,
  });

  final Post post;
  final double scale;

  /// Whether the tile is large enough to offer the tag and the size at all.
  final bool roomy;

  static const _separator = ' · ';

  @override
  Widget build(BuildContext context) {
    final ext = post.originalFile.fileExt.toUpperCase();
    final format = ext.isEmpty ? null : ext;
    final content = post.originalFile.asContent();
    final moves = format != null && (content.isVideo || content.isGif);
    final tag = roomy ? _topTagOf(post) : null;
    final size = roomy && post.width > 0 && post.height > 0
        ? '${post.width}×${post.height}'
        : null;
    final style = _overlayLabelStyle(context, scale).copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        double textWidth(String text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: TextScaler.noScaling,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }

        // A placard is its label plus 7 dp of padding a side; the play glyph
        // and its gap add 14 dp more.
        final padding = 14 * scale;
        final gap = DesignTokens.spacingXs * scale;
        double factsWidth(bool withSize) {
          final shown = [?format, if (withSize) ?size];
          if (shown.isEmpty) return 0;
          return textWidth(shown.join(_separator)) +
              (moves ? 14 * scale : 0) +
              padding;
        }

        final tagWidth = tag == null ? 0.0 : textWidth(tag) + padding;
        bool fits(bool withTag, bool withSize) {
          final facts = factsWidth(withSize);
          final both = withTag && facts > 0;
          final needed =
              (withTag ? tagWidth : 0) + facts + (both ? gap : 0) + 1;
          return needed <= constraints.maxWidth;
        }

        final hasTag = tag != null;
        final hasSize = size != null;
        final (showTag, showSize) = switch (null) {
          _ when fits(hasTag, hasSize) => (hasTag, hasSize),
          _ when hasTag && fits(true, false) => (true, false),
          _ when hasSize && fits(false, true) => (false, true),
          _ => (false, false),
        };
        if (!showTag && format == null && !showSize) {
          return const SizedBox.shrink();
        }

        final gapBox = SizedBox(width: 2 * scale);
        final facts = <List<Widget>>[
          if (format != null)
            [
              if (moves) ...[const Icon(Icons.play_arrow_rounded), gapBox],
              Flexible(child: Text(format, textScaler: TextScaler.noScaling)),
            ],
          if (showSize) [Text(size!, textScaler: TextScaler.noScaling)],
        ];

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showTag)
              _Placard(
                scale: scale,
                child: Text(tag!, textScaler: TextScaler.noScaling),
              ),
            if (facts.isNotEmpty)
              // The facts take every pixel the tag leaves, so the format,
              // the one label that is ever cut, only shrinks on a tile too
              // narrow for it alone.
              Expanded(
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: _Placard(
                    scale: scale,
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, fact) in facts.indexed) ...[
                            if (i > 0)
                              const Text(
                                _separator,
                                textScaler: TextScaler.noScaling,
                              ),
                            ...fact,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThumbnailImage extends ConsumerWidget {
  const _ThumbnailImage({
    required this.post,
    this.blurExplicit = false,
    required this.cacheBaseWidth,
  });

  final Post post;
  final bool blurExplicit;
  final int cacheBaseWidth;

  /// The ratio [post] is drawn at: a tall post is clamped to 1:2.
  static double renderedRatioOf(Post post) => math.max(post.aspectRatio, 0.5);

  /// The height of [post]'s tile at [width], as the grid places it before the
  /// tile is built.
  static double extentOf(Post post, double width) =>
      math.max(DesignTokens.controlHeightMin, width / renderedRatioOf(post));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cacheWidth = cacheBaseWidth;
    // Tall posts are drawn clamped to 0.5, so the decode follows the rendered
    // box rather than the source ratio; otherwise a 1:10 strip decodes ten
    // times the pixels it can show.
    final renderedRatio = renderedRatioOf(post);
    final cacheHeight = (cacheWidth / renderedRatio).round();

    // Reuse the pre-computed blur filter; allocating a new ImageFilter per
    // paint forced the engine to thrash the rasterizer cache.
    final shouldBlur = blurExplicit && post.rating.isExplicit;

    final url = post.aspectRatio < 0.26 && post.sampleFile.asContent().isPhoto
        ? post.sampleFile
        : post.previewFile;

    final headers = ref.watch(
      postHeadersFactoryProvider(postHeadersKeyOf(post, mediaUrl: url)),
    );

    // A panoramic post in a narrow column would render as a strip too short
    // to tap: the floor keeps the card a usable target, and the cover fit
    // crops the sides instead of shrinking the row.
    final image = ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: DesignTokens.controlHeightMin,
      ),
      child: AspectRatio(
        aspectRatio: renderedRatio,
        child: CachedNetworkImage(
          key: ValueKey('thumb_${url}_${postHeadersSignature(headers)}'),
          imageUrl: url,
          httpHeaders: headers,
          fit: BoxFit.cover,
          // The decode is sized here, from the bytes as served. No disk size
          // is asked for: a sized disk read makes the cache manager decode the
          // file at full size, decode it again resized, encode that copy to
          // PNG on the raster thread and store it beside the original, so
          // every new thumbnail costs three decodes and an encode for the
          // same pixels this decode produces from the original.
          memCacheWidth: cacheWidth,
          memCacheHeight: cacheHeight,
          fadeInDuration: context.motionFadeDuration(AppMotion.durationMicro),
          placeholder: (context, _) => const _Placeholder(),
          errorBuilder: (context, _, __) => const _Placeholder(isFailed: true),
          // A cache hit still shows the placeholder while the bytes decode.
          disablePlaceholderOnCacheHit: false,
          minimumGifFrameDuration: kCodecGifFrameDuration,
          imageBuilder: shouldBlur
              ? (context, provider) => ImageFiltered(
                  imageFilter: _kExplicitBlur,
                  child: Image(
                    image: provider,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                )
              : null,
        ),
      ),
    );

    return image;
  }
}

/// The timeline at the shape it is about to take, drawn as shimmering tiles.
///
/// The first page of a search shows this instead of a spinner: the grid is the
/// answer the reader is waiting for, so the empty screen is filled with its
/// outline rather than a progress circle floating in the middle of nothing.
/// Given a bounded height it fills it, so the outline reaches the search bar
/// instead of stopping halfway down the screen.
class TimelineSkeleton extends ConsumerWidget {
  const TimelineSkeleton({super.key, this.rows = 3});

  /// How many tile heights of skeleton to draw when the height is unbounded.
  final int rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grid = ref.watch(uiSettingStateProvider.select((ui) => ui.grid));
    final scheme = context.colorScheme;
    // A faint step of the page's own foreground over the page: quiet on every
    // palette, Midnight's black included, where a block tone would read as a
    // wall of slabs.
    final base = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.06),
      scheme.surface,
    );
    final highlight = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.12),
      scheme.surface,
    );
    const ratios = [0.72, 1.0, 1.35, 0.85, 1.15, 0.95];
    const inset = DesignTokens.spacingMd;
    const gutter = DesignTokens.spacingSm;

    return LayoutBuilder(
      builder: (context, constraints) {
        // The same width the real grid is given (the page insets are applied
        // here, on the inside), so the placeholder columns, gutters and tile
        // widths line up with the posts that replace them instead of shifting
        // the whole first screen on load.
        final width = constraints.maxWidth - inset * 2;
        final columns = ((width / 200).round() + grid).clamp(1, 100).toInt();
        final tileWidth = (width - gutter * (columns - 1)) / columns;
        // Enough tiles that the shortest column still runs past the bottom
        // edge; the grid is clipped there rather than ending in mid-air.
        final perColumn = constraints.hasBoundedHeight
            ? (constraints.maxHeight / (tileWidth / 1.35 + gutter)).ceil() + 1
            : rows;

        // One sweep across the whole grid rather than one per tile, so the
        // light travels over the page the way it would over a single surface.
        return ClipRect(
          child: Shimmer.fromColors(
            baseColor: base,
            highlightColor: highlight,
            period: AppMotion.durationShimmer,
            enabled: !context.reducedMotion,
            child: MasonryGridView.count(
              crossAxisCount: columns,
              mainAxisSpacing: gutter,
              crossAxisSpacing: gutter,
              padding: const EdgeInsets.all(inset),
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: !constraints.hasBoundedHeight,
              itemCount: columns * perColumn,
              itemBuilder: (context, index) => AspectRatio(
                aspectRatio: ratios[index % ratios.length],
                // The tile only gives the sweep its shape, so it paints the
                // sweep's own base tone: with reduced motion the sweep is off
                // and this is what stays on screen.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Moves [color] along its saturation and lightness axes, clamping both to
/// the 0..1 range HSLColor expects.
Color _shiftHsl(Color color, {double saturation = 0, double lightness = 0}) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withSaturation((hsl.saturation + saturation).clamp(0.0, 1.0))
      .withLightness((hsl.lightness + lightness).clamp(0.0, 1.0))
      .toColor();
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.isFailed = false});

  final bool isFailed;

  @override
  Widget build(BuildContext context) {
    if (isFailed) {
      return const Material(child: Icon(Icons.broken_image_outlined));
    }

    final surface = context.colorScheme.surface;
    final baseColor = context.isLightThemed
        ? _shiftHsl(surface, saturation: -0.5, lightness: -0.02)
        : surface;
    final highlightColor = context.isLightThemed
        ? _shiftHsl(surface, saturation: -0.5, lightness: 0.02)
        : _shiftHsl(surface, lightness: 0.05);

    return PlaceholderSweep(
      gradient: LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[
          baseColor,
          baseColor,
          highlightColor,
          baseColor,
          baseColor,
        ],
        stops: const <double>[0.0, 0.35, 0.5, 0.65, 1.0],
      ),
      period: AppMotion.durationShimmer,
      // A shimmer is looping decorative motion; under reduced motion the
      // placeholder keeps its tint and stops sweeping, which leaves the
      // sweep parked at its start, where the tile shows only the base tone.
      enabled: !context.reducedMotion,
    );
  }
}

/// A left-to-right highlight sweep across an opaque tile, painted straight
/// onto the canvas.
///
/// It draws the same pixels as a `Shimmer` masking an opaque box of the
/// gradient's base tone: masked with `srcIn` over an opaque child, the result
/// is the gradient itself. Painting the gradient directly skips the shader
/// mask, which costs every loading tile an offscreen layer per frame, and the
/// per-tick rebuild: the controller drives the paint alone.
@visibleForTesting
class PlaceholderSweep extends StatefulWidget {
  const PlaceholderSweep({
    super.key,
    required this.gradient,
    required this.period,
    this.enabled = true,
  });

  final Gradient gradient;
  final Duration period;
  final bool enabled;

  @override
  State<PlaceholderSweep> createState() => _PlaceholderSweepState();
}

class _PlaceholderSweepState extends State<PlaceholderSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void initState() {
    super.initState();
    if (widget.enabled) unawaited(_controller.repeat());
  }

  @override
  void didUpdateWidget(PlaceholderSweep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.period != oldWidget.period) {
      _controller.duration = widget.period;
    }
    if (!widget.enabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SweepPainter(_controller, widget.gradient),
      child: const SizedBox.expand(),
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.progress, this.gradient) : super(repaint: progress);

  final Animation<double> progress;
  final Gradient gradient;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    // The highlight band spans three tile widths and slides one tile width
    // either side of centre over a period.
    final dx = -width + 2 * width * progress.value;
    final band = Rect.fromLTWH(dx - width, 0, 3 * width, size.height);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = gradient.createShader(band),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.gradient != gradient;
  }
}
