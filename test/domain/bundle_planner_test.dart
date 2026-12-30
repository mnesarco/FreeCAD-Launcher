// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/domain/addons/addon.dart';
import 'package:freecad_launcher/domain/addons/addon_source.dart';
import 'package:freecad_launcher/domain/bundles/bundle_planner.dart';

Addon addon(
  String id, {
  String version = '1.0.0',
  String requirements = '',
  DateTime? lastUpdate,
  List<String> branches = const ['master'],
}) {
  return Addon(
    id: id,
    branches: [
      for (final ref in branches)
        AddonBranch(
          gitRef: ref,
          displayName: ref,
          repositoryUrl: 'https://example.invalid/$id',
          zipUrl: 'https://example.invalid/$id-$ref.zip',
          curated: true,
          sparseCache: false,
          lastUpdateTime: lastUpdate,
          metadata: AddonMetadata(
            name: id,
            description: '',
            version: version,
            license: 'MIT',
            minPython: '3.10',
            tags: const [],
            people: const [],
            content: const {AddonContentType.workbench},
            requirements: requirements,
          ),
        ),
    ],
  );
}

void main() {
  test('plans installs for missing addons using the default branch', () {
    final plan = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus')],
      catalog: [addon('A2plus')],
      installed: const [],
    );

    final item = plan.items.single;
    expect(item.action, BundleItemAction.install);
    expect(item.branchRef, 'master');
    expect(item.addonName, 'A2plus');
    expect(item.catalogVersion, '1.0.0');
    expect(item.hasRequirements, isFalse);
    expect(plan.actionable, hasLength(1));
    expect(plan.count(BundleItemAction.install), 1);
  });

  test('skips addons installed on the same branch and version', () {
    final plan = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus', gitRef: 'master')],
      catalog: [addon('A2plus')],
      installed: const [
        BundlePlanInstalledAddon(addonId: 'A2plus', gitRef: 'master', version: '1.0.0'),
      ],
    );

    expect(plan.items.single.action, BundleItemAction.skip);
    expect(plan.actionable, isEmpty);
  });

  test('plans updates for version changes and branch switches', () {
    final byVersion = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus')],
      catalog: [addon('A2plus', version: '2.0.0')],
      installed: const [
        BundlePlanInstalledAddon(addonId: 'A2plus', gitRef: 'master', version: '1.0.0'),
      ],
    );

    final item = byVersion.items.single;
    expect(item.action, BundleItemAction.update);
    expect(item.installedVersion, '1.0.0');
    expect(item.catalogVersion, '2.0.0');

    final byBranch = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus', gitRef: 'dev')],
      catalog: [addon('A2plus', branches: const ['master', 'dev'])],
      installed: const [
        BundlePlanInstalledAddon(addonId: 'A2plus', gitRef: 'master', version: '1.0.0'),
      ],
    );

    expect(byBranch.items.single.action, BundleItemAction.update);
    expect(byBranch.items.single.branchRef, 'dev');
  });

  test('plans updates when the catalog timestamp is newer', () {
    final plan = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus')],
      catalog: [addon('A2plus', lastUpdate: DateTime.utc(2026, 9, 18))],
      installed: const [
        BundlePlanInstalledAddon(
          addonId: 'A2plus',
          gitRef: 'master',
          version: '1.0.0',
          catalogLastUpdate: null,
        ),
      ],
    );

    expect(plan.items.single.action, BundleItemAction.update);
  });

  test('marks unknown addons and missing branches as unavailable', () {
    final plan = planBundleApply(
      entries: const [
        BundlePlanEntry(addonId: 'Ghost'),
        BundlePlanEntry(addonId: 'A2plus', gitRef: 'gone'),
      ],
      catalog: [addon('A2plus')],
      installed: const [],
    );

    final ghost = plan.items[0];
    expect(ghost.action, BundleItemAction.unavailable);
    expect(ghost.isAddonMissing, isTrue);
    expect(ghost.addonName, isNull);

    final goneBranch = plan.items[1];
    expect(goneBranch.action, BundleItemAction.unavailable);
    expect(goneBranch.isAddonMissing, isFalse);
    expect(goneBranch.branchRef, 'gone');
  });

  test('flags requirements on the branch metadata', () {
    final plan = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'WithReqs')],
      catalog: [addon('WithReqs', requirements: 'six\nnumpy')],
      installed: const [],
    );

    expect(plan.hasRequirements, isTrue);
    expect(plan.items.single.hasRequirements, isTrue);
  });

  test('skips pinned addons even when an update is available', () {
    final plan = planBundleApply(
      entries: const [BundlePlanEntry(addonId: 'A2plus', gitRef: 'dev')],
      catalog: [addon('A2plus', version: '2.0.0', branches: const ['master', 'dev'])],
      installed: const [
        BundlePlanInstalledAddon(
          addonId: 'A2plus',
          gitRef: 'master',
          version: '1.0.0',
          pinned: true,
        ),
      ],
    );

    final item = plan.items.single;
    expect(item.action, BundleItemAction.skip);
    expect(item.pinned, isTrue);
    expect(plan.actionable, isEmpty);
  });

  group('custom addons', () {
    CustomAddon repo({String id = 'MyAddon', String ref = 'main'}) => customAddonFrom(
      addonId: id,
      source: 'repo',
      url: 'https://github.com/owner/MyAddon',
      gitRef: ref,
    )!;

    BundleApplyPlanItem plan(CustomAddon custom, {BundlePlanInstalledAddon? installed}) {
      return planBundleApply(
        entries: [BundlePlanEntry(addonId: custom.addonId, custom: custom)],
        catalog: const [],
        installed: [?installed],
      ).items.single;
    }

    test('installs when missing and offers the dependencies choice', () {
      final item = plan(repo());
      expect(item.action, BundleItemAction.install);
      expect(item.hasRequirements, isTrue);
    });

    test('skips the same source and pinned addons', () {
      final same = plan(
        repo(),
        installed: BundlePlanInstalledAddon(addonId: 'MyAddon', custom: repo()),
      );
      expect(same.action, BundleItemAction.skip);
      final pinned = plan(
        repo(),
        installed: const BundlePlanInstalledAddon(addonId: 'MyAddon', pinned: true),
      );
      expect(pinned.action, BundleItemAction.skip);
    });

    test('never replaces an addon installed from another source or branch', () {
      for (final installed in [null, repo(ref: 'dev')]) {
        final item = plan(
          repo(),
          installed: BundlePlanInstalledAddon(addonId: 'MyAddon', custom: installed),
        );
        expect(item.action, BundleItemAction.unavailable);
        expect(item.sourceConflict, isTrue);
      }
    });

    test('a catalog item never replaces a custom addon', () {
      final link = customAddonFrom(addonId: 'A2plus', source: 'symlink', path: '/dev/A2plus');
      BundleApplyPlanItem apply({required bool pinned}) => planBundleApply(
        entries: const [BundlePlanEntry(addonId: 'A2plus')],
        catalog: [addon('A2plus')],
        installed: [BundlePlanInstalledAddon(addonId: 'A2plus', custom: link, pinned: pinned)],
      ).items.single;

      expect(apply(pinned: false).action, BundleItemAction.unavailable);
      expect(apply(pinned: false).sourceConflict, isTrue);
      expect(apply(pinned: true).action, BundleItemAction.skip);
    });

    test('is unavailable without a path or when the URL is for another addon', () {
      final noPath = customAddonFrom(addonId: 'Local', source: 'zip')!;
      expect(plan(noPath).action, BundleItemAction.unavailable);
      expect(plan(repo(id: 'Trusted')).action, BundleItemAction.unavailable);
    });
  });
}
