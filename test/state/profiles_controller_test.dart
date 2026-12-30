// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/data/repositories/profiles_repository.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/profiles/profile_palette.dart';
import 'package:freecad_launcher/platform/config_snapshots.dart';
import 'package:freecad_launcher/platform/diagnostics.dart';
import 'package:freecad_launcher/platform/launch.dart';
import 'package:freecad_launcher/platform/paths.dart';
import 'package:freecad_launcher/platform/process.dart';
import 'package:freecad_launcher/state/profiles_controller.dart';

import '../data/test_fixtures.dart';
import '../helpers/fake_process.dart';
import '../helpers/test_database.dart';

class FakeQuarantineGuard implements QuarantineGuard {
  bool quarantined = false;
  final List<String> cleared = [];

  @override
  Future<bool> isQuarantined(String appPath) async => quarantined;

  @override
  Future<void> clear(String appPath) async {
    cleared.add(appPath);
  }
}

void main() {
  late Directory tempDirectory;
  late AppPaths paths;
  late AppDatabase db;
  late ProfilesRepository repository;
  late FakeProcessLauncher launcher;
  late FakeQuarantineGuard quarantine;

  setUp(() async {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_profiles_controller');
    paths = AppPaths(dataRoot: tempDirectory.path);
    await paths.ensureBaseDirectories();
    db = createTestDatabase();
    await db.buildsDao.save(sampleBuild());
    repository = ProfilesRepository(
      database: db,
      paths: paths,
      platform: BuildPlatform.linux,
      clock: () => DateTime.utc(2026, 9, 19, 15),
    );
    launcher = FakeProcessLauncher();
    quarantine = FakeQuarantineGuard();
  });

  tearDown(() async {
    await db.close();
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  ProfilesController buildController({
    BuildPlatform platform = BuildPlatform.linux,
    bool fuseAvailable = true,
    Duration logDrainTimeout = const Duration(seconds: 5),
  }) {
    if (fuseAvailable) {
      File('${tempDirectory.path}/fusermount').createSync();
    }
    final runner = ProcessRunner(launcher: launcher);
    return ProfilesController(
      database: db,
      repository: repository,
      paths: paths,
      platform: platform,
      logDrainTimeout: logDrainTimeout,
      runtime: FreeCadRuntime(
        processRunner: runner,
        diagnostics: DiagnosticsService(
          paths: paths,
          platform: platform,
          processRunner: runner,
          environment: {'PATH': fuseAvailable ? tempDirectory.path : ''},
          fuseDeviceExists: () => fuseAvailable,
        ),
        platform: platform,
        quarantineGuard: quarantine,
        environment: const {},
      ),
    );
  }

  Future<void> waitForProfiles(ProfilesController controller) async {
    for (var attempt = 0; attempt < 250 && controller.profiles.value.isEmpty; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  test('start mirrors profiles from the database', () async {
    final controller = buildController();
    controller.start();
    await repository.create(name: 'Dev', buildId: 'build-1');

    await waitForProfiles(controller);

    expect(controller.profiles.value.single.name, 'Dev');
    controller.dispose();
  });

  test('reorder applies the new order immediately and persists it', () async {
    final first = (await repository.create(name: 'First', buildId: 'build-1')).valueOrNull!;
    final second = (await repository.create(name: 'Second', buildId: 'build-1')).valueOrNull!;
    final controller = buildController();
    controller.start();
    await waitForProfiles(controller);

    final result = await controller.reorder([second.id, first.id]);

    expect(result.isOk, isTrue);
    expect([for (final profile in controller.profiles.value) profile.name], [
      'Second',
      'First',
    ]);
    expect([for (final profile in await repository.getAll()) profile.name], [
      'Second',
      'First',
    ]);
    controller.dispose();
  });

  test('reorder rejects ids that do not match the profiles list', () async {
    await repository.create(name: 'Dev', buildId: 'build-1');
    final controller = buildController();
    controller.start();
    await waitForProfiles(controller);

    final result = await controller.reorder(['nope']);

    expect(result.isErr, isTrue);
    controller.dispose();
  });

  test('backfills missing profile colors on start', () async {
    await db.buildsDao.save(sampleBuild());
    await db.profilesDao.save(sampleProfile(id: 'p1', name: 'One'));
    await db.profilesDao.save(sampleProfile(id: 'p2', name: 'Two'));
    final controller = buildController();
    controller.start();
    await waitForProfiles(controller);

    var profiles = <Profile>[];
    for (var attempt = 0; attempt < 250; attempt++) {
      profiles = await repository.getAll();
      if (profiles.every((profile) => profile.iconColor != null)) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }

    expect([for (final profile in profiles) profile.iconColor], [
      profilePalettes[0].seed,
      profilePalettes[1].seed,
    ]);
    controller.dispose();
  });

  test('planFor returns the isolated plan and blocks unhealthy builds', () async {
    final created = await repository.create(
      name: 'Dev',
      buildId: 'build-1',
      environment: const {'MY_PLUGIN_HOME': '/opt/plugin'},
    );
    final profileId = created.valueOrNull!.id;
    final controller = buildController();

    final result = await controller.planFor(profileId);

    expect(result.isOk, isTrue);
    final plan = result.valueOrNull!;
    expect(plan.executable, '/data/builds/build-1');
    expect(plan.arguments, [
      '-u',
      paths.profilePaths(profileId).userCfg,
      '-s',
      paths.profilePaths(profileId).systemCfg,
    ]);
    expect(plan.environment['FREECAD_USER_HOME'], paths.profilePaths(profileId).root);
    expect(plan.environment['MY_PLUGIN_HOME'], '/opt/plugin');

    await db.buildsDao.updateStatus('build-1', BuildStatus.missing);
    expect((await controller.planFor(profileId)).isErr, isTrue);
    expect((await controller.planFor('nope')).isErr, isTrue);
    controller.dispose();
  });

  test('passes the existing macro folders only to builds that support them', () async {
    final profile = (await repository.create(name: 'Dev', buildId: 'build-1')).valueOrNull!;
    final controller = buildController();
    final folder = Directory('${tempDirectory.path}/my macros')..createSync();
    await controller.setMacroPaths(
      profileId: profile.id,
      paths: [folder.path, '${tempDirectory.path}/missing'],
    );
    final copy = (await repository.duplicate(profileId: profile.id, name: 'Copy')).valueOrNull!;

    for (final id in [profile.id, copy.id]) {
      final arguments = (await controller.planFor(id)).valueOrNull!.arguments;
      expect(arguments.sublist(arguments.length - 2), ['-E', folder.path]);
      expect(arguments.where((argument) => argument == '-E'), hasLength(1));
    }

    await db.buildsDao.save(sampleBuild(version: '1.0.2'));
    expect((await controller.planFor(profile.id)).valueOrNull!.arguments, isNot(contains('-E')));
    controller.dispose();
  });

  test('launch blocks profiles whose build is not installed', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    await db.buildsDao.updateStatus('build-1', BuildStatus.missing);
    final controller = buildController();

    final result = await controller.launch(profileId: created.valueOrNull!.id);

    expect(result.isFailure, isTrue);
    expect(result.error!.message, contains('missing'));
    controller.dispose();
  });

  test('launch fails for unknown profiles', () async {
    final controller = buildController();

    final result = await controller.launch(profileId: 'nope');

    expect(result.isFailure, isTrue);
    expect(result.error!.message, contains('Profile not found'));
    controller.dispose();
  });

  test('launch recreates the profile directories and records last use', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;
    final mod = paths.profilePaths(profile.id).mod;
    Directory(mod).deleteSync(recursive: true);
    final controller = buildController();

    final result = await controller.launch(
      profileId: profile.id,
      userArguments: const ['--version'],
    );

    expect(result.isStarted, isTrue);
    expect(Directory(mod).existsSync(), isTrue);
    expect(launcher.specs.single.arguments.take(2), ['--console', '--version']);
    expect(launcher.specs.single.executable, '/data/builds/build-1');
    expect(
      (await repository.getById(profile.id))!.lastUsedAt,
      DateTime.utc(2026, 9, 19, 15),
    );
    launcher.handles.single.exit(0);
    await result.launch!.exitCode;
    controller.dispose();
  });

  test('tracks the running profile and streams output to the log', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;
    final controller = buildController();

    final result = await controller.launch(profileId: profile.id);

    expect(controller.isRunning(profile.id), isTrue);
    expect(controller.launchLogs.value[profile.id], result.launch!.logPath);

    launcher.handles.single
      ..emitStdout('hello\n')
      ..emitStderr('warn\n')
      ..exit(0);

    expect(await result.launch!.exitCode, 0);
    for (var attempt = 0;
        attempt < 250 && controller.isRunning(profile.id);
        attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(controller.isRunning(profile.id), isFalse);
    expect(controller.lastExitCodes.value[profile.id], 0);

    final log = File(result.launch!.logPath);
    for (var attempt = 0;
        attempt < 250 && !log.readAsStringSync().contains('warn');
        attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    final content = log.readAsStringSync();
    expect(content, contains('hello'));
    expect(content, contains('warn'));
    controller.dispose();
  });

  test('a running profile cannot be deleted or have its configuration restored', () async {
    final profile = (await repository.create(name: 'Dev', buildId: 'build-1')).valueOrNull!;
    final controller = buildController();
    final launched = await controller.launch(profileId: profile.id);
    final snapshot = ConfigSnapshot(
      name: 'none',
      directory: '${tempDirectory.path}/none',
      createdAt: DateTime.utc(2026, 9, 19),
      files: const [],
      sizeBytes: 0,
    );

    final deleted = await controller.delete(profile.id);
    final restored = await controller.restoreConfigSnapshot(profile.id, snapshot);

    expect('${deleted.errorOrNull}', contains('Close FreeCAD'));
    expect('${restored.errorOrNull}', contains('Close FreeCAD'));
    expect(await repository.getById(profile.id), isNotNull);

    launcher.handles.single.exit(0);
    await launched.launch!.exitCode;
    expect((await controller.delete(profile.id)).isOk, isTrue);
    controller.dispose();
  });

  test('ignores pipe output that arrives after the process exit', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;
    final controller = buildController(logDrainTimeout: const Duration(milliseconds: 20));

    final result = await controller.launch(profileId: profile.id);
    final handle = launcher.handles.single
      ..emitStdout('before\n')
      ..exitWithoutClosingStreams(0);

    expect(await result.launch!.exitCode, 0);

    handle.emitStdout('late\n');
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final content = File(result.launch!.logPath).readAsStringSync();
    expect(content, contains('before'));
    expect(content, isNot(contains('late')));
    controller.dispose();
  });

  test('keeps the profile running until all launches exit', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;
    final controller = buildController();

    final first = await controller.launch(profileId: profile.id);
    final second = await controller.launch(profileId: profile.id);

    expect(controller.isRunning(profile.id), isTrue);
    launcher.handles[0].exit(0);
    await first.launch!.exitCode;
    expect(controller.isRunning(profile.id), isTrue);

    launcher.handles[1].exit(0);
    await second.launch!.exitCode;
    expect(controller.isRunning(profile.id), isFalse);
    controller.dispose();
  });

  test('launch enables the AppImage fallback when FUSE is missing', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final controller = buildController(fuseAvailable: false);

    final result = await controller.launch(profileId: created.valueOrNull!.id);

    expect(result.isStarted, isTrue);
    expect(launcher.specs.single.environment['APPIMAGE_EXTRACT_AND_RUN'], '1');
    launcher.handles.single.exit(0);
    await result.launch!.exitCode;
    controller.dispose();
  });

  test('macOS quarantine requires consent before clearing and launching', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profileId = created.valueOrNull!.id;
    quarantine.quarantined = true;
    final controller = buildController(platform: BuildPlatform.macos);

    final blocked = await controller.launch(profileId: profileId);

    expect(blocked.isQuarantineRequired, isTrue);
    expect(blocked.quarantineAppPath, '/data/builds/build-1');
    expect(quarantine.cleared, isEmpty);
    expect(launcher.specs, isEmpty);

    final started = await controller.launch(profileId: profileId, quarantineConsent: true);

    expect(quarantine.cleared, ['/data/builds/build-1']);
    expect(started.isStarted, isTrue);
    launcher.handles.single.exit(0);
    await started.launch!.exitCode;
    controller.dispose();
  });

  group('recentProfiles', () {
    test('keeps used healthy profiles, newest first, capped at five', () {
      final controller = buildController();
      controller.buildsById.value = {'build-1': sampleBuild()};
      controller.profiles.value = [
        for (var index = 0; index < 7; index++)
          sampleProfile(
            id: 'profile-$index',
            name: 'P$index',
            lastUsedAt: DateTime.utc(2026, 9, 10 + index),
          ),
      ];

      final recent = controller.recentProfiles.value;

      expect(recent, hasLength(5));
      expect(
        recent.map((profile) => profile.id),
        ['profile-6', 'profile-5', 'profile-4', 'profile-3', 'profile-2'],
      );
      controller.dispose();
    });

    test('excludes never-used, unhealthy and orphaned profiles', () {
      final controller = buildController();
      controller.buildsById.value = {
        'build-1': sampleBuild(),
        'build-missing': sampleBuild(id: 'build-missing', status: BuildStatus.missing),
        'build-broken': sampleBuild(id: 'build-broken', status: BuildStatus.broken),
      };
      controller.profiles.value = [
        sampleProfile(id: 'used', lastUsedAt: DateTime.utc(2026, 9, 20)),
        sampleProfile(id: 'never'),
        sampleProfile(
          id: 'unhealthy',
          buildId: 'build-missing',
          lastUsedAt: DateTime.utc(2026, 9, 21),
        ),
        sampleProfile(
          id: 'broken',
          buildId: 'build-broken',
          lastUsedAt: DateTime.utc(2026, 9, 22),
        ),
        sampleProfile(
          id: 'orphan',
          buildId: 'does-not-exist',
          lastUsedAt: DateTime.utc(2026, 9, 23),
        ),
      ];

      expect(controller.recentProfiles.value.map((profile) => profile.id), ['used']);
      controller.dispose();
    });
  });
}
