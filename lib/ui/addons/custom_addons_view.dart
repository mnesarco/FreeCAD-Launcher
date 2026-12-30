// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'package:freecad_launcher/core/result.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/addons/addon_dependencies.dart';
import 'package:freecad_launcher/domain/addons/addon_source.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/state/app_services.dart';
import 'package:freecad_launcher/ui/addons/addon_dependencies_dialog.dart';
import 'package:freecad_launcher/ui/addons/addon_install_warnings_dialog.dart';
import 'package:freecad_launcher/ui/addons/custom_addon_form.dart';
import 'package:freecad_launcher/ui/widgets/empty_state.dart';
import 'package:freecad_launcher/ui/widgets/form_row.dart';
import 'package:freecad_launcher/ui/widgets/master_detail.dart';

class CustomAddonsTab extends SignalStatefulWidget {
  const CustomAddonsTab({super.key});

  @override
  State<CustomAddonsTab> createState() => _CustomAddonsTabState();
}

class _CustomAddonsTabState extends State<CustomAddonsTab> {
  String? _profileId;
  bool _busy = false;
  String? _error;

  /// Keeps what the user typed when a resize switches the layout.
  final GlobalKey _formKey = GlobalKey();

  /// Outlives this tab, so leaving it does not cancel a pending question or hide the result.
  late BuildContext _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host = Navigator.of(context).context;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);
    final profiles = services.profiles.profiles.value;
    var profileId = _profileId;
    if (profileId == null || !profiles.any((profile) => profile.id == profileId)) {
      profileId = profiles.isEmpty ? null : profiles.first.id;
    }
    final target = profileId;
    final installed =
        services.addons.installedAddons.value
            .where((row) => addonSourceFromStorage(row.source).isCustom)
            .toList()
          ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    final profileNames = {for (final profile in profiles) profile.id: profile.name};

    final form = Column(
      key: _formKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (profiles.isEmpty)
          Text(l10n.addonsNoProfiles, style: Theme.of(context).textTheme.bodyMedium)
        else
          FormRow(
            label: l10n.addonsInstallTarget,
            icon: Icons.workspaces_outline,
            field: FormDropdown<String>(
              value: profileId,
              items: [
                for (final profile in profiles)
                  DropdownMenuItem(value: profile.id, child: Text(profile.name)),
              ],
              onChanged: _busy ? null : (value) => setState(() => _profileId = value),
            ),
          ),
        if (_error != null) ...[
          Text(
            _error!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 8),
        ],
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: CustomAddonForm(
              enabled: target != null,
              busy: _busy,
              onChanged: () => setState(() => _error = null),
              onSubmit: (addon) => _run(
                () => services.addons.installCustom(
                  addon: addon,
                  profileId: target!,
                  onDependencies: (plan) => _askDependencies(plan, addon.addonId),
                ),
                l10n.addonsInstalledMessage,
                warningsAddonId: addon.addonId,
                warningsAddonName: addon.addonId,
              ),
            ),
          ),
        ),
      ],
    );
    final installs = _CustomInstallsCard(
      l10n: l10n,
      rows: installed,
      profileNames: profileNames,
      busy: _busy,
      onUpdate: (row) => _updateRepository(row, l10n),
      onReinstall: (row) => _reinstallArchive(row, l10n),
      onInstallInProfile: (row) => _installInProfile(row, l10n),
      onReveal: (row) => _revealTarget(row),
      onRemove: (row) => _remove(row, l10n),
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: constraints.maxWidth < masterDetailWidth
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [form, const SizedBox(height: 16), installs],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: form),
                  const SizedBox(width: 20),
                  Expanded(child: installs),
                ],
              ),
      ),
    );
  }

  Future<void> _updateRepository(InstalledAddon row, AppLocalizations l10n) {
    return _run(
      () => AppScope.of(context).addons.updateFromRepository(
        addonId: row.addonId,
        profileId: row.profileId,
        onDependencies: (plan) => _askDependencies(plan, row.displayName),
      ),
      l10n.addonsUpdatedMessage,
      warningsAddonId: row.addonId,
      warningsAddonName: row.displayName,
    );
  }

  Future<void> _reinstallArchive(InstalledAddon row, AppLocalizations l10n) async {
    const typeGroup = XTypeGroup(
      label: 'Addon archives',
      extensions: ['zip', 'tar.gz', 'tgz', 'tar'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null || !mounted) {
      return;
    }
    return _run(
      () => AppScope.of(context).addons.reinstallFromArchive(
        addonId: row.addonId,
        profileId: row.profileId,
        archivePath: file.path,
        onDependencies: (plan) => _askDependencies(plan, row.displayName),
      ),
      l10n.addonsUpdatedMessage,
      warningsAddonId: row.addonId,
      warningsAddonName: row.displayName,
    );
  }

  Future<void> _installInProfile(InstalledAddon row, AppLocalizations l10n) async {
    final services = AppScope.of(context);
    final source = addonSourceFromStorage(row.source);
    String? archivePath;
    if (source == AddonSource.zip) {
      final stored = row.sourcePath;
      if (stored == null || !File(stored).existsSync()) {
        const typeGroup = XTypeGroup(
          label: 'Addon archives',
          extensions: ['zip', 'tar.gz', 'tgz', 'tar'],
        );
        final file = await openFile(acceptedTypeGroups: [typeGroup]);
        if (file == null || !mounted) {
          return;
        }
        archivePath = file.path;
      }
    }
    final candidates = services.profiles.profiles.value
        .where((profile) => !services.addons.isInstalledIn(profile.id, row.addonId))
        .toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.addonsCustomAllProfiles)));
      return;
    }
    final target = await showDialog<Profile>(
      context: context,
      builder: (context) => _ProfilePickerDialog(
        title: l10n.addonsCustomInstallInProfileTitle(row.displayName),
        profiles: candidates,
      ),
    );
    if (target == null || !mounted) {
      return;
    }
    await _run(
      () => AppScope.of(context).addons.installCustomInProfile(
        addon: row,
        profileId: target.id,
        archivePath: archivePath,
        onDependencies: (plan) => _askDependencies(plan, row.displayName),
      ),
      l10n.addonsInstalledMessage,
      warningsAddonId: row.addonId,
      warningsAddonName: row.displayName,
    );
  }

  Future<void> _remove(InstalledAddon row, AppLocalizations l10n) async {
    final dependents = AppScope.of(context).addons.dependentsOf(row.profileId, row.addonId);
    final warning = dependents.isEmpty
        ? ''
        : '\n\n${l10n.addonsDependenciesRequiredBy(dependents.join(', '))}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.addonsRemoveTitle),
        content: Text('${row.displayName}\n\n${l10n.addonsRemoveMessage}$warning'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.versionsCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.addonsRemove),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) {
      return;
    }
    await _run(
      () => AppScope.of(context).addons.remove(addonId: row.addonId, profileId: row.profileId),
      l10n.addonsRemovedMessage,
    );
  }

  Future<void> _revealTarget(InstalledAddon row) async {
    final path = row.sourcePath;
    if (path == null) {
      return;
    }
    try {
      await AppScope.of(context).fileActions.openDirectory(path);
    } on Object {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.addonsCustomRevealFailed)));
    }
  }

  Future<AddonDependencySelection?> _askDependencies(AddonDependencyPlan plan, String addonName) {
    if (!_host.mounted) {
      return Future.value();
    }
    return showAddonDependenciesDialog(_host, addonName: addonName, plan: plan);
  }

  Future<void> _run(
    Future<Result<void>> Function() action,
    String successMessage, {
    String? warningsAddonId,
    String? warningsAddonName,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final addons = AppScope.of(context).addons;
    final messenger = ScaffoldMessenger.of(context);
    final result = await action();
    if (!_host.mounted) {
      return;
    }
    if (mounted) {
      setState(() => _busy = false);
    }
    result.fold((_) {
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      final warnings = warningsAddonId == null
          ? const <String>[]
          : addons.installWarnings.value[warningsAddonId] ?? const <String>[];
      if (warnings.isNotEmpty && warningsAddonName != null) {
        showAddonInstallWarningsDialog(_host, addonName: warningsAddonName, warnings: warnings);
      }
    }, (error) {
      if (mounted) {
        setState(() => _error = error.message);
      } else {
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
      }
    });
  }
}

class _CustomInstallsCard extends StatelessWidget {
  const _CustomInstallsCard({
    required this.l10n,
    required this.rows,
    required this.profileNames,
    required this.busy,
    required this.onUpdate,
    required this.onReinstall,
    required this.onInstallInProfile,
    required this.onReveal,
    required this.onRemove,
  });

  final AppLocalizations l10n;
  final List<InstalledAddon> rows;
  final Map<String, String> profileNames;
  final bool busy;
  final ValueChanged<InstalledAddon> onUpdate;
  final ValueChanged<InstalledAddon> onReinstall;
  final ValueChanged<InstalledAddon> onInstallInProfile;
  final ValueChanged<InstalledAddon> onReveal;
  final ValueChanged<InstalledAddon> onRemove;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return _SectionCard(
        title: l10n.addonsCustomInstalledTitle,
        children: [
          EmptyState(
            icon: Icons.extension_outlined,
            title: l10n.addonsCustomEmptyTitle,
            message: l10n.addonsCustomEmptyMessage,
          ),
        ],
      );
    }
    return _SectionCard(
      title: l10n.addonsCustomInstalledTitle,
      children: [for (final row in rows) _row(context, row)],
    );
  }

  Widget _row(BuildContext context, InstalledAddon row) {
    final source = addonSourceFromStorage(row.source);
    final subtitle = [
      if ((row.version ?? '').isNotEmpty) 'v${row.version}',
      customSourceName(l10n, source),
      profileNames[row.profileId] ?? '',
    ].where((part) => part.isNotEmpty).join('  ·  ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.extension_outlined),
      title: Text(row.displayName),
      subtitle: Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (source.isUpdateableFromRepository)
            IconButton(
              tooltip: l10n.addonsUpdate,
              icon: const Icon(Icons.upgrade_outlined),
              onPressed: busy ? null : () => onUpdate(row),
            ),
          if (source == AddonSource.zip)
            IconButton(
              tooltip: l10n.addonsCustomReinstall,
              icon: const Icon(Icons.refresh),
              onPressed: busy ? null : () => onReinstall(row),
            ),
          if (source.isLiveLink)
            IconButton(
              tooltip: l10n.addonsCustomReveal,
              icon: const Icon(Icons.folder_open),
              onPressed: busy ? null : () => onReveal(row),
            ),
          IconButton(
            tooltip: l10n.addonsCustomInstallInProfile,
            icon: const Icon(Icons.playlist_add),
            onPressed: busy ? null : () => onInstallInProfile(row),
          ),
          IconButton(
            tooltip: l10n.addonsRemove,
            icon: const Icon(Icons.delete_outline),
            onPressed: busy ? null : () => onRemove(row),
          ),
        ],
      ),
    );
  }
}

class _ProfilePickerDialog extends StatefulWidget {
  const _ProfilePickerDialog({required this.title, required this.profiles});

  final String title;
  final List<Profile> profiles;

  @override
  State<_ProfilePickerDialog> createState() => _ProfilePickerDialogState();
}

class _ProfilePickerDialogState extends State<_ProfilePickerDialog> {
  String? _profileId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selected = _profileId ?? widget.profiles.first.id;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: FormRow(
          label: l10n.addonsInstallTarget,
          field: FormDropdown<String>(
            value: selected,
            items: [
              for (final profile in widget.profiles)
                DropdownMenuItem(value: profile.id, child: Text(profile.name)),
            ],
            onChanged: (value) => setState(() => _profileId = value),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.versionsCancel)),
        FilledButton(
          onPressed: () {
            final target = widget.profiles.firstWhere(
              (profile) => profile.id == selected,
              orElse: () => widget.profiles.first,
            );
            Navigator.of(context).pop(target);
          },
          child: Text(l10n.addonsInstall),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}
