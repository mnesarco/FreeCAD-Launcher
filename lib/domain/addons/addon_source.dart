// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:path/path.dart' as p;

import 'package:freecad_launcher/domain/addons/addon_id_rules.dart';
import 'package:freecad_launcher/domain/addons/repository_archive.dart';

enum AddonSource { catalog, repo, zip, symlink }

AddonSource addonSourceFromStorage(String? value) {
  for (final source in AddonSource.values) {
    if (source.name == value) {
      return source;
    }
  }
  return AddonSource.catalog;
}

extension AddonSourceX on AddonSource {
  bool get isCatalog => this == AddonSource.catalog;

  bool get isCustom => this != AddonSource.catalog;

  bool get isUpdateableFromRepository => this == AddonSource.repo;

  bool get isLiveLink => this == AddonSource.symlink;
}

/// Where a custom addon comes from, whatever the profile. Equal values are the same source.
typedef CustomAddon = ({
  String addonId,
  AddonSource source,
  String? url,
  String? path,
  String? gitRef,
});

/// Null when [source] is the catalog.
CustomAddon? customAddonFrom({
  required String addonId,
  required String? source,
  String? url,
  String? path,
  String? gitRef,
}) {
  final kind = addonSourceFromStorage(source);
  if (kind.isCatalog) {
    return null;
  }
  final isRepository = kind == AddonSource.repo;
  final trimmedUrl = url?.trim() ?? '';
  final trimmedRef = gitRef?.trim() ?? '';
  return (
    addonId: addonId,
    source: kind,
    url: isRepository && trimmedUrl.isNotEmpty ? trimmedUrl : null,
    path: isRepository || path == null || path.isEmpty ? null : p.normalize(path),
    gitRef: isRepository && trimmedRef.isNotEmpty ? trimmedRef : null,
  );
}

/// False when the source is incomplete, or its URL would install an addon with another id.
bool hasUsableSource(CustomAddon addon) {
  if (addon.source != AddonSource.repo) {
    return addon.path != null;
  }
  final url = addon.url;
  return url != null &&
      repositoryAddonId(url, resolveRepositoryArchive(url, addon.gitRef)) == addon.addonId;
}
