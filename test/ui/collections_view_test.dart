// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/data/catalog/addon_catalog.dart';
import 'package:freecad_launcher/data/catalog/releases_catalog.dart' show CatalogFreshness;
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/addons/addon.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/platform/addon_installer.dart';
import 'package:freecad_launcher/platform/downloader.dart';
import 'package:freecad_launcher/platform/paths.dart';
import 'package:freecad_launcher/state/addons_controller.dart';
import 'package:freecad_launcher/state/app_services.dart';
import 'package:freecad_launcher/state/bundles_controller.dart';
import 'package:freecad_launcher/ui/addons/addons_view.dart';
import 'package:freecad_launcher/ui/addons/collections_view.dart';
import 'package:path/path.dart' as p;

import '../data/test_fixtures.dart';
import '../helpers/fake_addon_catalog.dart';
import '../helpers/fake_download.dart';

Addon _addon(String id, {required String description}) {
  return Addon(
    id: id,
    branches: [
      AddonBranch(
        gitRef: 'master',
        displayName: 'master',
        repositoryUrl: 'https://example.invalid/$id',
        zipUrl: 'https://example.invalid/$id.zip',
        curated: true,
        sparseCache: false,
        metadata: AddonMetadata(
          name: id,
          description: description,
          version: '1.0.0',
          license: 'MIT',
          minPython: '3.10',
          tags: const [],
          people: const [],
          content: const {AddonContentType.workbench},
          requirements: '',
        ),
      ),
    ],
  );
}

void main() {
  late Directory tempDirectory;
  late AppDatabase db;
  late AppServices services;
  late FakeAddonCatalog catalog;

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_collections_ui');
    final paths = AppPaths(dataRoot: tempDirectory.path);
    db = AppDatabase.inMemory();
    catalog = FakeAddonCatalog(
      downloader: Downloader(
        source: FakeDownloadSource(),
        cacheDirectory: p.join(tempDirectory.path, 'addons'),
      ),
      dao: db.catalogCacheDao,
      cacheDirectory: p.join(tempDirectory.path, 'addons'),
    );
    catalog.result = AddonCatalogResult(
      addons: [_addon('A2plus', description: 'Assembly workbench')],
      freshness: CatalogFreshness.fresh,
    );
    services = AppServices(
      paths: paths,
      database: db,
      addonsController: AddonsController(
        database: db,
        installer: AddonInstaller(
          downloader: Downloader(
            source: FakeDownloadSource(),
            cacheDirectory: p.join(tempDirectory.path, 'downloads'),
          ),
        ),
        paths: paths,
        catalog: catalog,
      ),
    );
  });

  tearDown(() async {
    await services.close();
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpCollections(WidgetTester tester) async {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AddonsView()),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Collections'));
    await settle(tester);
  }

  testWidgets('creates a collection and shows it in the list', (tester) async {
    await pumpCollections(tester);

    expect(find.text('No collections yet'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'New collection').first);
    await settle(tester);
    expect(find.text('New collection'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Essentials');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);

    expect(find.text('Essentials'), findsOneWidget);
    expect(find.text('Collection created'), findsOneWidget);
    expect(find.textContaining('0 addon'), findsOneWidget);
    expect(find.text('No addons in this collection yet.'), findsOneWidget);
  });

  testWidgets('rejects a duplicate name in the dialog', (tester) async {
    await services.bundles.create(name: 'Essentials');
    await pumpCollections(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'New collection').first);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'essentials');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);

    expect(find.text('A collection with this name already exists.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('imports a bundle JSON and warns about unresolved addons', (tester) async {
    await services.addons.load();
    services.bundles.start();
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<BundleImportResult>(
                  context: context,
                  builder: (context) => const BundleImportDialog(
                    jsonText:
                        '{"schema":1,"name":"Imported","addons":['
                        '{"id":"A2plus","git_ref":"master"},'
                        '{"id":"Ghost","git_ref":null}]}',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);

    expect(find.text('Import collection'), findsOneWidget);
    expect(find.text('Addons: 2'), findsOneWidget);
    expect(find.text('Not in catalog: 1'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Import'));
    await settle(tester);

    final bundle = services.bundles.bundles.value.single;
    expect(bundle.name, 'Imported');
    expect(
      services.bundles.itemsFor(bundle.id).map((item) => item.addonId).toSet(),
      {'A2plus', 'Ghost'},
    );
  });

  testWidgets('rejects an import with an invalid schema', (tester) async {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const BundleImportDialog(
                    jsonText: '{"schema":9,"name":"X","addons":[]}',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);

    expect(find.textContaining('Unsupported bundle schema'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Import'), findsNothing);
  });

  testWidgets('previews an install action for a missing addon', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await services.bundles.create(
      name: 'Base',
      initialItems: (bundleId) => [
        sampleBundleItem(bundleId: bundleId, addonId: 'A2plus'),
      ],
    );
    await pumpCollections(tester);

    await tester.tap(find.text('Base'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await settle(tester);

    expect(find.text('Apply collection'), findsOneWidget);
    expect(find.text('Default'), findsWidgets);
    expect(find.text('A2plus'), findsWidgets);
    expect(find.text('Install'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(tester);
    expect(find.text('Apply collection'), findsNothing);
  });

  testWidgets('previews a skip action for an up-to-date addon', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await db.installedAddonsDao.save(
      sampleAddon(
        profileId: 'profile-1',
        addonId: 'A2plus',
        displayName: 'A2plus',
        version: '1.0.0',
        gitRef: 'master',
      ),
    );
    await services.bundles.create(
      name: 'Base',
      initialItems: (bundleId) => [
        sampleBundleItem(bundleId: bundleId, addonId: 'A2plus'),
      ],
    );
    await pumpCollections(tester);

    await tester.tap(find.text('Base'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await settle(tester);

    expect(find.text('Skip'), findsOneWidget);
    final applyButton = tester.widget<FilledButton>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Apply'),
      ),
    );
    expect(applyButton.onPressed, isNull);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(tester);
  });

  testWidgets('opens a collection, adds and removes an addon, then deletes it', (tester) async {
    await services.bundles.create(name: 'Base');
    await pumpCollections(tester);

    await tester.tap(find.text('Base'));
    await settle(tester);
    expect(find.text('No addons in this collection yet.'), findsOneWidget);

    await tester.tap(find.text('Add addon'));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Add addon'),
      ),
    );
    await settle(tester);

    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('master'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await settle(tester);
    expect(find.text('No addons in this collection yet.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);

    expect(find.text('No collections yet'), findsOneWidget);
    expect(find.text('Collection deleted'), findsOneWidget);
  });

  testWidgets('picker reports an unavailable catalog instead of no matches', (tester) async {
    catalog.result = const AddonCatalogResult(
      addons: [],
      freshness: CatalogFreshness.fresh,
    );
    await services.bundles.create(name: 'Base');
    await pumpCollections(tester);

    await tester.tap(find.text('Base'));
    await settle(tester);
    await tester.tap(find.text('Add addon'));
    await settle(tester);

    expect(find.text('Could not load the addon catalog.'), findsOneWidget);
    expect(find.text('No matching addons.'), findsNothing);
  });

  testWidgets('adds a custom addon to a collection and offers it on apply', (tester) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await services.bundles.create(name: 'Base');
    await pumpCollections(tester);

    Future<void> addCustom() async {
      await tester.tap(find.byTooltip('More ways to add'));
      await settle(tester);
      await tester.tap(find.text('Custom…'));
      await settle(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'https://github.com/owner/repo'),
        'https://github.com/owner/MyAddon',
      );
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Add addon'),
        ),
      );
      await settle(tester);
    }

    await addCustom();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.text('Repository  ·  https://github.com/owner/MyAddon  ·  main'),
      findsOneWidget,
    );

    await addCustom();
    expect(find.textContaining('already in this collection'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settle(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await settle(tester);
    expect(find.text('Install'), findsOneWidget);
    expect(find.text('Also install declared dependencies'), findsOneWidget);
  });
}
