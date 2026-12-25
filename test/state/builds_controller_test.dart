// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' show Value;
import 'package:freecad_launcher/core/result.dart';
import 'package:freecad_launcher/data/catalog/releases_catalog.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/domain/builds/asset_classifier.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/builds/freecad_version.dart';
import 'package:freecad_launcher/domain/builds/release_info.dart';
import 'package:freecad_launcher/domain/jobs/job_types.dart';
import 'package:freecad_launcher/platform/archive_extract.dart';
import 'package:freecad_launcher/platform/build_installer.dart';
import 'package:freecad_launcher/platform/checksum.dart';
import 'package:freecad_launcher/platform/downloader.dart';
import 'package:freecad_launcher/platform/paths.dart';
import 'package:freecad_launcher/platform/python_probe.dart';
import 'package:freecad_launcher/state/builds_controller.dart';
import 'package:freecad_launcher/state/jobs_controller.dart';
import 'package:path/path.dart' as p;

import '../data/test_fixtures.dart';
import '../helpers/fake_download.dart';
import '../helpers/fixtures.dart';
import '../helpers/test_database.dart';

class FakeReleasesCatalog implements ReleasesCatalog {
  ReleasesCatalogResult? nextResult;
  Object? error;
  int loads = 0;

  @override
  Duration get ttl => const Duration(hours: 6);

  @override
  int get maxPages => 5;

  @override
  Future<ReleasesCatalogResult> load({bool forceRefresh = false}) async {
    loads++;
    if (error != null) {
      throw error!;
    }
    return nextResult ??
        const ReleasesCatalogResult(releases: [], freshness: CatalogFreshness.fresh);
  }
}

class FakeInstaller implements BuildInstaller {
  final List<InstallRequest> requests = [];
  InstalledBuild result = const InstalledBuild(
    directory: '/data/builds/x',
    executablePath: '/data/builds/x/FreeCAD',
    sizeBytes: 100,
    pythonVersion: '3.11',
    pythonPath: '/data/builds/x/bin/python3.11',
  );
  Object? error;

  @override
  Future<InstalledBuild> install(InstallRequest request) async {
    if (error != null) {
      throw error!;
    }
    requests.add(request);
    request.onDetectingPython?.call();
    return result;
  }
}

class FakePythonProbe implements PythonProbe {
  final List<String> freeCadCalls = [];
  final List<String> interpreterCalls = [];
  PythonDetection fromFreeCadResult = const PythonDetection(reason: 'not detected');
  PythonDetection interpreterResult = const PythonDetection(reason: 'not detected');

  @override
  Future<PythonDetection> detect({
    required BuildKind kind,
    required String installDirectory,
    required String executablePath,
    String? knownVersion,
  }) async {
    return const PythonDetection(reason: 'unused');
  }

  @override
  Future<PythonDetection> detectFromFreeCad({required String executablePath}) async {
    freeCadCalls.add(executablePath);
    return fromFreeCadResult;
  }

  @override
  Future<PythonDetection> detectInterpreter({required String executablePath}) async {
    interpreterCalls.add(executablePath);
    return interpreterResult;
  }
}

void main() {
  late Directory tempDirectory;
  late AppPaths paths;
  late AppDatabase database;

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_builds_controller_test');
    paths = AppPaths(dataRoot: tempDirectory.path);
    database = createTestDatabase();
  });

  tearDown(() async {
    await database.close();
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  BuildCandidate candidate({
    String? expectedSha256,
    String? checksumUrl,
    String version = '1.1.3',
  }) {
    return BuildCandidate(
      versionLabel: version,
      channel: BuildChannel.stable,
      platform: BuildPlatform.linux,
      arch: BuildArch.x86_64,
      kind: BuildKind.appimage,
      assetName: 'FreeCAD_$version-Linux-x86_64-py311.AppImage',
      downloadUrl: 'https://example.invalid/$version.AppImage',
      sizeBytes: 1000,
      pythonVersion: '3.11',
      expectedSha256: expectedSha256,
      checksumUrl: checksumUrl,
      releaseNotesUrl: 'https://example.invalid/notes',
    );
  }

  BuildsController buildController({
    FakeDownloadSourceWithResponses? source,
    FakeInstaller? installer,
    FakeReleasesCatalog? catalog,
    PythonProbe? pythonProbe,
    JobsController? jobs,
    BuildPlatform platform = BuildPlatform.linux,
    String arch = BuildArch.x86_64,
  }) {
    final downloader = Downloader(
      source: source ??
          FakeDownloadSourceWithResponses(
            (uri) async => DownloadStream(
              bytes: bytesStream(utf8.encode('data')),
              contentLength: 4,
            ),
          ),
      cacheDirectory: paths.downloadsCacheDir,
    );
    return BuildsController(
      database: database,
      catalog: catalog ?? FakeReleasesCatalog(),
      downloader: downloader,
      installer: installer ?? FakeInstaller(),
      paths: paths,
      platform: platform,
      arch: arch,
      pythonProbe: pythonProbe,
      jobs: jobs,
      clock: () => DateTime.utc(2026, 9, 18),
    );
  }

  List<ReleaseInfo> fixtureReleases(List<String> fixtures) {
    return [
      for (final fixture in fixtures)
        ...parseReleasesJson(loadFixture(fixture)),
    ];
  }

  String weeklyTag(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return 'weekly-${date.year}.${two(date.month)}.${two(date.day)}';
  }

  ReleaseInfo weeklyRelease(DateTime date) {
    final tag = weeklyTag(date);
    return ReleaseInfo(
      tagName: tag,
      prerelease: true,
      htmlUrl: 'https://example.invalid/$tag',
      assets: [
        ReleaseAsset(
          name: 'FreeCAD_$tag-Linux-x86_64.AppImage',
          downloadUrl: 'https://example.invalid/$tag.AppImage',
        ),
        ReleaseAsset(
          name: 'FreeCAD_$tag-Linux-x86_64.AppImage-SHA256.txt',
          downloadUrl: 'https://example.invalid/$tag.AppImage-SHA256.txt',
        ),
      ],
    );
  }

  ReleaseInfo versionRelease(String tag, List<String> assetNames) {
    return ReleaseInfo(
      tagName: tag,
      prerelease: false,
      htmlUrl: 'https://example.invalid/$tag',
      assets: [
        for (final name in assetNames)
          ReleaseAsset(name: name, downloadUrl: 'https://example.invalid/$name'),
      ],
    );
  }

  test('start mirrors installed builds from the database', () async {
    final controller = buildController();
    controller.start();

    await database.buildsDao.save(sampleBuild());
    await Future<void>.delayed(Duration.zero);

    expect(controller.installedBuilds.value, hasLength(1));
    expect(controller.installedBuilds.value.single.id, 'build-1');
    controller.dispose();
  });

  test('loadCatalog keeps stable candidates for host platform and arch', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases([
          'github_releases_1.1.3.json',
          'github_releases_1.0.2.json',
          'github_releases_weekly.json',
        ]),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    final candidates = controller.availableBuilds.value;
    expect(candidates, hasLength(1));
    expect(candidates.single.versionLabel, '1.1.3');
    expect(candidates.single.platform, BuildPlatform.linux);
    expect(candidates.single.arch, BuildArch.x86_64);
    expect(controller.catalogFreshness.value, CatalogFreshness.refreshed);
  });

  test('loadCatalog separates dated weekly candidates and skips the rolling tag', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases([
          'github_releases_1.1.3.json',
          'github_releases_weekly.json',
          'github_releases_weekly_2026.09.23.json',
          'github_releases_weeklies_rolling.json',
        ]),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(
      controller.availableBuilds.value.map((candidate) => candidate.versionLabel),
      ['1.1.3'],
    );
    final weekly = controller.weeklyBuilds.value;
    expect(
      weekly.map((candidate) => candidate.versionLabel),
      ['weekly-2026.09.23', 'weekly-2026.09.16'],
    );
    expect(
      weekly.every(
        (candidate) =>
            candidate.channel == BuildChannel.weekly &&
            candidate.platform == BuildPlatform.linux &&
            candidate.arch == BuildArch.x86_64 &&
            candidate.weekly != null,
      ),
      isTrue,
    );
    controller.dispose();
  });

  test('loadCatalog separates release candidates from stable builds', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases([
          'github_releases_1.1.3.json',
          'github_releases_26.3rc1.json',
        ]),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(
      controller.availableBuilds.value.map((candidate) => candidate.versionLabel),
      ['1.1.3'],
    );
    final rc = controller.rcBuilds.value;
    expect(rc, hasLength(1));
    expect(rc.single.versionLabel, '26.3rc1');
    expect(rc.single.channel, BuildChannel.rc);
    expect(rc.single.version!.isPrerelease, isTrue);
    expect(rc.single.platform, BuildPlatform.linux);
    expect(rc.single.arch, BuildArch.x86_64);
    controller.dispose();
  });

  test('loadCatalog derives the stable line and collects legacy candidates', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases([
          'github_releases_1.1.3.json',
          'github_releases_1.0.2.json',
          'github_releases_26.3rc1.json',
        ]),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(
      controller.derivedStableLine.value,
      const FreeCadVersion(1, 1),
      reason: 'RC tags never define the line',
    );
    expect(
      controller.availableBuilds.value.map((candidate) => candidate.versionLabel),
      ['1.1.3'],
    );
    final legacy = controller.legacyBuilds.value;
    expect(legacy, hasLength(1));
    expect(legacy.single.versionLabel, '1.0.2');
    expect(legacy.single.channel, BuildChannel.legacy);
    expect(legacy.single.id, startsWith('legacy:1.0.2'));
    expect(legacy.single.platform, BuildPlatform.linux);
    expect(legacy.single.arch, BuildArch.x86_64);
    controller.dispose();
  });

  test('a 26.3 stable defines the line and reclassifies 1.1 candidates as legacy', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: [
          ...fixtureReleases(['github_releases_1.1.3.json']),
          versionRelease('26.3', ['FreeCAD_26.3-Linux-x86_64-py311.AppImage']),
        ],
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(controller.derivedStableLine.value, const FreeCadVersion(26, 3));
    expect(
      controller.availableBuilds.value.map((candidate) => candidate.versionLabel),
      ['26.3'],
    );
    expect(
      controller.legacyBuilds.value.map((candidate) => candidate.versionLabel),
      ['1.1.3'],
    );
    controller.dispose();
  });

  test('loadCatalog dedupes 26.3 and 26.3.0 into one canonical candidate', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: [
          versionRelease('26.3.0', ['FreeCAD_26.3.0-Linux-x86_64-py311.AppImage']),
          versionRelease('26.3', ['FreeCAD_26.3-Linux-x86_64-py311.AppImage']),
        ],
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    final stable = controller.availableBuilds.value;
    expect(stable, hasLength(1));
    expect(stable.single.versionLabel, '26.3');
    controller.dispose();
  });

  test('loadCatalog heals installed stable builds below the derived line to legacy', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: [
          ...fixtureReleases(['github_releases_1.1.3.json']),
          versionRelease('26.3', ['FreeCAD_26.3-Linux-x86_64-py311.AppImage']),
        ],
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);
    const id = 'stable:1.1.3:linux:x86_64';
    await database.buildsDao.save(sampleBuild(id: id, version: '1.1.3'));

    await controller.loadCatalog();

    final stored = (await database.buildsDao.getById(id))!;
    expect(stored.channel, BuildChannel.legacy);
    expect(stored.id, id, reason: 'the row id and on-disk paths never change');
    expect(stored.updatedAt, DateTime.utc(2026, 9, 18));
  });

  test('loadCatalog leaves installs on the derived line classified as stable', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases(['github_releases_1.1.3.json', 'github_releases_1.0.2.json']),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);
    await database.buildsDao.save(sampleBuild(id: 'stable:1.1.3:linux:x86_64', version: '1.1.3'));

    await controller.loadCatalog();

    final stored = (await database.buildsDao.getById('stable:1.1.3:linux:x86_64'))!;
    expect(stored.channel, BuildChannel.stable);
    expect(stored.updatedAt, DateTime.utc(2026, 9, 18, 10));
  });

  test('isInstalled matches a reclassified release across stable and legacy', () async {
    final controller = buildController();
    controller.start();
    await database.buildsDao.save(sampleBuild(id: 'stable:1.1.3:linux:x86_64', version: '1.1.3'));
    await Future<void>.delayed(Duration.zero);

    BuildCandidate reclassified(String version) => BuildCandidate(
      versionLabel: version,
      channel: BuildChannel.legacy,
      platform: BuildPlatform.linux,
      arch: BuildArch.x86_64,
      kind: BuildKind.appimage,
      assetName: 'FreeCAD_$version-Linux-x86_64-py311.AppImage',
      downloadUrl: 'https://example.invalid/$version.AppImage',
      sizeBytes: 1000,
      version: FreeCadVersion.tryParse(version),
    );

    expect(controller.isInstalled(reclassified('1.1.3')), isTrue);
    expect(controller.isInstalled(reclassified('1.1.4')), isFalse);
    controller.dispose();
  });

  test('install stores an rc candidate under its channel and tag label', () async {
    final controller = buildController();
    final rc = BuildCandidate(
      versionLabel: '26.3rc1',
      channel: BuildChannel.rc,
      platform: BuildPlatform.linux,
      arch: BuildArch.x86_64,
      kind: BuildKind.appimage,
      assetName: 'FreeCAD_26.3rc1-Linux-x86_64.AppImage',
      downloadUrl: 'https://example.invalid/FreeCAD_26.3rc1-Linux-x86_64.AppImage',
      sizeBytes: 1000,
      version: FreeCadVersion.tryParse('26.3rc1'),
    );

    final result = await controller.install(rc);

    expect(result.isOk, isTrue);
    final stored = await database.buildsDao.getById(rc.id);
    expect(stored, isNotNull);
    expect(stored!.channel, BuildChannel.rc);
    expect(stored.version, '26.3rc1');
    controller.dispose();
  });

  test('install stores a legacy candidate under its channel and tag label', () async {
    final controller = buildController();
    final legacy = BuildCandidate(
      versionLabel: '1.0.2',
      channel: BuildChannel.legacy,
      platform: BuildPlatform.linux,
      arch: BuildArch.x86_64,
      kind: BuildKind.appimage,
      assetName: 'FreeCAD_1.0.2-conda-Linux-x86_64-py311.AppImage',
      downloadUrl: 'https://example.invalid/FreeCAD_1.0.2-conda-Linux-x86_64-py311.AppImage',
      sizeBytes: 1000,
      version: FreeCadVersion.tryParse('1.0.2'),
    );

    final result = await controller.install(legacy);

    expect(result.isOk, isTrue);
    final stored = await database.buildsDao.getById(legacy.id);
    expect(stored, isNotNull);
    expect(stored!.channel, BuildChannel.legacy);
    expect(stored.version, '1.0.2');
    expect(legacy.id, startsWith('legacy:1.0.2'));
    controller.dispose();
  });

  test('loadCatalog picks one macOS weekly candidate per release', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases(['github_releases_weekly.json']),
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(
      catalog: catalog,
      platform: BuildPlatform.macos,
      arch: BuildArch.arm64,
    );

    await controller.loadCatalog();

    final weekly = controller.weeklyBuilds.value;
    expect(weekly, hasLength(1));
    expect(weekly.single.assetName, 'FreeCAD_weekly-2026.09.16-macOS15-arm64.dmg');
    controller.dispose();
  });

  test('loadCatalog caps the weekly list at the 52 newest builds', () async {
    final base = DateTime.utc(2026, 9, 30);
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: [
          for (var index = 0; index < 60; index++)
            weeklyRelease(base.subtract(Duration(days: 7 * index))),
        ],
        freshness: CatalogFreshness.refreshed,
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    final weekly = controller.weeklyBuilds.value;
    expect(weekly, hasLength(BuildsController.weeklyBuildLimit));
    expect(weekly.first.versionLabel, weeklyTag(base));
    expect(
      weekly.last.versionLabel,
      weeklyTag(base.subtract(const Duration(days: 7 * 51))),
    );
    controller.dispose();
  });

  test('install stores a weekly candidate under its channel and tag label', () async {
    final installer = FakeInstaller();
    final controller = buildController(installer: installer);
    final weekly = BuildCandidate(
      versionLabel: 'weekly-2026.09.23',
      channel: BuildChannel.weekly,
      platform: BuildPlatform.linux,
      arch: BuildArch.x86_64,
      kind: BuildKind.appimage,
      assetName: 'FreeCAD_weekly-2026.09.23-Linux-x86_64.AppImage',
      downloadUrl: 'https://example.invalid/FreeCAD_weekly-2026.09.23-Linux-x86_64.AppImage',
      sizeBytes: 1000,
      weekly: WeeklyVersion.tryParse('weekly-2026.09.23'),
    );

    final result = await controller.install(weekly);

    expect(result.isOk, isTrue);
    final stored = await database.buildsDao.getById(weekly.id);
    expect(stored, isNotNull);
    expect(stored!.channel, BuildChannel.weekly);
    expect(stored.version, 'weekly-2026.09.23');
    expect(installer.requests, hasLength(1));
    controller.dispose();
  });

  test('loadCatalog surfaces stale catalogs', () async {
    final catalog = FakeReleasesCatalog()
      ..nextResult = ReleasesCatalogResult(
        releases: fixtureReleases(['github_releases_1.1.3.json']),
        freshness: CatalogFreshness.stale,
        error: const SocketException('offline'),
      );
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(controller.catalogFreshness.value, CatalogFreshness.stale);
    expect(controller.catalogError.value, isNull);
    expect(controller.availableBuilds.value, isNotEmpty);
  });

  test('loadCatalog records errors', () async {
    final catalog = FakeReleasesCatalog()..error = const CatalogUnavailableException('offline');
    final controller = buildController(catalog: catalog);

    await controller.loadCatalog();

    expect(controller.catalogError.value, isNotNull);
    expect(controller.loadingCatalog.value, isFalse);
    expect(controller.availableBuilds.value, isEmpty);
  });

  test('install downloads, installs and stores the build', () async {
    final installer = FakeInstaller();
    final controller = buildController(installer: installer);
    final buildCandidate = candidate();

    final result = await controller.install(buildCandidate);

    expect(result, isA<Ok<Build>>());
    expect(installer.requests, hasLength(1));
    expect(installer.requests.single.kind, BuildKind.appimage);
    expect(installer.requests.single.pythonVersionHint, '3.11');

    final stored = await database.buildsDao.getById(buildCandidate.id);
    expect(stored, isNotNull);
    expect(stored!.version, '1.1.3');
    expect(stored.localPath, '/data/builds/x/FreeCAD');
    expect(stored.pythonVersion, '3.11');
    expect(stored.verified, isFalse);
    expect(stored.installedAt, DateTime.utc(2026, 9, 18));
    expect(controller.installProgress.value, isEmpty);
    expect(controller.installErrors.value, isEmpty);
  });

  test('install runs as a job and stays retryable', () async {
    final jobs = JobsController();
    final installer = FakeInstaller();
    final controller = buildController(installer: installer, jobs: jobs);

    final result = await controller.install(candidate());

    expect(result, isA<Ok<Build>>());
    final job = jobs.jobs.value.single;
    expect(job.state, JobState.completed);
    expect(job.label, contains('1.1.3'));
    expect(job.fraction, 1);
    expect(jobs.canRetry(job.id), isTrue);
    expect(jobs.activeJobs, isEmpty);
    jobs.dispose();
    controller.dispose();
  });

  test('install failures mark the job as failed', () async {
    final jobs = JobsController();
    final installer = FakeInstaller()..error = StateError('disk full');
    final controller = buildController(installer: installer, jobs: jobs);

    final result = await controller.install(candidate());

    expect(result, isA<Err<Build>>());
    final job = jobs.jobs.value.single;
    expect(job.state, JobState.failed);
    expect(job.error, contains('disk full'));
    expect(job.logPath, isNotNull);
    expect(File(job.logPath!).readAsStringSync(), contains('disk full'));
    jobs.dispose();
    controller.dispose();
  });

  test('cancelling an install job aborts the download and cleans up', () async {
    final jobs = JobsController();
    final chunks = StreamController<List<int>>();
    final source = FakeDownloadSourceWithResponses(
      (uri) async => DownloadStream(bytes: chunks.stream, contentLength: 8192),
    );
    final controller = buildController(source: source, jobs: jobs);

    final installFuture = controller.install(candidate());
    await pumpEventQueue();
    chunks.add(List<int>.filled(4096, 1));
    await pumpEventQueue();

    jobs.cancel(jobs.jobs.value.single.id);
    chunks.add(List<int>.filled(4096, 2));
    await chunks.close();

    final result = await installFuture;
    expect(result, isA<Err<Build>>());
    expect(jobs.jobs.value.single.state, JobState.cancelled);
    final downloads = Directory(paths.downloadsCacheDir);
    final leftovers =
        downloads.existsSync() ? downloads.listSync().whereType<File>().toList() : <File>[];
    expect(leftovers, isEmpty);
    expect(await database.buildsDao.getById(candidate().id), isNull);
    jobs.dispose();
    controller.dispose();
  });

  test('install verifies the download against the catalog digest', () async {
    final data = utf8.encode('data');
    final expected = sha256OfBytes(data);
    final source = FakeDownloadSourceWithResponses(
      (uri) async => DownloadStream(bytes: bytesStream(data), contentLength: data.length),
    );
    final installer = FakeInstaller();
    final controller = buildController(source: source, installer: installer);

    final result = await controller.install(candidate(expectedSha256: expected));

    expect(result, isA<Ok<Build>>());
    final stored = await database.buildsDao.getById(candidate().id);
    expect(stored!.verified, isTrue);
    expect(stored.sha256, expected);
  });

  test('install falls back to the SHA256 sidecar when the release has no digest', () async {
    final data = utf8.encode('data');
    final expected = sha256OfBytes(data);
    final source = FakeDownloadSourceWithResponses((uri) async {
      if (uri.path.endsWith('-SHA256.txt')) {
        return DownloadStream(
          bytes: bytesStream(utf8.encode('$expected  FreeCAD.AppImage\n')),
          contentLength: expected.length,
        );
      }
      return DownloadStream(bytes: bytesStream(data), contentLength: data.length);
    });
    final installer = FakeInstaller();
    final controller = buildController(source: source, installer: installer);

    final result = await controller.install(
      candidate(checksumUrl: 'https://example.invalid/FreeCAD.AppImage-SHA256.txt'),
    );

    expect(result, isA<Ok<Build>>());
    final stored = await database.buildsDao.getById(candidate().id);
    expect(stored!.verified, isTrue);
    expect(stored.sha256, expected);
  });

  test('install without a digest records no hash and stays unverified', () async {
    final data = utf8.encode('data');
    final source = FakeDownloadSourceWithResponses(
      (uri) async => DownloadStream(bytes: bytesStream(data), contentLength: data.length),
    );
    final controller = buildController(source: source);

    final result = await controller.install(candidate());

    expect(result, isA<Ok<Build>>());
    final stored = await database.buildsDao.getById(candidate().id);
    expect(stored!.verified, isFalse);
    expect(stored.sha256, isNull);
  });

  test('reports downloaded bytes and totals in install progress', () async {
    final data = utf8.encode('data');
    final source = FakeDownloadSourceWithResponses(
      (uri) async => DownloadStream(bytes: bytesStream(data), contentLength: data.length),
    );
    final controller = buildController(source: source);
    final buildId = candidate().id;
    final seen = <InstallProgress>[];
    final dispose = controller.installProgress.subscribe((progressByBuild) {
      final entry = progressByBuild[buildId];
      if (entry != null) {
        seen.add(entry);
      }
    });

    await controller.install(candidate());
    dispose();

    expect(
      seen.any(
        (progress) =>
            progress.receivedBytes == data.length && progress.totalBytes == data.length,
      ),
      isTrue,
    );
  });

  test('install records failures without storing anything', () async {
    final installer = FakeInstaller()..error = const ArchiveExtractionException('boom');
    final controller = buildController(installer: installer);
    final buildCandidate = candidate();

    final result = await controller.install(buildCandidate);

    expect(result, isA<Err<Build>>());
    expect(controller.installErrors.value.containsKey(buildCandidate.id), isTrue);
    expect(controller.installProgress.value, isEmpty);
    expect(await database.buildsDao.getById(buildCandidate.id), isNull);
  });

  test('install writes a log file with the failure cause', () async {
    final installer = FakeInstaller()..error = const ArchiveExtractionException('boom');
    final controller = buildController(installer: installer);
    final buildCandidate = candidate();

    await controller.install(buildCandidate);

    final logs = Directory(paths.logsDir).listSync().whereType<File>().toList();
    expect(logs, hasLength(1));
    final content = logs.single.readAsStringSync();
    expect(content, contains('build: ${buildCandidate.id}'));
    expect(content, contains('ERROR'));
    expect(content, contains('boom'));
    controller.dispose();
  });

  test('remove deletes the database row and the build directory', () async {
    final buildDirectory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
    File(p.join(buildDirectory.path, 'FreeCAD.AppImage')).writeAsStringSync('');
    await database.buildsDao.save(sampleBuild(id: 'build-1'));
    final controller = buildController();

    final result = await controller.remove('build-1');

    expect(result.isOk, isTrue);
    expect(await database.buildsDao.getById('build-1'), isNull);
    expect(buildDirectory.existsSync(), isFalse);
  });

  test('legacy unsanitized build directories are still resolved', () async {
    if (Platform.isWindows) {
      return;
    }
    const id = 'stable:1.1.3:linux:x86_64';
    final legacyDirectory = Directory(p.join(paths.buildsDir, id))..createSync(recursive: true);
    final executable = File(p.join(legacyDirectory.path, 'FreeCAD.AppImage'))
      ..writeAsStringSync('binary');
    await database.buildsDao.save(
      sampleBuild(id: id, localPath: executable.path, status: BuildStatus.installed),
    );
    final controller = buildController();

    await controller.reconcile();

    final stored = await database.buildsDao.getById(id);
    expect(stored!.status, BuildStatus.installed);

    final result = await controller.remove(id);
    expect(result.isOk, isTrue);
    expect(legacyDirectory.existsSync(), isFalse);
    controller.dispose();
  });

  test('remove is blocked while profiles use the build', () async {
    final buildDirectory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
    await database.buildsDao.save(sampleBuild(id: 'build-1'));
    await database.profilesDao.save(sampleProfile(buildId: 'build-1'));
    final controller = buildController();

    final result = await controller.remove('build-1');

    expect(result.isErr, isTrue);
    expect(result.errorOrNull!.message, contains('used by 1 profile'));
    expect(await database.buildsDao.getById('build-1'), isNotNull);
    expect(buildDirectory.existsSync(), isTrue);
  });

  test('verify confirms a matching AppImage hash', () async {
    final buildDirectory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
    final executable = File(p.join(buildDirectory.path, 'FreeCAD.AppImage'))
      ..writeAsStringSync('data');
    await database.buildsDao.save(
      sampleBuild(id: 'build-1').copyWith(
        localPath: executable.path,
        sha256: Value(sha256OfBytes(utf8.encode('data'))),
      ),
    );
    final controller = buildController();

    final result = await controller.verify('build-1');

    expect(result.valueOrNull, BuildStatus.installed);
    final stored = (await database.buildsDao.getById('build-1'))!;
    expect(stored.verified, isTrue);
    expect(stored.status, BuildStatus.installed);
  });

  test('verify marks a hash mismatch as broken', () async {
    final buildDirectory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
    final executable = File(p.join(buildDirectory.path, 'FreeCAD.AppImage'))
      ..writeAsStringSync('tampered');
    await database.buildsDao.save(
      sampleBuild(id: 'build-1').copyWith(
        localPath: executable.path,
        sha256: Value(sha256OfBytes(utf8.encode('data'))),
      ),
    );
    final controller = buildController();

    final result = await controller.verify('build-1');

    expect(result.valueOrNull, BuildStatus.broken);
    expect((await database.buildsDao.getById('build-1'))!.verified, isFalse);
  });

  test('verify marks missing files', () async {
    await database.buildsDao.save(sampleBuild(id: 'build-1'));
    final controller = buildController();

    final result = await controller.verify('build-1');

    expect(result.valueOrNull, BuildStatus.missing);
  });

  test('reconcile marks missing and broken builds', () async {
    final buildDirectory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
    final executable = File(p.join(buildDirectory.path, 'FreeCAD.AppImage'))
      ..writeAsStringSync('');
    await database.buildsDao.save(
      sampleBuild(id: 'build-1').copyWith(localPath: executable.path),
    );
    await database.buildsDao.save(
      sampleBuild(id: 'build-2', version: '1.1.4').copyWith(
        localPath: p.join(paths.buildDir('build-2'), 'FreeCAD.AppImage'),
      ),
    );
    final controller = buildController();

    await controller.reconcile();
    expect((await database.buildsDao.getById('build-1'))!.status, BuildStatus.installed);
    expect((await database.buildsDao.getById('build-2'))!.status, BuildStatus.missing);

    executable.deleteSync();
    await controller.reconcile();
    expect((await database.buildsDao.getById('build-1'))!.status, BuildStatus.broken);
  });

  test('reconcile keeps a failed verification until verify clears it', () async {
    Directory(paths.buildDir('build-1')).createSync(recursive: true);
    final executable = File(p.join(paths.buildDir('build-1'), 'FreeCAD.AppImage'))
      ..writeAsStringSync('corrupt');
    await database.buildsDao.save(
      sampleBuild(id: 'build-1', localPath: executable.path).copyWith(
        sha256: Value(sha256OfBytes(utf8.encode('data'))),
      ),
    );
    final controller = buildController();
    Future<BuildStatus> status() async => (await database.buildsDao.getById('build-1'))!.status;

    await controller.verify('build-1');
    await controller.reconcile();
    expect(await status(), BuildStatus.broken);

    executable.writeAsStringSync('data');
    await controller.verify('build-1');
    expect(await status(), BuildStatus.installed);
    controller.dispose();
  });

  test(
    'remove keeps the entry when the files cannot be deleted',
    skip: Platform.isLinux ? null : 'relies on Linux directory permissions',
    () async {
      final directory = Directory(paths.buildDir('build-1'))..createSync(recursive: true);
      File(p.join(directory.path, 'FreeCAD.AppImage')).writeAsStringSync('data');
      await database.buildsDao.save(sampleBuild(id: 'build-1'));
      Process.runSync('chmod', ['500', directory.path]);
      addTearDown(() => Process.runSync('chmod', ['700', directory.path]));
      final controller = buildController();

      final result = await controller.remove('build-1');

      expect('${result.errorOrNull}', contains('Could not delete the build files'));
      expect(await database.buildsDao.getById('build-1'), isNotNull);
      controller.dispose();
    },
  );

  test('imports a local AppImage without hashing when no checksum is given', () async {
    final sourceFile = File(p.join(tempDirectory.path, 'MyBuild.AppImage'))
      ..writeAsStringSync('data');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', sourceFile.path]);
    }
    final installer = FakeInstaller();
    final controller = buildController(
      installer: installer,
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final result = await controller.importCustom(
      source: sourceFile.path,
      versionLabel: 'My Build',
      kind: BuildKind.appimage,
    );

    expect(result.isOk, isTrue);
    final build = result.valueOrNull!;
    expect(build.channel, BuildChannel.custom);
    expect(build.version, 'My Build');
    expect(build.kind, BuildKind.appimage);
    expect(build.localPath, '/data/builds/x/FreeCAD');
    expect(build.sha256, isNull);
    expect(build.verified, isFalse);
    expect(installer.requests, hasLength(1));
    expect(installer.requests.single.referenceInPlace, isTrue);
    expect(await database.buildsDao.getById(build.id), isNotNull);
  });

  test('hashes and verifies a local AppImage only when a checksum is given', () async {
    final data = utf8.encode('data');
    final sourceFile = File(p.join(tempDirectory.path, 'MyBuild.AppImage'))
      ..writeAsStringSync('data');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', sourceFile.path]);
    }
    final controller = buildController(
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final result = await controller.importCustom(
      source: sourceFile.path,
      sha256: sha256OfBytes(data),
      kind: BuildKind.appimage,
    );

    expect(result.isOk, isTrue);
    expect(result.valueOrNull!.sha256, sha256OfBytes(data));
    expect(result.valueOrNull!.verified, isTrue);
  });

  test('rejects a local AppImage with a wrong checksum', () async {
    final sourceFile = File(p.join(tempDirectory.path, 'MyBuild.AppImage'))
      ..writeAsStringSync('data');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', sourceFile.path]);
    }
    final controller = buildController(
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final result = await controller.importCustom(
      source: sourceFile.path,
      sha256: sha256OfBytes(utf8.encode('other')),
    );

    expect(result.isErr, isTrue);
    expect(await database.buildsDao.getAll(), isEmpty);
  });

  test('reports hashing, installing and detecting stages for a local import', () async {
    final data = utf8.encode('data');
    final sourceFile = File(p.join(tempDirectory.path, 'MyBuild.AppImage'))
      ..writeAsStringSync('data');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', sourceFile.path]);
    }
    final probe = FakePythonProbe()
      ..fromFreeCadResult = const PythonDetection(
        python: BundledPython(executablePath: '/opt/python3.11', version: '3.11'),
      );
    final controller = buildController(
      installer: FakeInstaller(),
      pythonProbe: probe,
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );
    final stages = <InstallStage>[];
    final dispose = controller.installProgress.subscribe((progressByBuild) {
      for (final entry in progressByBuild.entries) {
        if (entry.key.startsWith('custom:')) {
          if (stages.isEmpty || stages.last != entry.value.stage) {
            stages.add(entry.value.stage);
          }
        }
      }
    });

    await controller.importCustom(source: sourceFile.path, sha256: sha256OfBytes(data));
    dispose();

    expect(
      stages,
      containsAllInOrder([
        InstallStage.hashing,
        InstallStage.installing,
        InstallStage.detectingPython,
      ]),
    );
  });

  test('downloads a URL AppImage as a managed copy', () async {
    final installer = FakeInstaller();
    final controller = buildController(installer: installer);

    final result = await controller.importCustom(
      source: 'https://example.invalid/MyBuild.AppImage',
      fileName: 'MyBuild.AppImage',
      kind: BuildKind.appimage,
    );

    expect(result.isOk, isTrue);
    expect(installer.requests.single.referenceInPlace, isFalse);
  });

  test('rejects a non-executable local AppImage', () async {
    if (Platform.isWindows) {
      return;
    }
    final sourceFile = File(p.join(tempDirectory.path, 'MyBuild.AppImage'))
      ..writeAsStringSync('data');
    Process.runSync('chmod', ['644', sourceFile.path]);
    final controller = buildController();

    final result = await controller.importCustom(source: sourceFile.path);

    expect(result.isErr, isTrue);
    expect('${result.errorOrNull}', contains('not executable'));
    expect(await database.buildsDao.getAll(), isEmpty);
  });

  test('imports a URL archive with a checksum', () async {
    final data = utf8.encode('data');
    final expected = sha256OfBytes(data);
    final source = FakeDownloadSourceWithResponses(
      (uri) async => DownloadStream(bytes: bytesStream(data), contentLength: data.length),
    );
    final installer = FakeInstaller();
    final controller = buildController(
      source: source,
      installer: installer,
      platform: BuildPlatform.windows,
    );

    final result = await controller.importCustom(
      source: 'https://example.invalid/FreeCAD.7z',
      fileName: 'FreeCAD.7z',
      sha256: expected,
      kind: BuildKind.archive,
    );

    expect(result.isOk, isTrue);
    expect(source.requests.single.toString(), 'https://example.invalid/FreeCAD.7z');
    expect(result.valueOrNull!.sourceUrl, 'https://example.invalid/FreeCAD.7z');
    expect(result.valueOrNull!.verified, isTrue);
    expect(installer.requests.single.archivePath, p.join(paths.downloadsCacheDir, 'FreeCAD.7z'));
  });

  test('refuses archives outside Windows before downloading them', () async {
    for (final platform in [BuildPlatform.linux, BuildPlatform.macos]) {
      final source = FakeDownloadSourceWithResponses(
        (uri) async => throw StateError('no download'),
      );
      final controller = buildController(source: source, platform: platform);

      final result = await controller.importCustom(
        source: 'https://example.invalid/FreeCAD.tar.gz',
      );

      expect('${result.errorOrNull}', contains('only be imported on Windows'));
      expect(source.requests, isEmpty);
      expect(await database.buildsDao.getAll(), isEmpty);
      controller.dispose();
    }
  });

  test('registers a custom executable without installing', () async {
    final executable = File(p.join(tempDirectory.path, 'my-freecad'))..writeAsStringSync('bin');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', executable.path]);
    }
    final installer = FakeInstaller();
    final controller = buildController(
      installer: installer,
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final result = await controller.importCustom(source: executable.path);

    expect(result.isOk, isTrue);
    expect(result.valueOrNull!.kind, BuildKind.custom);
    expect(result.valueOrNull!.localPath, executable.path);
    expect(result.valueOrNull!.verified, isFalse);
    expect(installer.requests, isEmpty);
  });

  test('re-importing the same custom file updates the existing build', () async {
    final executable = File(p.join(tempDirectory.path, 'my-freecad'))..writeAsStringSync('bin');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', executable.path]);
    }
    final controller = buildController(
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final first = await controller.importCustom(source: executable.path);
    expect(first.isOk, isTrue);

    final second = await controller.importCustom(source: executable.path);

    expect(second.isOk, isTrue);
    expect(second.valueOrNull!.id, first.valueOrNull!.id);
    expect(await database.buildsDao.getAll(), hasLength(1));
  });

  test('detects Python for a custom executable and references it in place', () async {
    final executable = File(p.join(tempDirectory.path, 'FreeCAD'))
      ..writeAsStringSync('bin');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', executable.path]);
    }
    final probe = FakePythonProbe()
      ..fromFreeCadResult = const PythonDetection(
        python: BundledPython(
          executablePath: '/opt/freecad/bin/python3.11',
          version: '3.11',
        ),
      );
    final controller = buildController(
      pythonProbe: probe,
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );

    final result = await controller.importCustom(source: executable.path);

    expect(result.isOk, isTrue);
    final build = result.valueOrNull!;
    expect(build.localPath, executable.path);
    expect(build.pythonVersion, '3.11');
    expect(build.pythonPath, '/opt/freecad/bin/python3.11');
    expect(probe.freeCadCalls, [executable.path]);
    expect(Directory(p.join(paths.buildsDir, build.id)).existsSync(), isFalse);
  });

  test('rejects a custom executable without the executable bit', () async {
    if (Platform.isWindows) {
      return;
    }
    final executable = File(p.join(tempDirectory.path, 'not-executable'))
      ..writeAsStringSync('bin');
    Process.runSync('chmod', ['644', executable.path]);
    final controller = buildController();

    final result = await controller.importCustom(source: executable.path);

    expect(result.isErr, isTrue);
    expect('${result.errorOrNull}', contains('not executable'));
    expect(await database.buildsDao.getAll(), isEmpty);
  });

  test('rejects a directory as a custom executable', () async {
    final directory = Directory(p.join(tempDirectory.path, 'some-dir'))..createSync();
    final controller = buildController();

    final result = await controller.importCustom(source: directory.path);

    expect(result.isErr, isTrue);
    expect('${result.errorOrNull}', contains('Not an executable file'));
  });

  test('setCustomPython probes the interpreter and stores it', () async {
    final executable = File(p.join(tempDirectory.path, 'FreeCAD'))
      ..writeAsStringSync('bin');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['755', executable.path]);
    }
    final probe = FakePythonProbe();
    final controller = buildController(
      pythonProbe: probe,
      platform: Platform.isWindows ? BuildPlatform.windows : BuildPlatform.linux,
    );
    final imported = await controller.importCustom(source: executable.path);
    expect(imported.isOk, isTrue);
    final build = imported.valueOrNull!;
    expect(build.pythonVersion, isNull);

    final pythonFile = File(p.join(tempDirectory.path, 'python3'))..createSync();
    probe.interpreterResult = PythonDetection(
      python: BundledPython(executablePath: pythonFile.path, version: '3.11'),
    );
    final result = await controller.setCustomPython(
      buildId: build.id,
      pythonExecutable: pythonFile.path,
    );

    expect(result.isOk, isTrue);
    expect(result.valueOrNull!.pythonVersion, '3.11');
    expect(result.valueOrNull!.pythonPath, pythonFile.path);
    expect(probe.interpreterCalls, [pythonFile.path]);
    expect(
      (await database.buildsDao.getById(build.id))!.pythonPath,
      pythonFile.path,
    );
  });

  test('setCustomPython reports interpreter probe failures', () async {
    final notPython = File(p.join(tempDirectory.path, 'not-python'))..createSync();
    await database.buildsDao.save(sampleBuild(id: 'custom:1', kind: BuildKind.custom));
    final probe = FakePythonProbe()
      ..interpreterResult = const PythonDetection(reason: 'not a Python interpreter');
    final controller = buildController(pythonProbe: probe);

    final result = await controller.setCustomPython(
      buildId: 'custom:1',
      pythonExecutable: notPython.path,
    );

    expect(result.isErr, isTrue);
    expect('${result.errorOrNull}', contains('not a Python interpreter'));
    controller.dispose();
  });

  test('import fails for a missing local file', () async {
    final controller = buildController();

    final result = await controller.importCustom(
      source: p.join(tempDirectory.path, 'missing.AppImage'),
    );

    expect(result.isErr, isTrue);
    expect(await database.buildsDao.getAll(), isEmpty);
  });

  test('relabel trims the label and can reset it to the version', () async {
    await database.buildsDao.save(sampleBuild());
    final controller = buildController();

    final labeled = await controller.relabel('build-1', '  My nightly  ');

    expect(labeled.isOk, isTrue);
    expect(labeled.valueOrNull!.label, 'My nightly');
    expect(labeled.valueOrNull!.displayLabel, 'My nightly');
    expect(labeled.valueOrNull!.updatedAt, DateTime.utc(2026, 9, 18));
    expect((await database.buildsDao.getById('build-1'))!.label, 'My nightly');

    final reset = await controller.relabel('build-1', '   ');

    expect(reset.isOk, isTrue);
    expect(reset.valueOrNull!.label, isNull);
    expect(reset.valueOrNull!.displayLabel, '1.1.3');
    expect((await database.buildsDao.getById('build-1'))!.label, isNull);
    controller.dispose();
  });

  test('relabel rejects labels over 64 characters and unknown builds', () async {
    await database.buildsDao.save(sampleBuild());
    final controller = buildController();

    final tooLong = await controller.relabel('build-1', 'x' * 65);

    expect(tooLong.isErr, isTrue);
    expect('${tooLong.errorOrNull}', contains('64 characters'));
    expect((await database.buildsDao.getById('build-1'))!.label, isNull);

    final missing = await controller.relabel('missing', 'nope');

    expect(missing.isErr, isTrue);
    controller.dispose();
  });
}
