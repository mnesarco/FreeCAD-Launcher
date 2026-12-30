// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/profiles/profile_palette.dart';
import 'package:freecad_launcher/ui/profiles/profile_icon_data.dart';
import 'package:freecad_launcher/ui/theme/profile_palette_theme.dart';

/// The profile glyph on a square filled with the profile color.
class ProfileIconTile extends StatelessWidget {
  const ProfileIconTile({super.key, required this.profile, this.size = 34});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = profileColorScheme(
      profileColorOf(profile.iconColor),
      Theme.of(context).brightness,
    );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(profileIconOf(profile.icon), size: size * 0.58, color: scheme.onPrimary),
    );
  }
}
