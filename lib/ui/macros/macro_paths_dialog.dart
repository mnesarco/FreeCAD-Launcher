// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/profiles/macro_paths.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/state/app_services.dart';

class MacroPathsButton extends StatelessWidget {
  const MacroPathsButton({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = decodeMacroPaths(profile.macroPaths).length;
    return OutlinedButton.icon(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => MacroPathsDialog(profileId: profile.id),
      ),
      icon: const Icon(Icons.folder_copy_outlined),
      label: Text(count == 0 ? l10n.macrosCustomPaths : l10n.macrosCustomPathsCount(count)),
    );
  }
}

class MacroPathsDialog extends SignalStatefulWidget {
  const MacroPathsDialog({super.key, required this.profileId, this.pickFolder = getDirectoryPath});

  final String profileId;
  final Future<String?> Function() pickFolder;

  @override
  State<MacroPathsDialog> createState() => _MacroPathsDialogState();
}

class _MacroPathsDialogState extends State<MacroPathsDialog> {
  String? _error;

  List<String> _paths() {
    for (final profile in AppScope.of(context).profiles.profiles.value) {
      if (profile.id == widget.profileId) {
        return decodeMacroPaths(profile.macroPaths);
      }
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final error = _error;
    final paths = _paths();
    final errorStyle = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error);

    return AlertDialog(
      scrollable: true,
      title: Text(l10n.macrosCustomPaths),
      content: SizedBox(
        width: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.macrosCustomPathsMessage, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            if (paths.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(l10n.macrosCustomPathsEmpty),
              ),
            for (final path in paths)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.folder_outlined),
                title: Text(path),
                subtitle: Directory(path).existsSync()
                    ? null
                    : Text(l10n.macrosCustomPathsMissing, style: errorStyle),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.macrosCustomPathsRemove,
                  onPressed: () => _save([..._paths()]..remove(path)),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _add,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: Text(l10n.macrosCustomPathsAdd),
            ),
            if (error != null) ...[const SizedBox(height: 8), Text(error, style: errorStyle)],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bundlesApplyClose),
        ),
      ],
    );
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final path = await widget.pickFolder();
    if (path == null || !mounted) {
      return;
    }
    final paths = _paths();
    final problem = macroPathProblem(path, existing: paths);
    if (problem != null) {
      setState(
        () => _error = switch (problem) {
          MacroPathProblem.duplicate => l10n.macrosCustomPathsDuplicate,
          MacroPathProblem.separator => l10n.macrosCustomPathsSeparator,
        },
      );
      return;
    }
    await _save([...paths, path]);
  }

  Future<void> _save(List<String> paths) async {
    final l10n = AppLocalizations.of(context);
    final result = await AppScope.of(
      context,
    ).profiles.setMacroPaths(profileId: widget.profileId, paths: paths);
    if (!mounted) {
      return;
    }
    final failure = result.errorOrNull;
    setState(() => _error = failure == null ? null : '${l10n.macrosCustomPathsFailed}: $failure');
  }
}
