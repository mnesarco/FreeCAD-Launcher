// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'package:freecad_launcher/core/format.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/state/app_services.dart';
import 'package:freecad_launcher/ui/profiles/profile_actions.dart';
import 'package:freecad_launcher/ui/profiles/profile_detail_view.dart';
import 'package:freecad_launcher/ui/profiles/profile_dialogs.dart';
import 'package:freecad_launcher/ui/profiles/profile_icon_tile.dart';
import 'package:freecad_launcher/ui/profiles/profile_manifest_dialogs.dart';
import 'package:freecad_launcher/ui/shell/section_shortcuts.dart';
import 'package:freecad_launcher/ui/widgets/compact_badge.dart';
import 'package:freecad_launcher/ui/widgets/empty_state.dart';
import 'package:freecad_launcher/ui/widgets/master_detail.dart';

const double _compactLayoutWidth = 340;

class ProfilesView extends SignalStatefulWidget {
  const ProfilesView({super.key});

  @override
  State<ProfilesView> createState() => ProfilesViewState();
}

class ProfilesViewState extends State<ProfilesView> implements SectionShortcuts {
  bool _started = false;
  String? _selectedProfileId;
  bool _sideBySide = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      AppScope.of(context).profiles.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).profiles;
    final profiles = controller.profiles.value;
    final loaded = controller.profilesLoaded.value;
    final error = controller.profilesError.value;
    final normalizedQuery = _searchController.text.trim().toLowerCase();
    final visibleProfiles = normalizedQuery.isEmpty
        ? profiles
        : profiles
              .where((profile) => profile.name.toLowerCase().contains(normalizedQuery))
              .toList();

    final opened = profiles.any((profile) => profile.id == _selectedProfileId);
    final selectedId = opened ? _selectedProfileId : profiles.firstOrNull?.id;

    return MasterDetail(
      opened: opened,
      onBack: () => setState(() => _selectedProfileId = null),
      detail: selectedId == null || error != null || !loaded
          ? null
          : (onBack) => ProfileDetailView(profileId: selectedId, onBack: onBack),
      list: (sideBySide) {
        _sideBySide = sideBySide;
        return _list(
          context,
          profiles: profiles,
          visible: visibleProfiles,
          loaded: loaded,
          error: error,
          selectedId: sideBySide ? selectedId : null,
        );
      },
    );
  }

  Widget _list(
    BuildContext context, {
    required List<Profile> profiles,
    required List<Profile> visible,
    required bool loaded,
    required Object? error,
    required String? selectedId,
  }) {
    final l10n = AppLocalizations.of(context);
    final query = _searchController.text;
    final filtered = query.trim().isNotEmpty;

    Widget body;
    if (error != null) {
      body = EmptyState(
        icon: Icons.error_outline,
        title: l10n.profilesLoadFailed,
        message: error.toString(),
      );
    } else if (!loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (profiles.isEmpty) {
      body = EmptyState(
        icon: Icons.workspaces_outline,
        title: l10n.profilesEmptyTitle,
        message: l10n.profilesEmptyMessage,
        action: FilledButton.icon(
          onPressed: () => _createProfile(context),
          icon: const Icon(Icons.add),
          label: Text(l10n.profilesNew),
        ),
      );
    } else if (visible.isEmpty) {
      body = Center(child: Text(l10n.profilesNoMatches));
    } else {
      body = ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        buildDefaultDragHandles: false,
        itemCount: visible.length,
        onReorderItem: (oldIndex, newIndex) {
          final ordered = [...visible];
          ordered.insert(newIndex, ordered.removeAt(oldIndex));
          unawaited(_persistOrder(ordered));
        },
        itemBuilder: (context, index) {
          final profile = visible[index];
          return ReorderableDelayedDragStartListener(
            key: ValueKey(profile.id),
            index: index,
            enabled: !filtered,
            child: _ProfileRow(
              profile: profile,
              index: index,
              reorderable: !filtered,
              selected: profile.id == selectedId,
              onOpen: () => setState(() => _selectedProfileId = profile.id),
            ),
          );
        },
      );
    }

    final showSearch = error == null && loaded && profiles.isNotEmpty;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < _compactLayoutWidth;
              final title = Text(
                l10n.navProfiles,
                style: Theme.of(context).textTheme.titleLarge,
                overflow: TextOverflow.ellipsis,
              );
              if (compact) {
                return Row(
                  children: [
                    Expanded(child: title),
                    IconButton(
                      onPressed: () => _importProfile(context),
                      icon: const Icon(Icons.file_open_outlined),
                      tooltip: l10n.profilesImport,
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () => _createProfile(context),
                      icon: const Icon(Icons.add),
                      tooltip: l10n.profilesNew,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        title,
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => _importProfile(context),
                              child: Text(l10n.profilesImport),
                            ),
                            FilledButton.icon(
                              onPressed: () => _createProfile(context),
                              icon: const Icon(Icons.add),
                              label: Text(l10n.profilesNew),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (value) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.profilesSearchHint,
                isDense: true,
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: l10n.profilesClearSearch,
                        onPressed: _clearSearch,
                      ),
              ),
            ),
          ),
        Expanded(child: body),
      ],
    );
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {});
  }

  Future<void> _persistOrder(List<Profile> ordered) async {
    final l10n = AppLocalizations.of(context);
    final result = await AppScope.of(
      context,
    ).profiles.reorder([for (final profile in ordered) profile.id]);
    if (!mounted) {
      return;
    }
    result.fold(
      (_) {},
      (error) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${l10n.profilesReorderFailed}: $error'))),
    );
  }

  Future<void> _createProfile(BuildContext context) async {
    final profile = await showProfileFormDialog(context, controller: AppScope.of(context).profiles);
    if (profile == null || !mounted) {
      return;
    }
    setState(() => _selectedProfileId = profile.id);
  }

  @override
  void refresh() {
    final controller = AppScope.of(context).profiles;
    controller.start();
    unawaited(controller.refreshSizes());
  }

  @override
  void focusSearch() {
    final controller = AppScope.of(context).profiles;
    if ((_selectedProfileId != null && !_sideBySide) || controller.profiles.value.isEmpty) {
      return;
    }
    _searchFocusNode.requestFocus();
  }

  void createProfile() => unawaited(_createProfile(context));

  void openProfile(String profileId) {
    setState(() => _selectedProfileId = profileId);
  }

  Future<void> _importProfile(BuildContext context) async {
    final outcome = await importProfileManifest(context);
    if (outcome == null || !mounted) {
      return;
    }
    setState(() => _selectedProfileId = outcome.profile.id);
  }
}

class _ProfileRow extends SignalWidget {
  const _ProfileRow({
    required this.profile,
    required this.index,
    required this.reorderable,
    required this.selected,
    required this.onOpen,
  });

  final Profile profile;
  final int index;
  final bool reorderable;
  final bool selected;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = AppScope.of(context).profiles;
    final builds = controller.buildsById.value;
    final build = builds[profile.buildId];
    final running = controller.runningProfiles.value.contains(profile.id);
    final addons = controller.addonCounts.value[profile.id] ?? 0;
    final updatesOutdated =
        AppScope.of(context).updates.outdatedByProfile.value[profile.id]?.length ?? 0;
    final packages = controller.packageCounts.value[profile.id] ?? 0;
    final size = controller.profileSizes.value[profile.id];

    final versionLine = [
      if (build != null) build.displayLabel,
      if (build != null) build.channel.name,
      '${l10n.profilesPythonVersion} ${profile.pythonVersion}',
    ].join(' · ');

    final contentLine = [
      '${l10n.profilesAddons}: $addons',
      '${l10n.profilesPackages}: $packages',
      if (size != null) '${l10n.profilesSize}: ${formatBytes(size)}',
    ].join(' · ');
    final usedLine = '${l10n.profilesLastUsed}: ${formatProfileDateTime(l10n, profile.lastUsedAt)}';

    final badges = <Widget>[
      if (running)
        CompactBadge(
          icon: Icons.play_arrow,
          label: l10n.profilesRunning,
          tone: CompactBadgeTone.running,
        ),
      if (build != null && build.status != BuildStatus.installed)
        CompactBadge(
          icon: Icons.warning_amber_outlined,
          label: build.status == BuildStatus.missing
              ? l10n.profilesStatusMissing
              : l10n.profilesStatusBroken,
          tone: CompactBadgeTone.danger,
        ),
      if (updatesOutdated > 0)
        CompactBadge(
          icon: Icons.system_update_alt,
          label: l10n.updatesBadge(updatesOutdated),
          tone: CompactBadgeTone.info,
        ),
    ];
    final visibleBadges = badges.length <= 2
        ? badges
        : [badges.first, CompactBadge(label: l10n.profilesMoreBadges(badges.length - 1))];

    final theme = Theme.of(context);
    Widget line(String text) =>
        Text(text, style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? theme.colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  enabled: reorderable,
                  child: MouseRegion(
                    cursor: reorderable ? SystemMouseCursors.grab : MouseCursor.defer,
                    child: Icon(
                      Icons.drag_indicator,
                      size: 18,
                      color: reorderable ? theme.colorScheme.outline : Colors.transparent,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                ProfileIconTile(profile: profile),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            profile.name,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          ...visibleBadges,
                        ],
                      ),
                      line(versionLine),
                      line(contentLine),
                      line(usedLine),
                    ],
                  ),
                ),
                PopupMenuButton<_ProfileAction>(
                  onSelected: (action) => _handleAction(context, action),
                  padding: EdgeInsets.zero,
                  iconSize: 20,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _ProfileAction.duplicate,
                      child: Text(l10n.profilesDuplicate),
                    ),
                    PopupMenuItem(
                      value: _ProfileAction.export,
                      child: Text(l10n.profilesExportManifest),
                    ),
                    PopupMenuItem(value: _ProfileAction.delete, child: Text(l10n.profilesDelete)),
                  ],
                ),
                IconButton(
                  onPressed: () => launchProfile(context, profile),
                  color: theme.colorScheme.primary,
                  icon: const Icon(Icons.play_arrow),
                  tooltip: l10n.profilesLaunch,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleAction(BuildContext context, _ProfileAction action) async {
    final l10n = AppLocalizations.of(context);
    final controller = AppScope.of(context).profiles;
    switch (action) {
      case _ProfileAction.duplicate:
        final input = await showDuplicateProfileDialog(context, initialName: profile.name);
        if (input == null || !context.mounted) {
          return;
        }
        final result = await controller.duplicate(
          profileId: profile.id,
          name: input.name,
          copyPayload: input.copyPayload,
        );
        if (!context.mounted) {
          return;
        }
        result.fold(
          (_) {},
          (error) => ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('${l10n.profilesDuplicateFailed}: $error'))),
        );
      case _ProfileAction.export:
        await exportProfileManifest(context, profileId: profile.id, profileName: profile.name);
      case _ProfileAction.delete:
        final confirmed = await confirmDeleteProfile(context, profile);
        if (!confirmed || !context.mounted) {
          return;
        }
        final result = await controller.delete(profile.id);
        if (!context.mounted) {
          return;
        }
        result.fold(
          (_) {},
          (error) => ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('${l10n.profilesDeleteFailed}: $error'))),
        );
    }
  }
}

enum _ProfileAction { duplicate, export, delete }
