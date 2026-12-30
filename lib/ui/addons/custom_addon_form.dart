// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'package:freecad_launcher/domain/addons/addon_id_rules.dart';
import 'package:freecad_launcher/domain/addons/addon_source.dart';
import 'package:freecad_launcher/domain/addons/repository_archive.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/ui/widgets/form_row.dart';

Future<CustomAddon?> showCustomAddonDialog(
  BuildContext context, {
  required String targetName,
  required String? Function(String addonId) validate,
  String? actionLabel,
}) {
  return showDialog<CustomAddon>(
    context: context,
    builder: (context) =>
        _CustomAddonDialog(targetName: targetName, validate: validate, actionLabel: actionLabel),
  );
}

String customSourceName(AppLocalizations l10n, AddonSource source) {
  return switch (source) {
    AddonSource.repo => l10n.addonsCustomSourceRepo,
    AddonSource.zip => l10n.addonsCustomSourceArchive,
    AddonSource.symlink => l10n.addonsCustomSourceLink,
    AddonSource.catalog => '',
  };
}

class _CustomAddonDialog extends StatefulWidget {
  const _CustomAddonDialog({required this.targetName, required this.validate, this.actionLabel});

  final String targetName;
  final String? Function(String addonId) validate;
  final String? actionLabel;

  @override
  State<_CustomAddonDialog> createState() => _CustomAddonDialogState();
}

class _CustomAddonDialogState extends State<_CustomAddonDialog> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _error;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.addonsCustomAddTitle(widget.targetName)),
      content: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CustomAddonForm(
              actionLabel: widget.actionLabel,
              onChanged: () => setState(() => _error = null),
              onCancel: () => Navigator.of(context).pop(),
              onSubmit: (addon) {
                final problem = widget.validate(addon.addonId);
                if (problem != null) {
                  setState(() => _error = problem);
                  return;
                }
                Navigator.of(context).pop(addon);
              },
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(
                error,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CustomAddonForm extends StatefulWidget {
  const CustomAddonForm({
    super.key,
    required this.onSubmit,
    this.enabled = true,
    this.actionLabel,
    this.busy = false,
    this.onChanged,
    this.onCancel,
  });

  final ValueChanged<CustomAddon> onSubmit;
  final bool enabled;

  /// Defaults to "Install".
  final String? actionLabel;
  final bool busy;
  final VoidCallback? onChanged;
  final VoidCallback? onCancel;

  @override
  State<CustomAddonForm> createState() => _CustomAddonFormState();
}

class _CustomAddonFormState extends State<CustomAddonForm> with SingleTickerProviderStateMixin {
  final TextEditingController _repositoryController = TextEditingController();
  final TextEditingController _refController = TextEditingController(text: 'main');
  late final TabController _sourceTabs = TabController(length: 3, vsync: this);
  late final Listenable _fields = Listenable.merge([_repositoryController, _refController]);

  XFile? _archive;
  String? _directoryPath;

  @override
  void initState() {
    super.initState();
    _fields.addListener(_changed);
    _sourceTabs.addListener(_changed);
  }

  @override
  void dispose() {
    _sourceTabs.dispose();
    _repositoryController.dispose();
    _refController.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = widget.busy;
    final addon = widget.enabled && !busy ? _addon() : null;
    final onCancel = widget.onCancel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TabBar(
          controller: _sourceTabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: l10n.addonsCustomTabRepository),
            Tab(text: l10n.addonsCustomTabArchive),
            Tab(text: l10n.addonsCustomTabDevLink),
          ],
        ),
        const SizedBox(height: 12),
        switch (_sourceTabs.index) {
          0 => _RepositoryForm(
            repositoryController: _repositoryController,
            refController: _refController,
            busy: busy,
          ),
          1 => _ArchiveForm(archive: _archive, busy: busy, onChoose: _chooseArchive),
          _ => _DirectoryForm(
            directoryPath: _directoryPath,
            busy: busy,
            onChoose: _chooseDirectory,
          ),
        },
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (onCancel != null) ...[
              TextButton(onPressed: onCancel, child: Text(l10n.versionsCancel)),
              const SizedBox(width: 8),
            ],
            FilledButton.icon(
              onPressed: addon == null ? null : () => widget.onSubmit(addon),
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      widget.actionLabel != null
                          ? Icons.add
                          : _sourceTabs.index == 2
                          ? Icons.link
                          : Icons.download_outlined,
                    ),
              label: Text(widget.actionLabel ?? l10n.addonsInstall),
            ),
          ],
        ),
      ],
    );
  }

  CustomAddon? _addon() {
    final String? addonId;
    final AddonSource source;
    String? path;
    switch (_sourceTabs.index) {
      case 0:
        source = AddonSource.repo;
        final url = _repositoryController.text;
        addonId = repositoryAddonId(url, resolveRepositoryArchive(url, _refController.text));
      case 1:
        source = AddonSource.zip;
        path = _archive?.path;
        addonId = path == null ? null : addonIdFromArchivePath(path);
      default:
        source = AddonSource.symlink;
        path = _directoryPath;
        addonId = path == null ? null : addonIdFromDirectory(path);
    }
    if (addonId == null) {
      return null;
    }
    return customAddonFrom(
      addonId: addonId,
      source: source.name,
      url: _repositoryController.text,
      path: path,
      gitRef: _refController.text,
    );
  }

  Future<void> _chooseArchive() async {
    const typeGroup = XTypeGroup(
      label: 'Addon archives',
      extensions: ['zip', 'tar.gz', 'tgz', 'tar'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null || !mounted) {
      return;
    }
    _archive = file;
    _changed();
  }

  Future<void> _chooseDirectory() async {
    final path = await getDirectoryPath();
    if (path == null || !mounted) {
      return;
    }
    _directoryPath = path;
    _changed();
  }
}

class _RepositoryForm extends StatelessWidget {
  const _RepositoryForm({
    required this.repositoryController,
    required this.refController,
    required this.busy,
  });

  final TextEditingController repositoryController;
  final TextEditingController refController;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolution = resolveRepositoryArchive(repositoryController.text, refController.text);
    String? resolvedText;
    if (repositoryController.text.trim().isNotEmpty) {
      final uri = resolution.uri;
      resolvedText = uri == null
          ? _resolutionError(l10n, resolution.issue!)
          : l10n.addonsCustomRepoResolved(uri.toString());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormRow(
          label: l10n.addonsCustomRepoUrl,
          icon: Icons.link,
          field: FormTextField(
            controller: repositoryController,
            hintText: l10n.addonsCustomRepoUrlHint,
            enabled: !busy,
          ),
        ),
        FormRow(
          label: l10n.addonsCustomRepoRef,
          icon: Icons.call_split,
          field: FormTextField(
            controller: refController,
            hintText: l10n.addonsCustomRepoRefHint,
            enabled: !busy,
          ),
        ),
        if (resolvedText != null)
          Padding(
            padding: const EdgeInsets.only(left: formLabelWidth + 12, bottom: 8),
            child: Text(
              resolvedText,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

class _ArchiveForm extends StatelessWidget {
  const _ArchiveForm({required this.archive, required this.busy, required this.onChoose});

  final XFile? archive;
  final bool busy;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormRow(
          label: l10n.addonsCustomArchiveField,
          icon: Icons.folder_zip_outlined,
          field: Row(
            children: [
              Expanded(
                child: Text(
                  archive?.path ?? l10n.addonsCustomArchiveHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : onChoose,
                icon: const Icon(Icons.folder_open, size: 16),
                label: Text(l10n.addonsCustomArchiveChoose),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DirectoryForm extends StatelessWidget {
  const _DirectoryForm({required this.directoryPath, required this.busy, required this.onChoose});

  final String? directoryPath;
  final bool busy;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormRow(
          label: l10n.addonsCustomDirectoryField,
          icon: Icons.developer_mode,
          field: Row(
            children: [
              Expanded(
                child: Text(
                  directoryPath ?? l10n.addonsCustomDirectoryHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : onChoose,
                icon: const Icon(Icons.folder_open, size: 16),
                label: Text(l10n.addonsCustomDirectoryChoose),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: formLabelWidth + 12, bottom: 8),
          child: Text(
            l10n.addonsCustomDirectoryWarning,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

String _resolutionError(AppLocalizations l10n, ArchiveResolutionIssue issue) {
  return switch (issue) {
    ArchiveResolutionIssue.invalidUrl => l10n.addonsCustomInvalidUrl,
    ArchiveResolutionIssue.unsupportedScheme => l10n.addonsCustomUnsupportedScheme,
    ArchiveResolutionIssue.unsupportedHost => l10n.addonsCustomUnsupportedHost,
    ArchiveResolutionIssue.missingRef => l10n.addonsCustomMissingRef,
  };
}
