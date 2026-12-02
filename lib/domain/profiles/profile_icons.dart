// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later

/// Curated profile icons. The [profileIconIds] values are stored in
/// `profiles.icon` and exported in the manifest, so they are frozen once
/// shipped; the glyphs live in `ui/profiles/profile_icon_data.dart`.
const profileIconIds = <String>[
  'workspaces',
  'engineering',
  'architecture',
  'science',
  'biotech',
  'manufacturing',
  'design',
  'view3d',
  'construction',
  'tools',
  'electrical',
  'chip',
  'printing',
  'terminal',
  'globe',
  'rocket',
];

const defaultProfileIconId = 'workspaces';

bool isKnownProfileIcon(String id) => profileIconIds.contains(id);

/// Stored values (including `null` from pre-icon rows and unknown ids from
/// edited manifests) resolve to a known id.
String profileIconId(String? stored) =>
    stored != null && isKnownProfileIcon(stored) ? stored : defaultProfileIconId;
