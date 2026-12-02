// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:freecad_launcher/domain/profiles/profile_icons.dart';
import 'package:freecad_launcher/ui/profiles/profile_icon_data.dart';

void main() {
  test('icon ids are unique and include the default', () {
    expect(profileIconIds.toSet().length, profileIconIds.length);
    expect(profileIconIds, contains(defaultProfileIconId));
  });

  test('stored values resolve to a known id, unknown values to the default', () {
    expect(profileIconId(null), defaultProfileIconId);
    expect(profileIconId('science'), 'science');
    expect(profileIconId('no-such-icon'), defaultProfileIconId);
    expect(isKnownProfileIcon('rocket'), isTrue);
    expect(isKnownProfileIcon('no-such-icon'), isFalse);
  });

  test('every id has a glyph and unknown values fall back to the default one', () {
    expect(profileIconGlyphs.length, profileIconIds.length);
    for (final id in profileIconIds) {
      expect(profileIconGlyphs[id], isNotNull, reason: id);
    }
    expect(profileIconOf(null), Icons.workspaces);
    expect(profileIconOf('no-such-icon'), Icons.workspaces);
    expect(profileIconOf('rocket'), Icons.rocket_launch);
  });
}
