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
import 'package:freecad_launcher/ui/addons/addons_view.dart';
import 'package:path/path.dart' as p;

import '../data/test_fixtures.dart';
import '../helpers/fake_addon_catalog.dart';
import '../helpers/fake_download.dart';

Addon _addon(
  String id, {
  required String description,
  List<String> tags = const [],
  Set<AddonContentType> content = const {AddonContentType.workbench},
  List<(String, String)> extraBranches = const [],
}) {
  AddonBranch branch(String gitRef, String displayName) {
    return AddonBranch(
      gitRef: gitRef,
      displayName: displayName,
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
        tags: tags,
        people: const [],
        content: content,
        requirements: '',
      ),
    );
  }

  return Addon(
    id: id,
    branches: [
      branch('master', 'master'),
      for (final (gitRef, displayName) in extraBranches) branch(gitRef, displayName),
    ],
  );
}

void main() {
  late Directory tempDirectory;
  late AppDatabase db;
  late AppServices services;
  late FakeAddonCatalog catalog;

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_addons_ui');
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
      addons: [
        _addon('A2plus', description: 'Assembly workbench', tags: ['assembly']),
        _addon(
          'MacroTool',
          description: 'Macro helper',
          tags: ['utility'],
          content: {AddonContentType.macro},
        ),
      ],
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

  Future<void> pumpAddons(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScope(
          services: services,
          child: const Scaffold(body: AddonsView()),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('renders the catalog grid and filters by search', (tester) async {
    await pumpAddons(tester);

    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('MacroTool'), findsOneWidget);
    expect(catalog.loads, 1);

    await tester.enterText(find.byType(TextField), 'assembly');
    await settle(tester);

    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('MacroTool'), findsNothing);
  });

  testWidgets('opens the addon detail with branches', (tester) async {
    await pumpAddons(tester);

    await tester.tap(find.text('A2plus'));
    await settle(tester);

    expect(find.text('Assembly workbench'), findsOneWidget);
    expect(find.text('Branches'), findsOneWidget);
    expect(find.text('master'), findsWidgets);
    expect(find.text('MIT'), findsOneWidget);
    expect(find.text('Create a profile first to install addons.'), findsOneWidget);
  });

  testWidgets('shows the catalog next to the selected addon on wide windows', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpAddons(tester);

    expect(find.byType(AddonDetailView), findsOneWidget);
    expect(tester.widget<AddonDetailView>(find.byType(AddonDetailView)).addonId, 'A2plus');
    expect(find.byTooltip('Back'), findsNothing);

    await tester.tap(find.text('MacroTool'));
    await settle(tester);

    expect(tester.widget<AddonDetailView>(find.byType(AddonDetailView)).addonId, 'MacroTool');
    expect(find.text('A2plus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resizing across the layout limit keeps the custom form', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpAddons(tester);
    await tester.tap(find.text('Custom'));
    await settle(tester);
    const url = 'https://github.com/owner/MyAddon';
    await tester.enterText(find.byType(TextField).first, url);

    for (final width in [700.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 800);
      await settle(tester);
      expect(find.text(url), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('another addon opens at the top of its detail', (tester) async {
    tester.view.physicalSize = const Size(1200, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpAddons(tester);
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find
              .descendant(of: find.byType(AddonDetailView), matching: find.byType(Scrollable))
              .first,
        )
        .position;
    position().jumpTo(position().maxScrollExtent);
    expect(position().pixels, greaterThan(0));

    await tester.tap(find.text('MacroTool'));
    await settle(tester);
    expect(position().pixels, 0);
  });

  testWidgets('selecting a branch updates the radio group immediately', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    catalog.result = AddonCatalogResult(
      addons: [
        _addon(
          'A2plus',
          description: 'Assembly workbench',
          extraBranches: [('dev', 'development')],
        ),
      ],
      freshness: CatalogFreshness.fresh,
    );
    await pumpAddons(tester);

    await tester.tap(find.text('A2plus'));
    await settle(tester);

    RadioGroup<String> group() =>
        tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>));
    expect(group().groupValue, 'master');

    await tester.ensureVisible(find.text('development'));
    await settle(tester);
    await tester.tap(find.text('development'));
    await settle(tester);

    expect(group().groupValue, 'dev');
    expect(services.addons.selectedBranches.value['A2plus'], 'dev');
  });

  testWidgets('keeps the search query after opening a detail and going back', (tester) async {
    await pumpAddons(tester);

    await tester.enterText(find.byType(TextField), 'assembly');
    await settle(tester);
    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('MacroTool'), findsNothing);

    await tester.tap(find.text('A2plus'));
    await settle(tester);
    expect(find.text('Branches'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await settle(tester);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'assembly');
    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('MacroTool'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(find.text('MacroTool'), findsOneWidget);
  });

  group('with an installed addon', () {
    setUp(() async {
      await db.buildsDao.save(sampleBuild());
      final profile = (await services.profilesRepository.create(
        name: 'Dev',
        buildId: 'build-1',
      )).valueOrNull!;
      await db.installedAddonsDao.save(
        sampleAddon(
          profileId: profile.id,
          addonId: 'A2plus',
          displayName: 'A2plus',
          version: '0.9.0',
        ),
      );
    });

    testWidgets('shows Update and Remove actions for an outdated addon', (tester) async {
      await pumpAddons(tester);
      await tester.tap(find.text('A2plus'));
      await settle(tester);

      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.text('A newer version is available in the catalog.'), findsOneWidget);
    });
  });

  testWidgets('multi-select filter menu toggles several filters', (tester) async {
    Future<void> tapMenuItem(String label) async {
      final item = find.ancestor(of: find.text(label), matching: find.byType(MenuItemButton));
      await tester.tap(item.hitTestable().first);
      await settle(tester);
    }

    Future<void> closeMenu() async {
      await tester.tap(find.byType(TextField));
      await settle(tester);
    }

    await pumpAddons(tester);

    await tester.tap(find.byIcon(Icons.filter_list));
    await settle(tester);
    await tapMenuItem('Workbench');
    await tapMenuItem('Macro');
    await closeMenu();

    expect(find.text('A2plus'), findsOneWidget);
    expect(find.text('MacroTool'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.filter_list));
    await settle(tester);
    await tapMenuItem('Workbench');
    await closeMenu();

    expect(find.text('A2plus'), findsNothing);
    expect(find.text('MacroTool'), findsOneWidget);
  });

  Future<void> openCustomTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpAddons(tester);
    await tester.tap(find.text('Custom'));
    await settle(tester);
  }

  testWidgets('custom tab shows one card with three source tabs', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());

    await openCustomTab(tester);

    expect(find.text('Repository'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);
    expect(find.text('Dev Link'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'https://github.com/owner/repo'), findsOneWidget);
    expect(find.byType(TabBar), findsNWidgets(2));
    expect(find.text('No custom addons'), findsOneWidget);
  });

  testWidgets('custom tab switches between the source forms', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());

    await openCustomTab(tester);

    await tester.tap(find.text('Archive'));
    await settle(tester);
    expect(find.text('Archive file:'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'https://github.com/owner/repo'), findsNothing);

    await tester.tap(find.text('Dev Link'));
    await settle(tester);
    expect(find.text('Local folder:'), findsOneWidget);
    expect(find.text('Archive file:'), findsNothing);
  });

  testWidgets('custom tab previews the resolved repository archive URL', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());

    await openCustomTab(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'https://github.com/owner/repo'),
      'https://github.com/owner/MyAddon',
    );
    await settle(tester);

    expect(find.text('Archive: https://github.com/owner/MyAddon/archive/main.zip'), findsOneWidget);
  });

  testWidgets('custom tab reports unsupported repository hosts', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());

    await openCustomTab(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'https://github.com/owner/repo'),
      'https://example.com/owner/repo',
    );
    await settle(tester);

    expect(find.text('Unsupported host; paste a direct archive URL'), findsOneWidget);
  });

  testWidgets('custom tab blocks installing an existing addon id', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await db.installedAddonsDao.save(
      sampleAddon(addonId: 'MyAddon', displayName: 'MyAddon', source: 'repo'),
    );

    await openCustomTab(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'https://github.com/owner/repo'),
      'https://github.com/owner/MyAddon',
    );
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Install').first);
    await settle(tester);

    expect(find.textContaining('remove it first'), findsOneWidget);
  });

  testWidgets('custom tab lists custom installs with their source', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await db.installedAddonsDao.save(
      sampleAddon(
        addonId: 'DevAddon',
        displayName: 'DevAddon',
        source: 'symlink',
        sourcePath: '/tmp/dev/DevAddon',
        version: '0.1.0',
      ),
    );

    await openCustomTab(tester);

    expect(find.text('DevAddon'), findsOneWidget);
    expect(find.textContaining('Dev link'), findsOneWidget);
    expect(find.byIcon(Icons.folder_open), findsWidgets);
  });

  testWidgets('custom tab offers installing an addon in another profile', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await db.profilesDao.save(sampleProfile(id: 'profile-2', name: 'Second'));
    await db.installedAddonsDao.save(
      sampleAddon(
        addonId: 'MyAddon',
        displayName: 'MyAddon',
        source: 'repo',
        sourceUrl: 'https://github.com/owner/MyAddon',
        gitRef: 'main',
      ),
    );

    await openCustomTab(tester);

    await tester.tap(find.byIcon(Icons.playlist_add));
    await settle(tester);

    expect(find.textContaining('in another profile'), findsWidgets);
    expect(find.text('Second'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Second'), findsNothing);
  });

  testWidgets('custom tab hides profiles that already have the addon', (tester) async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile());
    await db.installedAddonsDao.save(
      sampleAddon(
        addonId: 'MyAddon',
        displayName: 'MyAddon',
        source: 'repo',
        sourceUrl: 'https://github.com/owner/MyAddon',
        gitRef: 'main',
      ),
    );

    await openCustomTab(tester);

    await tester.tap(find.byIcon(Icons.playlist_add));
    await settle(tester);

    expect(find.text('This addon is already installed in every profile'), findsOneWidget);
  });
}
