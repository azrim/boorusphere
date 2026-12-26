import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';

class ExpandableGroupListView<T, E> extends StatefulWidget {
  const ExpandableGroupListView({
    super.key,
    required this.items,
    required this.groupedBy,
    required this.groupTitle,
    required this.itemBuilder,
    this.expanded = true,
    this.ungroup = false,
  });

  final List<T> items;
  final E Function(T entry) groupedBy;
  final Widget Function(E key) groupTitle;
  final Widget Function(T entry) itemBuilder;
  final bool ungroup;
  final bool expanded;

  @override
  State<ExpandableGroupListView<T, E>> createState() => _GroupListState<T, E>();
}

class _GroupListState<T, E> extends State<ExpandableGroupListView<T, E>> {
  final _expanded = <E, bool>{};

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.only(bottom: DesignTokens.controlHeightMin);
    final items = widget.items;
    if (widget.ungroup) {
      return ListView.builder(
        padding: padding,
        itemCount: items.length,
        itemBuilder: (_, index) =>
            widget.itemBuilder(items[items.length - index - 1]),
      );
    }
    final groups = groupBy(items, widget.groupedBy);
    return CustomScrollView(
      slivers: [
        for (final key in groups.keys.toList().reversed)
          _group(key, groups[key]!),
        const SliverPadding(padding: padding),
      ],
    );
  }

  Widget _group(E key, List<T> entries) {
    final open = _expanded[key] ?? widget.expanded;
    return SliverList.builder(
      key: ValueKey(key),
      itemCount: open ? entries.length + 1 : 1,
      itemBuilder: (context, index) {
        if (index > 0) return widget.itemBuilder(entries[index - 1]);
        return Semantics(
          expanded: open,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: DesignTokens.spacingCardInset,
            ),
            title: widget.groupTitle(key),
            trailing: AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: context.motionDuration(AppMotion.durationMicro),
              curve: AppMotion.curveEnter,
              child: const Icon(Icons.expand_more),
            ),
            onTap: () => setState(() => _expanded[key] = !open),
          ),
        );
      },
    );
  }
}
