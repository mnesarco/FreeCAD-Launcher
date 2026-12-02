// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:freecad_launcher/domain/builds/build_types.dart';

/// Keys written by the launcher itself for profile isolation (plus `HOME`,
/// documented as inherited). A profile may not override them (D-132).
const Set<String> launcherManagedEnvironmentKeys = {
  'FREECAD_USER_HOME',
  'FREECAD_USER_TEMP',
  'HOME',
  'XDG_CONFIG_HOME',
  'XDG_DATA_HOME',
  'XDG_CACHE_HOME',
  'TMPDIR',
  'APPDATA',
  'LOCALAPPDATA',
  'TEMP',
  'TMP',
  'APPIMAGE_EXTRACT_AND_RUN',
};

enum ProfileEnvironmentProblem { emptyKey, invalidKey, duplicateKey, reservedKey }

final RegExp _environmentKeyPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

/// Decodes the stored JSON map. Malformed or non-string entries are ignored:
/// the value comes from the launcher's own writes and from imported manifests.
Map<String, String> decodeProfileEnvironment(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const {};
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const {};
  }
  if (decoded is! Map) {
    return const {};
  }
  return {
    for (final entry in decoded.entries)
      if (entry.key is String && entry.value is String && entry.key.isNotEmpty)
        entry.key as String: entry.value as String,
  };
}

/// Encodes a profile environment; empty maps are stored as `null`.
String? encodeProfileEnvironment(Map<String, String> environment) {
  if (environment.isEmpty) {
    return null;
  }
  return jsonEncode(environment);
}

ProfileEnvironmentProblem? profileEnvironmentKeyProblem(
  String key, {
  Iterable<String> otherKeys = const [],
}) {
  final trimmed = key.trim();
  if (trimmed.isEmpty) {
    return ProfileEnvironmentProblem.emptyKey;
  }
  if (!_environmentKeyPattern.hasMatch(trimmed)) {
    return ProfileEnvironmentProblem.invalidKey;
  }
  final upper = trimmed.toUpperCase();
  if (launcherManagedEnvironmentKeys.contains(upper)) {
    return ProfileEnvironmentProblem.reservedKey;
  }
  if (otherKeys.any((other) => other.trim().toUpperCase() == upper)) {
    return ProfileEnvironmentProblem.duplicateKey;
  }
  return null;
}

/// Validates a complete map (used by the repository as a trust boundary).
/// Returns an English message, `null` when valid.
String? validateProfileEnvironment(Map<String, String> environment) {
  final seen = <String>{};
  for (final key in environment.keys) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      return 'Environment variable names cannot be empty';
    }
    if (!_environmentKeyPattern.hasMatch(trimmed)) {
      return 'Invalid environment variable name: $trimmed';
    }
    if (launcherManagedEnvironmentKeys.contains(trimmed.toUpperCase())) {
      return '$trimmed is managed by the launcher';
    }
    if (!seen.add(trimmed.toUpperCase())) {
      return 'Duplicate environment variable: $trimmed';
    }
  }
  return null;
}

/// Applies the profile variables on top of the isolation environment.
/// Managed keys are skipped defensively; Windows matching is case-insensitive
/// (D-132).
void applyProfileEnvironment(
  Map<String, String> environment,
  Map<String, String> profileEnvironment, {
  required BuildPlatform platform,
}) {
  final caseInsensitive = platform == BuildPlatform.windows;
  for (final entry in profileEnvironment.entries) {
    final key = entry.key.trim();
    if (key.isEmpty || launcherManagedEnvironmentKeys.contains(key.toUpperCase())) {
      continue;
    }
    if (caseInsensitive) {
      final existing = [
        for (final candidate in environment.keys)
          if (candidate.toUpperCase() == key.toUpperCase()) candidate,
      ];
      for (final candidate in existing) {
        environment.remove(candidate);
      }
    }
    environment[key] = entry.value;
  }
}
