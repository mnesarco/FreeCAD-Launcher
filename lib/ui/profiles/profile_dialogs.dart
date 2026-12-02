// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:freecad_launcher/core/result.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/profiles/profile_env.dart';
import 'package:freecad_launcher/domain/profiles/profile_icons.dart';
import 'package:freecad_launcher/domain/profiles/profile_palette.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/state/profiles_controller.dart';
import 'package:freecad_launcher/ui/profiles/profile_icon_data.dart';
import 'package:freecad_launcher/ui/widgets/form_row.dart';

class DuplicateProfileResult {
  const DuplicateProfileResult({required this.name, required this.copyPayload});

  final String name;
  final bool copyPayload;
}

/// Returns the created (or edited) profile, or `null` when cancelled.
Future<Profile?> showProfileFormDialog(
  BuildContext context, {
  required ProfilesController controller,
  Profile? profile,
}) {
  return showDialog<Profile>(
    context: context,
    builder: (context) => _ProfileFormDialog(controller: controller, profile: profile),
  );
}

Future<DuplicateProfileResult?> showDuplicateProfileDialog(
  BuildContext context, {
  required String initialName,
}) {
  return showDialog<DuplicateProfileResult>(
    context: context,
    builder: (context) => _DuplicateProfileDialog(initialName: initialName),
  );
}

Future<bool> confirmDeleteProfile(BuildContext context, Profile profile) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.profilesDeleteTitle),
      content: Text('${profile.name}\n\n${l10n.profilesDeleteMessage}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.versionsCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.profilesDelete),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<bool> confirmQuarantineRemoval(BuildContext context, String appPath) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.profilesQuarantineTitle),
      content: Text('$appPath\n\n${l10n.profilesQuarantineMessage}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.versionsCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.profilesQuarantineRemove),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

class _ProfileFormDialog extends StatefulWidget {
  const _ProfileFormDialog({required this.controller, this.profile});

  final ProfilesController controller;
  final Profile? profile;

  @override
  State<_ProfileFormDialog> createState() => _ProfileFormDialogState();
}

class _ProfileFormDialogState extends State<_ProfileFormDialog> {
  late final TextEditingController _nameController;
  late final List<_EnvironmentRow> _environmentRows;
  late final Map<String, String> _initialEnvironment;
  String? _buildId;
  late int _color;
  late String _icon;
  bool _saving = false;

  bool get _isEdit => widget.profile != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile?.name ?? '');
    _initialEnvironment = decodeProfileEnvironment(widget.profile?.envVars);
    _environmentRows = [
      for (final entry in _initialEnvironment.entries)
        _EnvironmentRow(key: entry.key, value: entry.value),
    ];
    _buildId = widget.profile?.buildId;
    _color =
        widget.profile?.iconColor ??
        nextProfileColor(widget.controller.profiles.value.map((profile) => profile.iconColor));
    _icon = profileIconId(widget.profile?.icon);
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final row in _environmentRows) {
      row.dispose();
    }
    super.dispose();
  }

  Map<String, String> _environment() => {
    for (final row in _environmentRows)
      if (row.keyController.text.trim().isNotEmpty)
        row.keyController.text.trim(): row.valueController.text,
  };

  ProfileEnvironmentProblem? _problemFor(_EnvironmentRow row) {
    if (!row.isFilled) {
      return null;
    }
    return profileEnvironmentKeyProblem(
      row.keyController.text,
      otherKeys: [
        for (final other in _environmentRows)
          if (!identical(other, row) && other.isFilled) other.keyController.text,
      ],
    );
  }

  List<Build> _selectableBuilds(Profile? profile) {
    final builds = widget.controller.buildsById.value.values.where((build) {
      if (build.id == profile?.buildId) {
        return true;
      }
      return build.status == BuildStatus.installed &&
          (build.pythonVersion?.trim().isNotEmpty ?? false);
    }).toList();
    builds.sort((a, b) => b.version.compareTo(a.version));
    return builds;
  }

  bool _pythonChanges(Profile? profile, Build build) {
    return profile != null && profile.pythonVersion != build.pythonVersion;
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final name = _nameController.text;
    final buildId = _buildId;
    if (buildId == null || _environmentRows.any((row) => _problemFor(row) != null)) {
      return;
    }
    final environment = _environment();

    setState(() => _saving = true);
    final result = _isEdit
        ? await _edit(name, buildId, environment)
        : await widget.controller.create(
            name: name,
            buildId: buildId,
            iconColor: _color,
            icon: _icon,
            environment: environment,
          );
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);

    result.fold((profile) => Navigator.of(context).pop(profile), (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_isEdit ? l10n.profilesEditFailed : l10n.profilesCreateFailed}: $error'),
        ),
      );
    });
  }

  Future<Result<Profile>> _edit(
    String name,
    String buildId,
    Map<String, String> environment,
  ) async {
    final profile = widget.profile!;
    final renamed = await widget.controller.rename(profileId: profile.id, name: name);
    if (renamed.isErr) {
      return renamed;
    }
    if (profile.buildId != buildId) {
      final rebound = await widget.controller.setBuild(profileId: profile.id, buildId: buildId);
      if (rebound.isErr) {
        return Err(rebound.errorOrNull!);
      }
    }
    if (profile.iconColor != _color) {
      final recolored = await widget.controller.setColor(profileId: profile.id, color: _color);
      if (recolored.isErr) {
        return Err(recolored.errorOrNull!);
      }
    }
    if (profileIconId(profile.icon) != _icon) {
      final reiconed = await widget.controller.setIcon(profileId: profile.id, icon: _icon);
      if (reiconed.isErr) {
        return Err(reiconed.errorOrNull!);
      }
    }
    if (!mapEquals(_initialEnvironment, environment)) {
      final updated = await widget.controller.setEnvironment(
        profileId: profile.id,
        environment: environment,
      );
      if (updated.isErr) {
        return Err(updated.errorOrNull!);
      }
    }
    return renamed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = widget.profile;
    final builds = _selectableBuilds(profile);
    final selected = _buildId == null || !builds.any((build) => build.id == _buildId)
        ? null
        : builds.firstWhere((build) => build.id == _buildId);
    final pythonChanged = selected != null && _pythonChanges(profile, selected);
    final environmentProblems = <_EnvironmentRow, ProfileEnvironmentProblem>{};
    for (final row in _environmentRows) {
      final problem = _problemFor(row);
      if (problem != null) {
        environmentProblems[row] = problem;
      }
    }

    return AlertDialog(
      title: Text(_isEdit ? l10n.profilesEditTitle : l10n.profilesCreateTitle),
      content: SizedBox(
        width: 600,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FormRow(
                  label: l10n.profilesName,
                  field: FormTextField(controller: _nameController, autofocus: true),
                ),
                if (builds.isEmpty)
                  Text(l10n.profilesNoBuildsMessage)
                else
                  FormRow(
                    label: l10n.profilesBuild,
                    field: FormDropdown<String>(
                      value: selected?.id,
                      items: [
                        for (final build in builds)
                          DropdownMenuItem(
                            value: build.id,
                            child: Text(
                              '${build.displayLabel} · ${build.channel.name}'
                              '${build.pythonVersion == null ? '' : ' · py${build.pythonVersion}'}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving ? null : (value) => setState(() => _buildId = value),
                    ),
                  ),
                if (pythonChanged)
                  Padding(
                    padding: const EdgeInsets.only(left: formLabelWidth + 12),
                    child: Text(
                      l10n.profilesBuildChangedWarning,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                FormRow(
                  label: l10n.profilesIcon,
                  field: _ProfileIconPicker(
                    value: _icon,
                    color: _color,
                    onChanged: _saving ? null : (value) => setState(() => _icon = value),
                  ),
                ),
                FormRow(
                  label: l10n.profilesColor,
                  field: _ProfileColorPicker(
                    value: _color,
                    onChanged: _saving ? null : (value) => setState(() => _color = value),
                  ),
                ),
                Text(
                  '${l10n.profilesEnvironment}:',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.profilesEnvironmentHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final row in _environmentRows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: FormTextField(
                            controller: row.keyController,
                            hintText: l10n.profilesEnvironmentKey,
                            enabled: !_saving,
                            onChanged: (_) => setState(() {}),
                            errorText: switch (environmentProblems[row]) {
                              final problem? => _environmentProblemText(l10n, problem),
                              null => null,
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 6,
                          child: FormTextField(
                            controller: row.valueController,
                            hintText: l10n.profilesEnvironmentValue,
                            enabled: !_saving,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.profilesEnvironmentRemove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                  _environmentRows.remove(row);
                                  row.dispose();
                                }),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => setState(
                            () => _environmentRows.add(_EnvironmentRow(key: '', value: '')),
                          ),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.profilesEnvironmentAdd),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.versionsCancel),
        ),
        FilledButton(
          onPressed: _saving || _buildId == null || environmentProblems.isNotEmpty
              ? null
              : _submit,
          child: Text(_isEdit ? l10n.profilesSave : l10n.profilesCreate),
        ),
      ],
    );
  }
}

class _DuplicateProfileDialog extends StatefulWidget {
  const _DuplicateProfileDialog({required this.initialName});

  final String initialName;

  @override
  State<_DuplicateProfileDialog> createState() => _DuplicateProfileDialogState();
}

class _DuplicateProfileDialogState extends State<_DuplicateProfileDialog> {
  late final TextEditingController _nameController;
  bool _copyPayload = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: '${widget.initialName} (copy)');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.profilesDuplicateTitle),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FormRow(
              label: l10n.profilesName,
              field: FormTextField(controller: _nameController, autofocus: true),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _copyPayload,
              onChanged: (value) => setState(() => _copyPayload = value),
              title: Text(
                _copyPayload ? l10n.profilesDuplicatePayload : l10n.profilesDuplicateConfig,
              ),
              subtitle: Text(l10n.profilesDuplicatePayloadHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.versionsCancel)),
        FilledButton(
          onPressed: () => Navigator.of(
            context,
          ).pop(DuplicateProfileResult(name: _nameController.text, copyPayload: _copyPayload)),
          child: Text(l10n.profilesDuplicate),
        ),
      ],
    );
  }
}

class _EnvironmentRow {
  _EnvironmentRow({required String key, required String value})
    : keyController = TextEditingController(text: key),
      valueController = TextEditingController(text: value);

  final TextEditingController keyController;
  final TextEditingController valueController;

  bool get isFilled => keyController.text.trim().isNotEmpty || valueController.text.isNotEmpty;

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}

String _environmentProblemText(
  AppLocalizations l10n,
  ProfileEnvironmentProblem problem,
) {
  return switch (problem) {
    ProfileEnvironmentProblem.emptyKey => l10n.profilesEnvironmentKeyRequired,
    ProfileEnvironmentProblem.invalidKey => l10n.profilesEnvironmentInvalidKey,
    ProfileEnvironmentProblem.duplicateKey => l10n.profilesEnvironmentDuplicate,
    ProfileEnvironmentProblem.reservedKey => l10n.profilesEnvironmentReserved,
  };
}

class _ProfileIconPicker extends StatelessWidget {
  const _ProfileIconPicker({required this.value, required this.color, this.onChanged});

  final String value;
  final int color;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final accent = Color(color);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in profileIconIds)
          Tooltip(
            message: _profileIconName(l10n, id),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onChanged == null ? null : () => onChanged!(id),
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: value == id
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.outlineVariant,
                    width: value == id ? 2.5 : 1,
                  ),
                ),
                child: Icon(
                  profileIconOf(id),
                  size: 18,
                  color: value == id ? accent : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String _profileIconName(AppLocalizations l10n, String id) {
  return switch (id) {
    'workspaces' => l10n.profilesIconWorkspaces,
    'engineering' => l10n.profilesIconEngineering,
    'architecture' => l10n.profilesIconArchitecture,
    'science' => l10n.profilesIconScience,
    'biotech' => l10n.profilesIconBiotech,
    'manufacturing' => l10n.profilesIconManufacturing,
    'design' => l10n.profilesIconDesign,
    'view3d' => l10n.profilesIconView3d,
    'construction' => l10n.profilesIconConstruction,
    'tools' => l10n.profilesIconTools,
    'electrical' => l10n.profilesIconElectrical,
    'chip' => l10n.profilesIconChip,
    'printing' => l10n.profilesIconPrinting,
    'terminal' => l10n.profilesIconTerminal,
    'globe' => l10n.profilesIconGlobe,
    'rocket' => l10n.profilesIconRocket,
    _ => id,
  };
}

class _ProfileColorPicker extends StatelessWidget {
  const _ProfileColorPicker({required this.value, this.onChanged});

  final int value;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final entry in profilePalettes)
          Tooltip(
            message: _profileColorName(l10n, entry.id),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onChanged == null ? null : () => onChanged!(entry.seed),
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color(entry.seed),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: value == entry.seed
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.outlineVariant,
                    width: value == entry.seed ? 2.5 : 1,
                  ),
                ),
                child: value == entry.seed
                    ? Icon(
                        Icons.check,
                        size: 16,
                        color: Color(entry.seed).computeLuminance() > 0.179
                            ? Colors.black
                            : Colors.white,
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
  }
}

String _profileColorName(AppLocalizations l10n, String id) {
  return switch (id) {
    'blue' => l10n.profilesColorBlue,
    'teal' => l10n.profilesColorTeal,
    'green' => l10n.profilesColorGreen,
    'lime' => l10n.profilesColorLime,
    'amber' => l10n.profilesColorAmber,
    'orange' => l10n.profilesColorOrange,
    'red' => l10n.profilesColorRed,
    'pink' => l10n.profilesColorPink,
    'purple' => l10n.profilesColorPurple,
    'indigo' => l10n.profilesColorIndigo,
    _ => id,
  };
}
