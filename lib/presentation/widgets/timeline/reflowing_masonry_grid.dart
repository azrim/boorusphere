import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

/// A [SliverMasonryGrid] that survives a change in its column count.
///
/// The masonry layout keeps the children it already built along with the
/// column each one was placed in, and reads those columns back on the next
/// pass. When the count drops (four columns to two) a kept child can still
/// name column three, the lookup falls outside the new column list, and the
/// layout throws: a release build then paints nothing but the stale extent,
/// a blank grid under its own scrollbar. This grid re-places the kept
/// children into the new columns before the masonry pass reads them.
class ReflowingSliverMasonryGrid extends SliverMasonryGrid {
  const ReflowingSliverMasonryGrid({
    super.key,
    required super.delegate,
    required super.gridDelegate,
    super.mainAxisSpacing,
    super.crossAxisSpacing,
  });

  @override
  RenderSliverMasonryGrid createRenderObject(BuildContext context) {
    final element = context as SliverMultiBoxAdaptorElement;
    return RenderReflowingSliverMasonryGrid(
      childManager: element,
      gridDelegate: gridDelegate,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
    );
  }
}

/// The render object behind [ReflowingSliverMasonryGrid].
class RenderReflowingSliverMasonryGrid extends RenderSliverMasonryGrid {
  RenderReflowingSliverMasonryGrid({
    required super.childManager,
    required super.gridDelegate,
    required super.mainAxisSpacing,
    required super.crossAxisSpacing,
  });

  int? _columns;

  @override
  void performLayout() {
    final columns = gridDelegate.getCrossAxisCount(
      constraints,
      crossAxisSpacing,
    );
    final previous = _columns;
    _columns = columns;
    final first = firstChild;
    if (previous != null && previous != columns && first != null) {
      if (indexOf(first) == 0) {
        _reflowKeptChildren(columns);
      } else if (_rebuildToAnchor(columns)) {
        return;
      }
    }
    super.performLayout();
  }

  /// Further down the list the kept run does not start at the first item, so
  /// where the new columns put it is unknown until every item before it is
  /// placed. Builds the items from the first one to the first visible one at
  /// the new count, then shifts the scroll so that item keeps its place on
  /// screen. Returns whether a scroll correction was asked for, in which case
  /// the viewport lays this sliver out again.
  bool _rebuildToAnchor(int columns) {
    final scrollOffset = constraints.scrollOffset;
    var anchor = firstChild!;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      anchor = child;
      final offset = childScrollOffset(child);
      if (offset != null && offset + paintExtentOf(child) > scrollOffset) {
        break;
      }
    }
    final anchorIndex = indexOf(anchor);
    // How far the anchor sat from the top of the view, kept within the
    // anchor's own height above and the view below: when no kept item
    // reached the view (the grid scrolled past), the last one lands on
    // screen instead of the scroll running beyond the reflowed grid.
    final anchorShift =
        ((childScrollOffset(anchor) ?? scrollOffset) - scrollOffset).clamp(
          -paintExtentOf(anchor),
          constraints.remainingPaintExtent,
        );

    childManager.didStartLayout();
    collectGarbage(0, childCount);
    if (!addInitialChild()) {
      childManager.didFinishLayout();
      return false;
    }
    final stride = (constraints.crossAxisExtent + crossAxisSpacing) / columns;
    final childConstraints = constraints.asBoxConstraints(
      crossAxisExtent: stride - crossAxisSpacing,
    );
    final ends = List<double>.filled(columns, 0);
    var anchorOffset = 0.0;
    RenderBox child = firstChild!
      ..layout(childConstraints, parentUsesSize: true);
    anchorOffset = _place(child, ends);
    while (indexOf(child) < anchorIndex) {
      final next = insertAndLayoutChild(
        childConstraints,
        after: child,
        parentUsesSize: true,
      );
      if (next == null) break;
      child = next;
      anchorOffset = _place(child, ends);
    }
    var target = math.max(0.0, anchorOffset - anchorShift);

    // Near the end the reflowed grid can be too short to hold the anchor at
    // its old place: the items after it are placed until the view is full,
    // and if they run out first the grid's end is set at the bottom of the
    // view rather than leaving the scroll past it.
    final view = constraints.remainingPaintExtent;
    while (ends.reduce(math.min) < target + view) {
      final next = insertAndLayoutChild(
        childConstraints,
        after: child,
        parentUsesSize: true,
      );
      if (next == null) {
        final end = ends.reduce(math.max) - mainAxisSpacing;
        target = math.max(0.0, math.min(target, end - view));
        break;
      }
      child = next;
      _place(child, ends);
    }
    childManager.didFinishLayout();

    final correction = target - scrollOffset;
    if (correction.abs() < 1e-10) return false;
    geometry = SliverGeometry(scrollOffsetCorrection: correction);
    return true;
  }

  /// Places a laid-out child in the shortest column, the same rule the
  /// masonry pass follows, and returns the offset it was given.
  double _place(RenderBox child, List<double> ends) {
    var column = 0;
    for (var i = 1; i < ends.length; i++) {
      if (ends[i] < ends[column]) column = i;
    }
    final offset = ends[column];
    final parentData = child.parentData! as SliverMasonryGridParentData;
    parentData
      ..layoutOffset = offset
      ..crossAxisIndex = column
      ..lastMainAxisExtent = paintExtentOf(child);
    ends[column] += paintExtentOf(child) + mainAxisSpacing;
    return offset;
  }

  /// Lays the kept children out at the new column width and places each in
  /// the shortest column, the same rule the masonry pass follows, so the
  /// pass finds every column filled from the top.
  void _reflowKeptChildren(int columns) {
    final stride = (constraints.crossAxisExtent + crossAxisSpacing) / columns;
    final childConstraints = constraints.asBoxConstraints(
      crossAxisExtent: stride - crossAxisSpacing,
    );
    final ends = List<double>.filled(columns, 0);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(childConstraints, parentUsesSize: true);
      _place(child, ends);
    }
  }
}
