import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/ui_setting_state.dart';
import 'package:boorusphere/presentation/screens/server/server_add_page.dart';
import 'package:boorusphere/presentation/screens/server/server_details.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:boorusphere/presentation/theme/app_surfaces.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/widgets/app_toast.dart';
import 'package:boorusphere/presentation/widgets/block_checkbox_tile.dart';
import 'package:boorusphere/presentation/widgets/field_decoration.dart';
import 'package:boorusphere/presentation/widgets/section_label.dart';
import 'package:boorusphere/presentation/widgets/section_surface.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

@RoutePage()
class ServerEditorPage extends HookWidget {
  const ServerEditorPage({super.key, required this.server});

  final Server server;

  @override
  Widget build(BuildContext context) {
    // The details form owns the save action; its button is pinned below the
    // scroll view like the add page's, so the one control that commits the
    // edit never scrolls out of reach.
    final detailsSave = useMemoized(() => ValueNotifier<VoidCallback?>(null));
    useEffect(() => detailsSave.dispose, [detailsSave]);
    useListenable(detailsSave);

    return Scaffold(
      appBar: AppBar(title: Text(context.t.servers.edit(name: server.name))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: DesignTokens.spacingLg),
                child: _ServerEditor(server: server, saveTrigger: detailsSave),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(DesignTokens.spacingMd),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: detailsSave.value,
                  child: Text(context.t.save),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerEditor extends HookConsumerWidget {
  const _ServerEditor({required this.server, this.saveTrigger});

  final Server server;
  final ValueNotifier<VoidCallback?>? saveTrigger;

  BooruEngine? _detectEngine(Server server) {
    for (final engine in booruEngines) {
      if (server.searchParserId == engine.searchParserId &&
          server.suggestionParserId == engine.suggestionParserId) {
        return engine;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(GlobalKey<FormState>.new);
    final imeIncognito = ref.watch(
      uiSettingStateProvider.select((it) => it.imeIncognito),
    );
    final current = useState(server);
    final useApiAddr = useState(server.apiAddr.isNotEmpty);
    final homepage = useTextEditingController(text: server.homepage);
    final alias = useTextEditingController(
      text: server.alias.isEmpty ? server.id : server.alias,
    );
    final apiAddr = useTextEditingController(text: server.apiAddr);
    final homepageFocus = useFocusNode();
    final apiAddrFocus = useFocusNode();
    final selectedEngine = useState<BooruEngine?>(_detectEngine(server));

    String? validateAddress(String? value) =>
        validateServerAddress(context, value);

    void updateServerFromEngine(BooruEngine? engine) {
      if (engine == null) return;

      current.value = current.value.copyWith(
        searchUrl: engine.searchQuery,
        tagSuggestionUrl: engine.suggestionQuery,
        postUrl: engine.postUrl,
        searchParserId: engine.searchParserId,
        suggestionParserId: engine.suggestionParserId,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.spacingMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeading(context.t.servers.title),
              SectionSurface(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(DesignTokens.spacingSm),
                    child: Form(
                      key: formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<BooruEngine>(
                            initialValue: selectedEngine.value,
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusXl,
                            ),
                            // A dropdown menu cannot draw an edge, so in Midnight it keeps the
                            // container tone instead of the page black: an open menu with
                            // neither an edge nor a tone merges with the page under it.
                            dropdownColor: context.colorScheme.surfaceContainer,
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
                              updateServerFromEngine(engine);
                            },
                          ),
                          const SizedBox(height: DesignTokens.spacingSm),
                          TextFormField(
                            controller: homepage,
                            focusNode: homepageFocus,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            enableIMEPersonalizedLearning: !imeIncognito,
                            decoration: flatFieldDecoration(
                              context,
                              label: context.t.servers.homepage,
                              hint: context.t.servers.homepageHint,
                            ),
                            validator: validateAddress,
                          ),
                          const SizedBox(height: DesignTokens.spacingSm),
                          TextFormField(
                            controller: alias,
                            enableIMEPersonalizedLearning: !imeIncognito,
                            decoration: flatFieldDecoration(
                              context,
                              label: context.t.servers.alias,
                            ),
                          ),
                          const SizedBox(height: DesignTokens.spacingXs),
                          // One row with the add page: the same opt-in, taking
                          // the same gutter as the fields above it and the same
                          // trailing edge for its tick.
                          BlockCheckboxTile(
                            value: useApiAddr.value,
                            title: context.t.servers.useCustomApi,
                            subtitle: context.t.servers.useCustomApiDesc,
                            onChanged: (isChecked) {
                              useApiAddr.value = isChecked;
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
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        ServerDetails(
          server: current.value,
          showSaveButton: false,
          saveTrigger: saveTrigger,
          onSubmitted: (newServer) async {
            // The address fields live in this page's form, so the details
            // form below can validate itself without ever seeing them.
            if (formKey.currentState?.validate() != true) {
              final target = validateAddress(homepage.text) != null
                  ? homepageFocus
                  : apiAddrFocus;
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
              return;
            }

            final serverPod = ref.read(serverStateProvider.notifier);
            // The page stays until the entry is written: leaving first would
            // read as saved while a failed write left the old values behind.
            try {
              await serverPod.edit(
                server,
                newServer.copyWith(
                  homepage: normalizeServerAddress(homepage.text),
                  alias: alias.text.trim(),
                  apiAddr: useApiAddr.value
                      ? normalizeServerAddress(apiAddr.text)
                      : '',
                ),
              );
            } catch (e, stack) {
              mainLog.e('Servers: failed to edit ${server.key}', e, stack);
              if (!context.mounted) return;
              showToast(context, context.t.error.unknown);
              return;
            }

            if (!context.mounted) return;
            await context.router.maybePop();
          },
        ),
      ],
    );
  }
}
