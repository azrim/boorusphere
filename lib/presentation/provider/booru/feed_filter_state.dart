import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'feed_filter_state.g.dart';

/// A post identity that stays unique across servers: a booru post id only
/// means something together with the booru that assigned it.
typedef FeedPostKey = ({String serverId, int id});

FeedPostKey feedPostKeyOf(Post post) {
  return (serverId: post.serverId, id: post.id);
}

/// Posts the local feed filters remove from the timeline.
///
/// Kept as one derived set so the fetch-time skip and the live filter on the
/// already loaded page cannot disagree. Favorites and download records are read
/// from their kept providers; a download only counts once its task finished, so
/// a failed or partial file does not take a post out of the feed.
@Riverpod(keepAlive: true)
class HiddenFeedPostKeys extends _$HiddenFeedPostKeys {
  @override
  bool updateShouldNotify(Set<FeedPostKey> previous, Set<FeedPostKey> next) =>
      !setEquals(previous, next);

  @override
  Set<FeedPostKey> build() {
    final hideFavorited = ref.watch(
      contentSettingStateProvider.select((it) => it.hideFavorited),
    );
    final hideDownloaded = ref.watch(
      contentSettingStateProvider.select((it) => it.hideDownloaded),
    );
    if (!hideFavorited && !hideDownloaded) return const <FeedPostKey>{};

    final keys = <FeedPostKey>{};
    if (hideFavorited) {
      for (final post in ref.watch(favoritePostStateProvider)) {
        keys.add(feedPostKeyOf(post));
      }
    }
    if (hideDownloaded) {
      final entries = ref.watch(downloadEntryStateProvider);
      final statuses = ref.watch(downloadStatusesProvider);
      for (final entry in entries) {
        if (statuses[entry.id]?.isDownloaded ?? false) {
          keys.add(feedPostKeyOf(entry.post));
        }
      }
    }
    return keys;
  }
}
