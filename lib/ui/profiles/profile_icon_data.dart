// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

import 'package:freecad_launcher/domain/profiles/profile_icons.dart';

/// Glyph for every [profileIconIds] entry. Kept next to the UI so `domain/`
/// stays free of Flutter imports.
const profileIconGlyphs = <String, IconData>{
  'workspaces': Icons.workspaces,
  'engineering': Icons.engineering,
  'architecture': Icons.architecture,
  'science': Icons.science,
  'biotech': Icons.biotech,
  'manufacturing': Icons.precision_manufacturing,
  'design': Icons.design_services,
  'view3d': Icons.view_in_ar,
  'construction': Icons.construction,
  'tools': Icons.handyman,
  'electrical': Icons.electrical_services,
  'chip': Icons.memory,
  'printing': Icons.print,
  'terminal': Icons.terminal,
  'globe': Icons.public,
  'rocket': Icons.rocket_launch,
};

IconData profileIconOf(String? stored) => profileIconGlyphs[profileIconId(stored)]!;
