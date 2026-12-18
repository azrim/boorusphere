import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/download/downloader.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/download_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/screens/downloads/download_entry_view.dart';
import 'package:boorusphere/presentation/screens/downloads/download_filter.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/confirm_destructive.dart';
import 'package:boorusphere/presentation/widgets/empty_state.dart';
import 'package:boorusphere/presentation/widgets/expandable_group_list_view.dart';
import 'package:boorusphere/presentation/widgets/section_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Statuses of every tracked download as one comparable value. A percent tick
/// leaves it unchanged, so a page watching it is not rebuilt per tick. Entries
/// are sorted because a status update moves its row to the end of the list.
String _statusSignature(List<DownloadProgress> progresses) {
  final statuses = progresses.map((it) => '${it.id}:${it.status.name}').toList()
    ..sort();
  return statuses.join(';');
}

@RoutePage()
class DownloadsPage extends HookConsumerWidget {
  const DownloadsPage({super.key, this.session});
  final SearchSession? session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedServerId = ref.read(
      serverSettingStateProvider.select((it) => it.lastActiveId),
    );
    final session = this.session ?? SearchSession(serverId: savedServerId);
    final servers = ref.watch(serverStateProvider);
    final downloadEntries = ref
        .watch(downloadEntryStateProvider)
        .whereNotReserved()
        .toList();
    // Percent ticks arrive several times a second per running download, and
    // only a status change can move an entry in or out of the active filter.
    // Keying the rebuild on the statuses keeps the list still while a file
    // downloads; the values are then read fresh for the filter itself.
    ref.watch(downloadProgressStateProvider.select(_statusSignature));
    final downloadProgressState = ref.read(downloadProgressStateProvider);
    final groupByServer = ref.watch(
      downloadSettingStateProvider.select((it) => it.groupByServer),
    );
    final filter = useState(DownloadFilter.none);
    List<DownloadEntry> filteredEntries = downloadEntries;
    if (filter.value != DownloadFilter.none) {
      filteredEntries = downloadEntries
          .where(
            (it) =>
                downloadProgressState.getById(it.id).status ==
                filter.value.toStatus(),
          )
          .toList();
    }
    final failedEntries = downloadEntries
        .where((it) => downloadProgressState.getById(it.id).status.isFailed)
        .toList();

    return ProviderScope(
      overrides: [searchSessionProvider.overrideWith((ref) => session)],
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t.downloads.title),
          actions: [
            if (downloadEntries.isNotEmpty)
              PopupMenuButton(
                tooltip: MaterialLocalizations.of(context).showMenuTooltip,
                onSelected: (value) async {
                  switch (value) {
                    case 'retry-all-failed':
                      final retried = await ref
                          .read(downloaderProvider)
                          .retryAllFailed();
                      if (!context.mounted) return;
                      if (retried > 0) {
                        showToast(
                          context,
                          context.t.downloads.retrying(count: retried),
                        );
                      }
                      break;
                    case 'clear-all':
                      final confirmed = await showClearDialog(context);
                      if (confirmed) {
                        await ref
                            .read(downloadEntryStateProvider.notifier)
                            .clear();
                      }
                      break;
                    case 'group-by-server':
                      await ref
                          .read(downloadSettingStateProvider.notifier)
                          .setGroupByServer(!groupByServer);
                      break;
                    default:
                      break;
                  }
                },
                itemBuilder: (context) {
                  return [
                    if (failedEntries.isNotEmpty)
                      PopupMenuItem(
                        value: 'retry-all-failed',
                        child: Text(context.t.downloads.retryAllFailed),
                      ),
                    PopupMenuItem(
                      value: 'clear-all',
                      child: Text(context.t.downloads.clearAll),
                    ),
                  ];
                },
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // The status filters and the grouping toggle are chips on the
              // page, not items behind the overflow: the state and the way
              // to change it sit on the same row.
              if (downloadEntries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DesignTokens.spacingMd,
                    DesignTokens.spacingSm,
                    DesignTokens.spacingMd,
                    0,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final option in DownloadFilter.values)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: DesignTokens.spacingXs,
                            ),
                            child: FilterChip(
                              label: Text(option.describe(context)),
                              selected: filter.value == option,
                              onSelected: (_) => filter.value = option,
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(
                            left: DesignTokens.spacingSm,
                          ),
                          child: FilterChip(
                            label: Text(
                              groupByServer
                                  ? context.t.downloads.ungroup
                                  : context.t.downloads.groupByServer,
                            ),
                            selected: groupByServer,
                            onSelected: (_) => unawaited(
                              ref
                                  .read(downloadSettingStateProvider.notifier)
                                  .setGroupByServer(!groupByServer),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: filteredEntries.isEmpty
                    ? EmptyState(
                        icon: Icon(
                          downloadEntries.isEmpty
                              ? Icons.cloud_download
                              : Icons.filter_list_off,
                        ),
                        title: downloadEntries.isEmpty
                            ? context.t.downloads.placeholder
                            : context.t.downloads.noMatch,
                        body: downloadEntries.isEmpty
                            ? context.t.downloadsHint
                            : null,
                        // The filter header above is the way out of a no-match
                        // list; an empty library needs a way back to the feed.
                        action: downloadEntries.isEmpty
                            ? FilledButton(
                                onPressed: () => context.navigator.maybePop(),
                                child: Text(context.t.browseFeed),
                              )
                            : null,
                      )
                    : ExpandableGroupListView<DownloadEntry, String>(
                        items: filteredEntries,
                        groupedBy: (item) => item.post.serverId,
                        groupTitle: (id) {
                          final server = servers.getById(id);
                          return SectionLabel(
                            server == Server.empty ? id : server.name,
                          );
                        },
                        itemBuilder: (item) => DownloadEntryView(
                          entry: item,
                          groupByServer: groupByServer,
                        ),
                        ungroup: !groupByServer,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> showClearDialog(BuildContext context) {
    return confirmDestructive(
      context,
      icon: Icons.delete_forever,
      title: context.t.downloads.clearAll,
      message: context.t.downloads.clearAllWarning,
      confirmLabel: context.t.clear,
    );
  }
}
