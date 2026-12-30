// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:path/path.dart' as p;

import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/builds/freecad_version.dart';

const FreeCadVersion _firstVersion = FreeCadVersion(1, 1);

/// The day FreeCAD's main branch got the option.
const WeeklyVersion _firstWeekly = WeeklyVersion(2025, 1, 6);

enum MacroPathProblem { duplicate, separator }

/// True when the build accepts FreeCAD's `--macro-path` option. The version of a custom build is
/// not known, so it is left to the user (D-138).
bool supportsMacroPaths({required BuildChannel channel, required String version}) {
  if (channel == BuildChannel.custom) {
    return true;
  }
  final weekly = WeeklyVersion.tryParse(version);
  if (weekly != null) {
    return weekly.compareTo(_firstWeekly) >= 0;
  }
  final release = FreeCadVersion.tryParse(version);
  return release != null && release >= _firstVersion;
}

List<String> decodeMacroPaths(String? raw) {
  if (raw == null) {
    return const [];
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const [];
  }
  return decoded is List ? decoded.whereType<String>().toList() : const [];
}

String? encodeMacroPaths(List<String> paths) => paths.isEmpty ? null : jsonEncode(paths);

MacroPathProblem? macroPathProblem(String path, {required Iterable<String> existing}) {
  // FreeCAD joins the folders with ";" and splits them again.
  if (path.contains(';')) {
    return MacroPathProblem.separator;
  }
  return existing.any((other) => p.equals(other, path)) ? MacroPathProblem.duplicate : null;
}
