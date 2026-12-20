import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/provider.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_scanner.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/routes/home_navigation.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/theme/app_actions.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/app_surfaces.dart';
import 'package:boorusphere/presentation/theme/app_typography.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/block_checkbox_tile.dart';
import 'package:boorusphere/presentation/widgets/field_decoration.dart';
import 'package:boorusphere/presentation/widgets/section_label.dart';
import 'package:boorusphere/presentation/widgets/section_surface.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// How a new server is configured: let [BooruScanner] detect the engine from
/// the homepage, or pick a [BooruEngine] manually.
enum _AddMode { scan, manual }

/// Represents a booru engine type that users can select
///
/// An engine is a dialect, so the list carries no credentials page: the address
/// that hands out an API key belongs to the site, not to the dialect. The named
/// presets in `assets/servers.json` carry it, and a server added from here does
/// not, rather than pointing at some other site's account page.
class BooruEngine {
  const BooruEngine({
    required this.name,
    required this.searchParserId,
    required this.suggestionParserId,
    required this.searchQuery,
    required this.suggestionQuery,
    required this.postUrl,
  });

  final String name;
  final String searchParserId;
  final String suggestionParserId;
  final String searchQuery;
  final String suggestionQuery;
  final String postUrl;
}

/// Normalizes user-entered server addresses by trimming whitespace, collapsing
/// duplicate scheme prefixes, prepending `https://` for bare hosts, and
/// stripping trailing slashes.
String normalizeServerAddress(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';

  final duplicateScheme = RegExp(
    r'^https?://(?=https?://)',
    caseSensitive: false,
  );
  while (duplicateScheme.hasMatch(value)) {
    value = value.replaceFirst(duplicateScheme, '');
  }

  if (!value.contains('://')) {
    value = 'https://$value';
  }

  while (value.endsWith('/') && !value.endsWith('://')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// Whether [host] refers to a loopback or private-network address.
bool isPrivateServerHost(String host) {
  final normalized = host.toLowerCase();
  if (normalized == '::1' || normalized == 'localhost') return true;
  final addr = normalized.replaceAll(RegExp(r'[\[\]]'), '');
  final parts = addr.split('.');
  if (parts.length != 4) return false;
  final first = int.tryParse(parts[0]);
  final second = int.tryParse(parts[1]);
  if (first == null || second == null) return false;
  if (first == 10 || first == 127 || first == 0) return true;
  if (first == 172 && second >= 16 && second <= 31) return true;
  if (first == 192 && second == 168) return true;
  return false;
}

/// Validates a server homepage or API address, accepting bare hosts.
String? validateServerAddress(BuildContext context, String? value) {
  final normalized = normalizeServerAddress(value ?? '');
  if (normalized.isEmpty || normalized.contains(RegExp(r'\s'))) {
    return context.t.servers.addrError;
  }
  final uri = Uri.tryParse(normalized);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return context.t.servers.addrError;
  }
  if (isPrivateServerHost(uri.host)) {
    return context.t.servers.addrLocal;
  }
  if (!uri.host.contains('.')) {
    return context.t.servers.addrError;
  }
  return null;
}

String _describeParser(String parserId, BuildContext context) {
  if (parserId.isEmpty) return context.t.auto;
  for (final engine in booruEngines) {
    if (engine.searchParserId == parserId ||
        engine.suggestionParserId == parserId) {
      return engine.name;
    }
  }
  return parserId.replaceFirst(RegExp(r'\.(json|xml|autocomplete)$'), '');
}

/// The engine a scanned site speaks, named the way the Manual list names it.
///
/// The query the site answered is its dialect; the parser that read the answer
/// can be another engine's (a Gelbooru board answering in a shape the Moebooru
/// reader parses), so naming the reader would call the site something it is
/// not. Engines that share a query are told apart by their reader.
String _describeScannedEngine(Server server, BuildContext context) {
  final speaking = booruEngines.where(
    (it) => it.searchQuery == server.searchUrl,
  );
  final engine =
      speaking.firstWhereOrNull(
        (it) => it.searchParserId == server.searchParserId,
      ) ??
      speaking.firstOrNull;
  return engine?.name ?? _describeParser(server.searchParserId, context);
}

String _scanFailureMessage(ScanFailureReason reason, BuildContext context) {
  return switch (reason) {
    ScanFailureReason.cloudflareChallenge =>
      context.t.servers.scanFailedChallenge,
    ScanFailureReason.authRequired => context.t.servers.scanFailedAuth,
    ScanFailureReason.unreachable => context.t.servers.scanFailedUnreachable,
    ScanFailureReason.none ||
    ScanFailureReason.noEngine => context.t.servers.scanFailed,
  };
}

/// Available booru engine types
const booruEngines = <BooruEngine>[
  BooruEngine(
    name: 'Danbooru',
    searchParserId: 'Danbooru.json',
    suggestionParserId: 'Danbooru.json',
    searchQuery: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
    suggestionQuery:
        'autocomplete.json?search[query]={tag-part}&search[type]=tag_query'
        '&limit={post-limit}',
    postUrl: 'posts/{post-id}',
  ),

  /// One name, two dialects: the site itself answers `dapi` as a JSON envelope
  /// and has a completion endpoint built for the tag box, while the boards still
  /// running the revision before it answer the same calls as XML — and answer
  /// `autocomplete2` with an HTML page. Picking the wrong row there means a tag
  /// box that never fills on a server whose posts read fine, so the list says
  /// which revision each entry serves.
  BooruEngine(
    name: 'Gelbooru (0.2)',
    searchParserId: 'Gelbooru.json',
    suggestionParserId: 'Gelbooru.autocomplete',
    searchQuery:
        'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}&json=1',
    suggestionQuery:
        'index.php?page=autocomplete2&term={tag-part}&type=tag_query&limit={post-limit}',
    postUrl: 'index.php?page=post&s=view&id={post-id}',
  ),
  BooruEngine(
    name: 'Gelbooru (0.1.x)',
    // The boards of the older revision — the booru.org family, which this app's
    // own Safebooru entry belongs to — answer the same `dapi` calls with the
    // attributes on the entry element rather than inside it, and `Safebooru.xml`
    // is the reader written for that spelling. `json=1` there returns a bare
    // array with no `post` envelope, so the 0.2 reader claims nothing.
    searchParserId: 'Safebooru.xml',
    // They do answer the XML tag endpoint, but it sorts its whole tag table for
    // every keystroke; `autocomplete.php` is on the same host, built for the
    // fragment being typed, and is the shape the generic reader takes.
    suggestionParserId: 'Autocomplete.json',
    searchQuery:
        'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}',
    suggestionQuery: 'autocomplete.php?q={tag-part}',
    postUrl: 'index.php?page=post&s=view&id={post-id}',
  ),
  BooruEngine(
    name: 'Moebooru',
    searchParserId: 'Moebooru.json',
    suggestionParserId: 'Moebooru.json',
    searchQuery: 'post.json?tags={tags}&page={page-num}&limit={post-limit}',
    suggestionQuery:
        'tag.json?name=*{tag-part}*&order=count&limit={post-limit}',
    postUrl: 'post/show/{post-id}',
  ),
  BooruEngine(
    name: 'E621',
    searchParserId: 'E621.json',
    suggestionParserId: 'E621.json',
    searchQuery: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
    suggestionQuery: 'tags/autocomplete.json?search[name_matches]={tag-part}',
    postUrl: 'posts/{post-id}',
  ),
  BooruEngine(
    name: 'Shimmie',
    searchParserId: 'Shimmie.xml',
    suggestionParserId: 'Shimmie.xml',
    searchQuery:
        'api/danbooru/find_posts?tags={tags}&limit={post-limit}&page={page-num}',
    suggestionQuery: 'api/internal/autocomplete?s={tag-part}',
    postUrl: 'post/view/{post-id}',
  ),
  BooruEngine(
    name: 'Szurubooru',
    searchParserId: 'Szurubooru.json',
    suggestionParserId: 'Szurubooru.json',
    searchQuery:
        'api/posts?offset={post-offset}&limit={post-limit}&query={tags}',
    suggestionQuery: 'api/tags?offset=0&limit={post-limit}&query={tag-part}*',
    postUrl: 'post/{post-id}',
  ),

  /// The boards a user types here are Derpibooru and Ponybooru, and the
  /// software they run is called Philomena. `BooruOnRails` is what this app
  /// first called it, from the shape of the URL rather than the name of
  /// anything: the id a saved server carries is still that one, because rows
  /// already in the box point at it, while the label being chosen is what the
  /// reader can check against the site they came to add.
  BooruEngine(
    name: 'Philomena',
    searchParserId: 'BooruOnRails.json',
    suggestionParserId: 'BooruOnRails.json',
    searchQuery:
        'api/v1/json/search/images?q={tags}&page={page-num}&per_page={post-limit}',
    suggestionQuery: 'api/v1/json/search/tags?q=*{tag-part}*',
    postUrl: 'images/{post-id}',
  ),
];

@RoutePage()
class ServerAddPage extends HookConsumerWidget {
  const ServerAddPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(GlobalKey<FormState>.new);
    final imeIncognito = ref.watch(
      uiSettingStateProvider.select((it) => it.imeIncognito),
    );
    final mode = useState(_AddMode.scan);
    final selectedEngine = useState<BooruEngine?>(null);
    final profileName = useTextEditingController();
    final siteUrl = useTextEditingController();
    final useApiAddr = useState(false);
    final apiAddr = useTextEditingController();
    useListenable(profileName);
    useListenable(siteUrl);
    useListenable(apiAddr);
    final login = useTextEditingController();
    final apiKey = useTextEditingController();
    final profileNameFocus = useFocusNode();
    final siteUrlFocus = useFocusNode();
    final apiAddrFocus = useFocusNode();
    final showApiKey = useState(false);
    final isSubmitting = useState(false);
    final server = useState(Server.empty);
    // A name that already resolves to a saved key is reported under the
    // field that carries it: a toast lands on top of the add button and is
    // gone before the reader knows what to change.
    final duplicateError = useState<String?>(null);
    // Result of the last successful scan, or null when a (re)scan is needed.
    final scanResult = useState<Server?>(null);
    final scanFailed = useState(false);
    // Which form the scan in flight is answering, raised by every edit to an
    // input the probe reads. A result whose revision is no longer current is
    // dropped rather than published.
    final scanRevision = useState(0);
    final scanner = useBooruScanner(
      ref.watch(dioProvider),
      ref.watch(booruParsersProvider),
    );

    String? validateAddress(String? value) =>
        validateServerAddress(context, value);

    String? validateName(String? value) {
      // Scan mode names an unnamed server after its host, so a reader who only
      // has an address can paste it and scan.
      if (mode.value == _AddMode.scan) return null;
      if (value == null || value.trim().isEmpty) {
        return context.t.servers.nameError;
      }
      return null;
    }

    final canSubmitManual =
        selectedEngine.value != null &&
        validateName(profileName.text) == null &&
        validateAddress(siteUrl.text) == null &&
        (!useApiAddr.value || validateAddress(apiAddr.text) == null);

    /// Credentials are part of the request itself: a booru that gates its API
    /// answers nothing until the key is attached. Manual mode rebuilds the whole
    /// server from the live fields on every edit, so the pair rides along with
    /// it; the scan path takes them from its own snapshot instead.
    Server withCredentials(Server value) {
      return value.copyWith(
        login: login.text.trim(),
        apiKey: apiKey.text.trim(),
      );
    }

    void updateServer() {
      final engine = selectedEngine.value;
      if (engine == null) return;

      server.value = withCredentials(
        Server(
          id: profileName.text.trim(),
          homepage: normalizeServerAddress(siteUrl.text),
          apiAddr: useApiAddr.value ? normalizeServerAddress(apiAddr.text) : '',
          searchUrl: engine.searchQuery,
          tagSuggestionUrl: engine.suggestionQuery,
          postUrl: engine.postUrl,
          searchParserId: engine.searchParserId,
          suggestionParserId: engine.suggestionParserId,
        ),
      );
    }

    /// A previously detected engine is only valid for the inputs it was
    /// scanned from, so any edit there invalidates the result — and the
    /// revision the scan in flight was published under, which is what drops
    /// its answer when it settles.
    void resetScan() {
      scanRevision.value = scanRevision.value + 1;
      if (scanResult.value != null || scanFailed.value) {
        scanResult.value = null;
        scanFailed.value = false;
      }
    }

    Future<void> onScan() async {
      if (formKey.currentState?.validate() != true) {
        return;
      }

      FocusScope.of(context).unfocus();

      // Every input the probe reads is captured here, once. The fields stay
      // editable while the scan runs, so an answer can settle for a form the
      // reader has already changed — and publishing it would attach the
      // account typed now to the host the scan asked about, then send that key
      // there with the first request.
      final url = normalizeServerAddress(siteUrl.text);
      // The default is written into the field so the reader sees, and can
      // rename, the name the server will be saved under.
      if (profileName.text.trim().isEmpty) {
        profileName.text = Uri.tryParse(url)?.host ?? '';
      }
      final name = profileName.text.trim();
      final base = Server(
        id: name,
        homepage: url,
        apiAddr: useApiAddr.value ? normalizeServerAddress(apiAddr.text) : '',
        login: login.text.trim(),
        apiKey: apiKey.text.trim(),
      );
      final revision = scanRevision.value + 1;
      scanRevision.value = revision;
      scanResult.value = null;
      scanFailed.value = false;

      try {
        final scanned = await scanner.scan(base);
        // The page can be gone by the time a scan settles; its hooks are
        // disposed with it.
        if (!context.mounted) return;
        // Still alive is not the same as still asking: the form moved while the
        // probe was out, so this result describes another server.
        if (scanRevision.value != revision) return;

        if (scanned.searchParserId.isEmpty) {
          scanFailed.value = true;
          return;
        }

        // The scanned server carries the canonical origins resolved by the
        // probes and the credentials the snapshot gave them; nothing is re-read
        // from the live fields here.
        final result = scanned.copyWith(id: name);
        server.value = result;
        scanResult.value = result;
      } catch (_) {
        if (!context.mounted) return;
        // A cancellation the reader asked for by editing the form is not a
        // failed scan, and the result it would have written is already dropped.
        if (scanRevision.value != revision) return;
        scanFailed.value = true;
      }
    }

    /// Saves the server and leaves the page.
    ///
    /// A name that resolves to an existing key is refused: saving it would
    /// replace that server's configuration, credentials included.
    Future<void> submit() async {
      if (isSubmitting.value) return;
      isSubmitting.value = true;
      duplicateError.value = null;
      try {
        final serverPod = ref.read(serverStateProvider.notifier);
        final lastActiveId = ref.read(serverSettingStateProvider).lastActiveId;
        final hadActiveServer = ref
            .read(serverStateProvider)
            .any((it) => it.id == lastActiveId);
        try {
          await serverPod.add(server.value);
        } on ServerAlreadyExistsException {
          if (!context.mounted) return;
          duplicateError.value = context.t.servers.alreadyExists(
            name: server.value.name,
          );
          return;
        } catch (e, stack) {
          mainLog.e('Servers: failed to save ${server.value.key}', e, stack);
          if (!context.mounted) return;
          showToast(context, context.t.error.unknown);
          return;
        }

        if (!context.mounted) return;

        // A server saved while the session has none (a boot that could not open
        // the server box) is the only one the timeline behind this page could
        // show. Opening its timeline here saves a manual switch through the
        // drawer, which is the state the page would otherwise stay in.
        if (!hadActiveServer) {
          await context.router.resetToHome(
            SearchSession(serverId: server.value.id),
          );
          return;
        }

        await context.router.maybePop();
      } finally {
        if (context.mounted) isSubmitting.value = false;
      }
    }

    void focusFirstInvalid() {
      final target = validateName(profileName.text) != null
          ? profileNameFocus
          : validateAddress(siteUrl.text) != null
          ? siteUrlFocus
          : useApiAddr.value
          ? apiAddrFocus
          : null;
      if (target == null) return;
      target.requestFocus();
      final targetContext = target.context;
      if (targetContext != null) {
        unawaited(
          Scrollable.ensureVisible(
            targetContext,
            duration: context.motionDuration(AppMotion.durationMedium),
            curve: AppMotion.curveEnter,
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.t.servers.add)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Form(
                key: formKey,
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DesignTokens.spacingMd,
                  ),
                  children: [
                    const SizedBox(height: DesignTokens.spacingMd),
                    SectionSurface(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(DesignTokens.spacingSm),
                          child: SegmentedButton<_AddMode>(
                            // The mode switch is a control, so the chosen mode takes
                            // the same primary fill the page's own button takes
                            // instead of the neutral tonal default.
                            style: SegmentedButton.styleFrom(
                              selectedBackgroundColor:
                                  context.colorScheme.primary,
                              selectedForegroundColor:
                                  context.colorScheme.onPrimary,
                              foregroundColor:
                                  context.colorScheme.onSurfaceVariant,
                              side: BorderSide(
                                color: context.colorScheme.outlineVariant,
                              ),
                            ),
                            segments: [
                              ButtonSegment(
                                value: _AddMode.scan,
                                icon: const Icon(Icons.radar),
                                label: Text(context.t.servers.mode.scan),
                              ),
                              ButtonSegment(
                                value: _AddMode.manual,
                                icon: const Icon(Icons.tune),
                                label: Text(context.t.servers.mode.manual),
                              ),
                            ],
                            selected: {mode.value},
                            onSelectionChanged: (selection) {
                              mode.value = selection.first;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.spacingSm),
                    SectionHeading(context.t.servers.title),
                    SectionSurface(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(DesignTokens.spacingSm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (mode.value == _AddMode.manual) ...[
                                DropdownButtonFormField<BooruEngine>(
                                  initialValue: selectedEngine.value,
                                  borderRadius: BorderRadius.circular(
                                    DesignTokens.radiusXl,
                                  ),
                                  // A dropdown menu cannot draw an edge, so in Midnight it keeps the
                                  // container tone instead of the page black: an open menu with
                                  // neither an edge nor a tone merges with the page under it.
                                  dropdownColor:
                                      context.colorScheme.surfaceContainer,
                                  elevation: AppSurfacePolicy.of(context).flat
                                      ? 0
                                      : DesignTokens.elevationOverlay.toInt(),
                                  decoration: flatFieldDecoration(
                                    context,
                                    label: context.t.servers.engineType,
                                  ),
                                  items: booruEngines.map((engine) {
                                    return DropdownMenuItem(
                                      value: engine,
                                      child: Text(engine.name),
                                    );
                                  }).toList(),
                                  onChanged: (engine) {
                                    selectedEngine.value = engine;
                                    updateServer();
                                  },
                                  validator: (value) {
                                    if (value == null) {
                                      return context.t.servers.engineRequired;
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: DesignTokens.spacingSm),
                              ],
                              // The homepage leads: it is the one field a scan
                              // needs, and an empty name takes the site's
                              // address, the order the editor uses too.
                              TextFormField(
                                controller: siteUrl,
                                focusNode: siteUrlFocus,
                                keyboardType: TextInputType.url,
                                autocorrect: false,
                                enableIMEPersonalizedLearning: !imeIncognito,
                                decoration: flatFieldDecoration(
                                  context,
                                  label: context.t.servers.homepage,
                                  hint: context.t.servers.homepageHint,
                                ),
                                validator: validateAddress,
                                onChanged: (_) {
                                  resetScan();
                                  updateServer();
                                },
                              ),
                              const SizedBox(height: DesignTokens.spacingSm),
                              TextFormField(
                                controller: profileName,
                                focusNode: profileNameFocus,
                                enableIMEPersonalizedLearning: !imeIncognito,
                                decoration: flatFieldDecoration(
                                  context,
                                  label: context.t.servers.profileName,
                                  hint: context.t.servers.profileNameHint,
                                ),
                                validator: validateName,
                                onChanged: (_) {
                                  resetScan();
                                  updateServer();
                                  duplicateError.value = null;
                                },
                              ),
                              if (duplicateError.value != null) ...[
                                const SizedBox(height: DesignTokens.spacingXs),
                                Text(
                                  duplicateError.value!,
                                  style: context.theme.textTheme.bodySmall
                                      ?.copyWith(
                                        color: context.colorScheme.error,
                                      ),
                                ),
                              ],
                              const SizedBox(height: DesignTokens.spacingSm),
                              // The same opt-in as the editor's, in the one
                              // row shape: its tick now lines up with the field
                              // above it instead of stepping in another 12 dp.
                              BlockCheckboxTile(
                                value: useApiAddr.value,
                                title: context.t.servers.useCustomApi,
                                subtitle: context.t.servers.useCustomApiDesc,
                                onChanged: (isChecked) {
                                  // Which address the scan probed is decided
                                  // here, so the result it wrote belongs to the
                                  // opt-in as it was when the scan ran.
                                  useApiAddr.value = isChecked;
                                  resetScan();
                                  updateServer();
                                },
                              ),
                              if (useApiAddr.value) ...[
                                const SizedBox(height: DesignTokens.spacingSm),
                                TextFormField(
                                  controller: apiAddr,
                                  focusNode: apiAddrFocus,
                                  keyboardType: TextInputType.url,
                                  autocorrect: false,
                                  enableIMEPersonalizedLearning: !imeIncognito,
                                  decoration: flatFieldDecoration(
                                    context,
                                    label: context.t.servers.apiAddr,
                                    hint: context.t.servers.apiAddrHint,
                                  ),
                                  validator: validateAddress,
                                  onChanged: (_) {
                                    // Same as the opt-in above: this address is
                                    // where the engine was looked for, so a new
                                    // one asks for a scan of its own.
                                    resetScan();
                                    updateServer();
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (mode.value == _AddMode.scan) ...[
                      const SizedBox(height: DesignTokens.spacingSm),
                      SectionSurface(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(
                              DesignTokens.spacingSm,
                            ),
                            child: ValueListenableBuilder<bool>(
                              valueListenable: scanner.isScanning,
                              builder: (context, isScanning, _) {
                                final result = scanResult.value;
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      context.t.servers.scanHint,
                                      style: AppTextRoles.of(
                                        context,
                                      ).rowSupporting,
                                    ),
                                    const SizedBox(
                                      height: DesignTokens.spacingSm,
                                    ),
                                    FilledButton.icon(
                                      onPressed: isScanning ? null : onScan,
                                      icon: const Icon(Icons.search),
                                      label: Text(
                                        isScanning
                                            ? context.t.servers.scanning
                                            : context.t.scan,
                                      ),
                                    ),
                                    if (isScanning) ...[
                                      const Padding(
                                        padding: EdgeInsets.only(
                                          top: DesignTokens.spacingMd,
                                        ),
                                        child: LinearProgressIndicator(),
                                      ),
                                      _ScanLog(scanner: scanner),
                                    ],
                                    if (result != null) ...[
                                      const SizedBox(
                                        height: DesignTokens.spacingMd,
                                      ),
                                      _ScanFoundNotice(
                                        message: context.t.servers.scanReady(
                                          engine: _describeScannedEngine(
                                            result,
                                            context,
                                          ),
                                        ),
                                        details: context.t.servers.scanDetails(
                                          search: _describeParser(
                                            result.searchParserId,
                                            context,
                                          ),
                                          suggestion: _describeParser(
                                            result.suggestionParserId,
                                            context,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (scanFailed.value) ...[
                                      const SizedBox(
                                        height: DesignTokens.spacingMd,
                                      ),
                                      ValueListenableBuilder<ScanFailureReason>(
                                        valueListenable: scanner.failureReason,
                                        builder: (context, reason, _) =>
                                            _ScanNotice(
                                              icon: Icons.error_outline,
                                              color: AppActionRoles.of(
                                                context,
                                              ).error,
                                              message: _scanFailureMessage(
                                                reason,
                                                context,
                                              ),
                                            ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                    SectionHeading(context.t.servers.credentials.title),
                    SectionSurface(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(DesignTokens.spacingSm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: DesignTokens.spacingCardInset,
                                  vertical: DesignTokens.spacingXs,
                                ),
                                child: Text(
                                  context.t.servers.credentials.desc,
                                  style: AppTextRoles.of(context).rowSupporting,
                                ),
                              ),
                              const SizedBox(height: DesignTokens.spacingSm),
                              TextFormField(
                                controller: login,
                                enableIMEPersonalizedLearning: !imeIncognito,
                                decoration: flatFieldDecoration(
                                  context,
                                  label: context.t.servers.credentials.login,
                                ),
                                onChanged: (_) {
                                  resetScan();
                                  updateServer();
                                },
                              ),
                              const SizedBox(height: DesignTokens.spacingSm),
                              TextFormField(
                                controller: apiKey,
                                enableIMEPersonalizedLearning: !imeIncognito,
                                obscureText: !showApiKey.value,
                                decoration:
                                    flatFieldDecoration(
                                      context,
                                      label:
                                          context.t.servers.credentials.apiKey,
                                    ).copyWith(
                                      suffixIcon: IconButton(
                                        tooltip: showApiKey.value
                                            ? context.t.hidePassword
                                            : context.t.showPassword,
                                        icon: Icon(
                                          showApiKey.value
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                        ),
                                        onPressed: () {
                                          showApiKey.value = !showApiKey.value;
                                        },
                                      ),
                                    ),
                                onChanged: (_) {
                                  resetScan();
                                  updateServer();
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: DesignTokens.spacingMd),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingMd),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: isSubmitting.value
                      ? null
                      : mode.value == _AddMode.manual
                      ? (canSubmitManual
                            ? () {
                                if (formKey.currentState?.validate() != true) {
                                  focusFirstInvalid();
                                  return;
                                }

                                updateServer();
                                submit();
                              }
                            : null)
                      : switch (scanResult.value) {
                          null => null,
                          // The server the scan card describes: a detour
                          // through Manual rewrites [server] with the engine
                          // picked there, and the card would no longer name
                          // what gets saved.
                          final scanned => () {
                            server.value = scanned;
                            submit();
                          },
                        },
                  child: isSubmitting.value
                      ? const SizedBox(
                          width: DesignTokens.iconAction,
                          height: DesignTokens.iconAction,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.t.servers.add),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One outcome line inside the scan block.
///
/// Success and failure are the same row with a different glyph, tone and
/// message, so they share one build and cannot drift apart. A flat row rather
/// than a tinted card on top of the block: the block owns the only surface,
/// and the icon carries the outcome.
class _ScanNotice extends StatelessWidget {
  const _ScanNotice({
    required this.icon,
    required this.color,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.spacingCardInset,
        vertical: DesignTokens.spacingSm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: DesignTokens.iconInline, color: color),
          const SizedBox(width: DesignTokens.spacingSm),
          Expanded(
            child: Text(message, style: AppTextRoles.of(context).rowSupporting),
          ),
        ],
      ),
    );
  }
}

/// A successful scan, told in the reader's terms first.
///
/// Which parser reads search and which reads suggestions is only useful to
/// someone debugging a board, so it waits behind a toggle instead of being
/// the first thing a newcomer reads after a scan.
class _ScanFoundNotice extends HookWidget {
  const _ScanFoundNotice({required this.message, required this.details});

  final String message;
  final String details;

  @override
  Widget build(BuildContext context) {
    final expanded = useState(false);
    // Lines the toggle and the details up with the notice text, past its icon.
    const textInset =
        DesignTokens.spacingCardInset +
        DesignTokens.iconInline +
        DesignTokens.spacingSm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ScanNotice(
          icon: Icons.check_circle_outline,
          color: AppActionRoles.of(context).primary,
          message: message,
        ),
        if (expanded.value)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              textInset,
              0,
              DesignTokens.spacingCardInset,
              DesignTokens.spacingXs,
            ),
            child: Text(details, style: AppTextRoles.of(context).rowSupporting),
          ),
        Padding(
          padding: const EdgeInsets.only(
            left: textInset - DesignTokens.spacingSm,
          ),
          child: TextButton(
            onPressed: () => expanded.value = !expanded.value,
            child: Text(
              expanded.value
                  ? context.t.servers.scanHideDetails
                  : context.t.servers.scanShowDetails,
            ),
          ),
        ),
      ],
    );
  }
}

/// The scanner's running log, in a box of its own.
///
/// The box keeps its height while the scan runs and the lines scroll inside
/// it, so the form below stays still instead of jumping with every line.
class _ScanLog extends StatefulWidget {
  const _ScanLog({required this.scanner});

  final BooruScanner scanner;

  @override
  State<_ScanLog> createState() => _ScanLogState();
}

class _ScanLogState extends State<_ScanLog> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.scanner.logs.addListener(_follow);
  }

  @override
  void dispose() {
    widget.scanner.logs.removeListener(_follow);
    _controller.dispose();
    super.dispose();
  }

  /// Keeps the newest line in view. The log is a stream of facts rather than a
  /// transition, so it jumps instead of animating.
  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      _controller.jumpTo(_controller.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    // The well reads as inset through the tone below the block it sits in.
    // Midnight has no below: the page is already black, so there the hairline
    // alone does the separating, as every other flat surface does.
    final flat = AppSurfacePolicy.of(context).flat;

    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.spacingSm),
      child: Container(
        height: DesignTokens.controlHeightMin * 2,
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spacingCardInset,
          vertical: DesignTokens.spacingSm,
        ),
        decoration: BoxDecoration(
          color: flat ? scheme.surface : scheme.surfaceContainerLow,
          border: flat ? Border.all(color: scheme.outlineVariant) : null,
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        ),
        child: ValueListenableBuilder<List<String>>(
          valueListenable: widget.scanner.logs,
          builder: (context, logs, _) => Scrollbar(
            controller: _controller,
            child: ListView.builder(
              controller: _controller,
              padding: EdgeInsets.zero,
              itemCount: logs.length,
              itemBuilder: (context, index) => Text(
                logs[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextRoles.of(context).rowSupporting,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
