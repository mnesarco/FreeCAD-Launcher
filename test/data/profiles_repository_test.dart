// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/data/database.dart';
import 'package:freecad_launcher/data/repositories/profiles_repository.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/profiles/profile_env.dart';
import 'package:freecad_launcher/domain/profiles/profile_icons.dart';
import 'package:freecad_launcher/domain/profiles/profile_palette.dart';
import 'package:freecad_launcher/domain/profiles/profile_paths.dart';
import 'package:freecad_launcher/platform/paths.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_database.dart';
import 'test_fixtures.dart';

void main() {
  late Directory tempDirectory;
  late AppPaths paths;
  late AppDatabase db;
  late ProfilesRepository repository;

  setUp(() async {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_profiles_repo');
    paths = AppPaths(dataRoot: tempDirectory.path);
    await paths.ensureBaseDirectories();
    db = createTestDatabase();
    await db.buildsDao.save(sampleBuild());
    repository = ProfilesRepository(
      database: db,
      paths: paths,
      platform: BuildPlatform.linux,
      clock: () => DateTime.utc(2026, 9, 19, 12),
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  String rootOf(String profileId) => paths.profilePaths(profileId).root;

  bool hasStagingDirectory() {
    final directory = Directory(paths.profilesDir);
    if (!directory.existsSync()) {
      return false;
    }
    return directory.listSync().any((entry) => entry.path.endsWith('.part'));
  }

  test('creates a profile with a trimmed name and the build Python version', () async {
    final result = await repository.create(name: '  Dev  ', buildId: 'build-1');

    expect(result.isOk, isTrue);
    final profile = result.valueOrNull!;
    expect(profile.name, 'Dev');
    expect(profile.description, isNull);
    expect(profile.buildId, 'build-1');
    expect(profile.pythonVersion, '3.11');
    expect(profile.createdAt, DateTime.utc(2026, 9, 19, 12));

    for (final path in ProfilePaths(rootOf(profile.id)).directoriesFor(BuildPlatform.linux)) {
      expect(Directory(path).existsSync(), isTrue, reason: path);
    }
    expect(hasStagingDirectory(), isFalse);
  });

  test('appends new profiles after the existing manual order', () async {
    final first = await repository.create(name: 'First', buildId: 'build-1');
    final second = await repository.create(name: 'Second', buildId: 'build-1');

    expect(first.valueOrNull!.sortOrder, 0);
    expect(second.valueOrNull!.sortOrder, 1);
    expect(
      [for (final profile in await repository.getAll()) profile.name],
      ['First', 'Second'],
    );
  });

  test('duplicate appends at the end and saveOrder round-trips', () async {
    final first = (await repository.create(name: 'First', buildId: 'build-1')).valueOrNull!;
    final second = (await repository.create(name: 'Second', buildId: 'build-1')).valueOrNull!;
    await repository.setIcon(profileId: first.id, icon: 'chip');
    final copy = (await repository.duplicate(profileId: first.id, name: 'Copy')).valueOrNull!;

    expect(copy.sortOrder, 2);
    expect(copy.iconColor, first.iconColor);
    expect(copy.icon, 'chip');

    final result = await repository.saveOrder([copy.id, second.id, first.id]);

    expect(result.isOk, isTrue);
    expect(
      [for (final profile in await repository.getAll()) profile.name],
      ['Copy', 'Second', 'First'],
    );
  });

  test('auto-assigns the first unused palette color on create', () async {
    final first = (await repository.create(name: 'First', buildId: 'build-1')).valueOrNull!;
    final second = (await repository.create(name: 'Second', buildId: 'build-1')).valueOrNull!;

    expect(first.iconColor, profilePalettes[0].seed);
    expect(second.iconColor, profilePalettes[1].seed);
  });

  test('keeps an explicit color and updates it through setColor', () async {
    final created = (await repository.create(
      name: 'Dev',
      buildId: 'build-1',
      iconColor: profilePalettes[4].seed,
    )).valueOrNull!;
    expect(created.iconColor, profilePalettes[4].seed);

    final updated = (await repository.setColor(
      profileId: created.id,
      color: profilePalettes[6].seed,
    )).valueOrNull!;

    expect(updated.iconColor, profilePalettes[6].seed);
    expect((await repository.getById(created.id))!.iconColor, profilePalettes[6].seed);
    expect((await repository.setColor(profileId: 'nope', color: 0)).isErr, isTrue);
  });

  test('defaults the icon and updates it through setIcon', () async {
    final created = (await repository.create(name: 'Dev', buildId: 'build-1')).valueOrNull!;
    expect(created.icon, defaultProfileIconId);

    final updated = (await repository.setIcon(
      profileId: created.id,
      icon: 'science',
    )).valueOrNull!;

    expect(updated.icon, 'science');
    expect((await repository.getById(created.id))!.icon, 'science');
    expect((await repository.setIcon(profileId: 'nope', icon: 'science')).isErr, isTrue);
  });

  test('keeps an explicit icon and normalizes unknown ids on create', () async {
    final explicit = (await repository.create(
      name: 'Dev',
      buildId: 'build-1',
      icon: 'rocket',
    )).valueOrNull!;
    expect(explicit.icon, 'rocket');

    final unknown = (await repository.create(
      name: 'Lab',
      buildId: 'build-1',
      icon: 'no-such-icon',
    )).valueOrNull!;
    expect(unknown.icon, defaultProfileIconId);
  });

  test('stores the profile environment and rejects managed keys', () async {
    final created = await repository.create(
      name: 'Dev',
      buildId: 'build-1',
      environment: const {'MY_VAR': '1', 'EMPTY': ''},
    );

    expect(created.isOk, isTrue);
    expect(decodeProfileEnvironment(created.valueOrNull!.envVars), {
      'MY_VAR': '1',
      'EMPTY': '',
    });

    final rejected = await repository.create(
      name: 'Bad',
      buildId: 'build-1',
      environment: const {'FREECAD_USER_HOME': '/tmp'},
    );
    expect(rejected.isErr, isTrue);
    expect(await repository.getByName('Bad'), isNull);
  });

  test('setEnvironment updates the profile and validates the map', () async {
    final created = (await repository.create(name: 'Dev', buildId: 'build-1')).valueOrNull!;

    final updated = await repository.setEnvironment(
      profileId: created.id,
      environment: const {'A': 'b'},
    );

    expect(updated.isOk, isTrue);
    expect(decodeProfileEnvironment(updated.valueOrNull!.envVars), {'A': 'b'});
    expect(decodeProfileEnvironment((await repository.getById(created.id))!.envVars), {
      'A': 'b',
    });
    expect(
      (await repository.setEnvironment(profileId: created.id, environment: const {})).isOk,
      isTrue,
    );
    expect((await repository.getById(created.id))!.envVars, isNull);
    expect(
      (await repository.setEnvironment(
        profileId: created.id,
        environment: const {'TMPDIR': '/x'},
      )).isErr,
      isTrue,
    );
    expect(
      (await repository.setEnvironment(profileId: 'nope', environment: const {})).isErr,
      isTrue,
    );
  });

  test('duplicate copies the profile environment', () async {
    final source = (await repository.create(
      name: 'Source',
      buildId: 'build-1',
      environment: const {'MY_VAR': '1'},
    )).valueOrNull!;

    final copy = (await repository.duplicate(profileId: source.id, name: 'Copy')).valueOrNull!;

    expect(copy.envVars, source.envVars);
    expect(decodeProfileEnvironment(copy.envVars), {'MY_VAR': '1'});
  });

  test('rejects duplicate names case-insensitively', () async {
    await repository.create(name: 'Dev', buildId: 'build-1');

    final result = await repository.create(name: ' dev ', buildId: 'build-1');

    expect(result.isErr, isTrue);
    expect(result.errorOrNull!.message, contains('already exists'));
  });

  test('rejects invalid names', () async {
    final empty = await repository.create(name: '   ', buildId: 'build-1');
    expect(empty.errorOrNull!.message, contains('Enter a profile name'));

    final tooLong = await repository.create(
      name: 'a' * 65,
      buildId: 'build-1',
    );
    expect(tooLong.errorOrNull!.message, contains('limited to 64'));

    final control = await repository.create(name: 'bad\u0000name', buildId: 'build-1');
    expect(control.errorOrNull!.message, contains('control characters'));
  });

  test('rejects a missing build', () async {
    final result = await repository.create(name: 'Dev', buildId: 'nope');

    expect(result.isErr, isTrue);
    expect(result.errorOrNull!.message, contains('no longer exists'));
  });

  test('rejects a build that is not installed', () async {
    await db.buildsDao.save(
      sampleBuild(id: 'build-missing', version: '1.0.9', status: BuildStatus.missing),
    );

    final result = await repository.create(name: 'Dev', buildId: 'build-missing');

    expect(result.isErr, isTrue);
    expect(result.errorOrNull!.message, contains('not installed'));
  });

  test('rejects a build without a detected Python version', () async {
    await db.buildsDao.save(
      sampleBuild(id: 'build-nopy', version: '1.0.8', pythonVersion: null),
    );

    final result = await repository.create(name: 'Dev', buildId: 'build-nopy');

    expect(result.isErr, isTrue);
    expect(result.errorOrNull!.message, contains('no detected Python'));
  });

  test('leaves no partial state when the layout cannot be created', () async {
    final blockedRoot = Directory.systemTemp.createTempSync('fcl_blocked');
    File(p.join(blockedRoot.path, 'profiles')).writeAsStringSync('blocked');
    final blocked = ProfilesRepository(
      database: db,
      paths: AppPaths(dataRoot: blockedRoot.path),
      platform: BuildPlatform.linux,
      clock: () => DateTime.utc(2026, 9, 19, 12),
    );

    final result = await blocked.create(name: 'Blocked', buildId: 'build-1');

    expect(result.isErr, isTrue);
    expect(await db.profilesDao.getAll(), isEmpty);
    blockedRoot.deleteSync(recursive: true);
  });

  test('duplicate copies config files only by default', () async {
    final created = await repository.create(name: 'Source', buildId: 'build-1');
    final source = created.valueOrNull!;
    final sourceRoot = rootOf(source.id);
    File(p.join(sourceRoot, 'user.cfg')).writeAsStringSync('cfg');
    File(p.join(sourceRoot, 'system.cfg')).writeAsStringSync('sys');
    File(p.join(sourceRoot, 'Mod', 'A2plus', 'init.py')).createSync(recursive: true);
    File(
      p.join(sourceRoot, 'AdditionalPythonPackages', 'py311', 'numpy.py'),
    ).createSync(recursive: true);
    File(p.join(sourceRoot, 'MyMacro.FCMacro')).writeAsStringSync('macro');
    await db.installedAddonsDao.save(sampleAddon(profileId: source.id));
    await db.pythonPackagesDao.save(
      samplePackage(
        profileId: source.id,
        targetDir: p.join(sourceRoot, 'AdditionalPythonPackages', 'py311'),
      ),
    );
    await db.macrosDao.save(sampleMacro(profileId: source.id));

    final result = await repository.duplicate(profileId: source.id, name: 'Copy');

    expect(result.isOk, isTrue);
    final copy = result.valueOrNull!;
    final copyRoot = rootOf(copy.id);
    expect(File(p.join(copyRoot, 'user.cfg')).readAsStringSync(), 'cfg');
    expect(File(p.join(copyRoot, 'system.cfg')).readAsStringSync(), 'sys');
    expect(Directory(p.join(copyRoot, 'Mod')).listSync(), isEmpty);
    expect(
      Directory(p.join(copyRoot, 'AdditionalPythonPackages')).listSync(),
      isEmpty,
    );
    expect(File(p.join(copyRoot, 'Mod', 'A2plus', 'init.py')).existsSync(), isFalse);
    expect(File(p.join(copyRoot, 'MyMacro.FCMacro')).existsSync(), isFalse);
    expect(await db.installedAddonsDao.getByProfile(copy.id), isEmpty);
    expect(await db.pythonPackagesDao.getByProfile(copy.id), isEmpty);
    expect(await db.macrosDao.getByProfile(copy.id), isEmpty);
  });

  test('duplicate copies the full payload when requested', () async {
    final created = await repository.create(name: 'Source', buildId: 'build-1');
    final source = created.valueOrNull!;
    final sourceRoot = rootOf(source.id);
    File(p.join(sourceRoot, 'user.cfg')).writeAsStringSync('cfg');
    File(p.join(sourceRoot, 'Mod', 'A2plus', 'init.py')).createSync(recursive: true);
    File(
      p.join(sourceRoot, 'AdditionalPythonPackages', 'py311', 'numpy.py'),
    ).createSync(recursive: true);
    final sourceMacro = File(p.join(sourceRoot, 'Macros', 'MyMacro.FCMacro'))
      ..createSync(recursive: true);
    final sourceDigest = File(p.join(sourceRoot, 'Mod', 'A2plus', 'AM_INSTALLATION_DIGEST.txt'))
      ..writeAsStringSync('${sourceMacro.path}\n');
    final sourceManifest = File(p.join(sourceRoot, 'Mod', 'manifest.json'))
      ..writeAsStringSync(jsonEncode({'extra_files': [sourceMacro.path]}));
    final devFolder = Directory(p.join(tempDirectory.path, 'dev-addon'))..createSync();
    if (!Platform.isWindows) {
      Link(p.join(sourceRoot, 'Mod', 'DevAddon')).createSync(devFolder.path);
    }
    final pinnedAt = DateTime.utc(2026, 9, 18, 11);
    await db.installedAddonsDao.save(
      sampleAddon(profileId: source.id).copyWith(pinnedAt: Value(pinnedAt)),
    );
    await db.pythonPackagesDao.save(
      samplePackage(
        profileId: source.id,
        targetDir: p.join(sourceRoot, 'AdditionalPythonPackages', 'py311'),
      ),
    );
    await db.macrosDao.save(
      sampleMacro(profileId: source.id).copyWith(license: const Value('MIT')),
    );

    final result = await repository.duplicate(
      profileId: source.id,
      name: 'Full',
      copyPayload: true,
    );

    expect(result.isOk, isTrue);
    final copy = result.valueOrNull!;
    final copyRoot = rootOf(copy.id);
    expect(File(p.join(copyRoot, 'Mod', 'A2plus', 'init.py')).existsSync(), isTrue);
    expect(
      File(p.join(copyRoot, 'AdditionalPythonPackages', 'py311', 'numpy.py')).existsSync(),
      isTrue,
    );
    final copiedMacro = File(p.join(copyRoot, 'Macros', 'MyMacro.FCMacro'));
    expect(copiedMacro.existsSync(), isTrue);
    if (!Platform.isWindows) {
      expect(Link(p.join(copyRoot, 'Mod', 'DevAddon')).targetSync(), devFolder.path);
    }
    // The install records follow the copy; the source profile keeps its own.
    expect(
      File(p.join(copyRoot, 'Mod', 'A2plus', 'AM_INSTALLATION_DIGEST.txt')).readAsStringSync(),
      '${copiedMacro.path}\n',
    );
    expect(
      jsonDecode(File(p.join(copyRoot, 'Mod', 'manifest.json')).readAsStringSync()),
      {'extra_files': [copiedMacro.path]},
    );
    expect(sourceDigest.readAsStringSync(), '${sourceMacro.path}\n');
    expect(sourceManifest.readAsStringSync(), contains(jsonEncode(sourceMacro.path)));

    final addons = await db.installedAddonsDao.getByProfile(copy.id);
    expect(addons.single.addonId, 'A2plus');
    expect(addons.single.pinnedAt!.isAtSameMomentAs(pinnedAt), isTrue);
    final packages = await db.pythonPackagesDao.getByProfile(copy.id);
    expect(
      packages.single.targetDir,
      p.join(copyRoot, 'AdditionalPythonPackages', 'py311'),
    );
    final macros = await db.macrosDao.getByProfile(copy.id);
    expect(macros.single.fileName, 'MyMacro.FCMacro');
    expect(macros.single.license, 'MIT');
  });

  test('duplicate is atomic when copying fails', () async {
    final created = await repository.create(name: 'Source', buildId: 'build-1');
    final source = created.valueOrNull!;
    Directory(p.join(rootOf(source.id), 'user.cfg')).createSync(recursive: true);

    final result = await repository.duplicate(profileId: source.id, name: 'Copy');

    expect(result.isErr, isTrue);
    expect(await db.profilesDao.getAll(), hasLength(1));
    expect(hasStagingDirectory(), isFalse);
    expect(Directory(paths.profilesDir).listSync(), hasLength(1));
  });

  test('duplicate allows an unhealthy source build', () async {
    final created = await repository.create(name: 'Source', buildId: 'build-1');
    await db.buildsDao.updateStatus('build-1', BuildStatus.missing);

    final result = await repository.duplicate(profileId: created.valueOrNull!.id, name: 'Copy');

    expect(result.isOk, isTrue);
    expect(result.valueOrNull!.buildId, 'build-1');
  });

  test('renames a profile and enforces uniqueness', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;

    final renamed = await repository.rename(profileId: profile.id, name: ' Work ');
    expect(renamed.valueOrNull!.name, 'Work');
    expect(renamed.valueOrNull!.updatedAt, DateTime.utc(2026, 9, 19, 12));

    await repository.create(name: 'Second', buildId: 'build-1');
    final clash = await repository.rename(profileId: profile.id, name: 'second');
    expect(clash.isErr, isTrue);
    expect(clash.errorOrNull!.message, contains('already exists'));

    final same = await repository.rename(profileId: profile.id, name: 'Work');
    expect(same.isOk, isTrue);
  });

  test('setBuild updates the binding and reports Python changes', () async {
    await db.buildsDao.save(
      sampleBuild(id: 'build-2', version: '1.0.2', pythonVersion: '3.10'),
    );
    await db.buildsDao.save(
      sampleBuild(id: 'build-3', version: '1.1.2', pythonVersion: '3.10'),
    );
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;

    final changed = await repository.setBuild(profileId: profile.id, buildId: 'build-2');

    expect(changed.isOk, isTrue);
    expect(changed.valueOrNull!.pythonChanged, isTrue);
    expect(changed.valueOrNull!.profile.buildId, 'build-2');
    expect(changed.valueOrNull!.profile.pythonVersion, '3.10');

    final samePython = await repository.setBuild(profileId: profile.id, buildId: 'build-3');

    expect(samePython.valueOrNull!.pythonChanged, isFalse);
    expect(samePython.valueOrNull!.profile.buildId, 'build-3');
  });

  test('setBuild rejects unhealthy builds and unknown profiles', () async {
    await db.buildsDao.save(
      sampleBuild(id: 'build-broken', version: '1.0.7', status: BuildStatus.broken),
    );
    await db.buildsDao.save(
      sampleBuild(id: 'build-nopy', version: '1.0.8', pythonVersion: null),
    );
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;

    expect(
      (await repository.setBuild(profileId: profile.id, buildId: 'build-broken')).isErr,
      isTrue,
    );
    expect(
      (await repository.setBuild(profileId: profile.id, buildId: 'build-nopy')).isErr,
      isTrue,
    );
    expect((await repository.setBuild(profileId: 'nope', buildId: 'build-1')).isErr, isTrue);
  });

  test('delete removes the directory and cascades DB rows', () async {
    final created = await repository.create(name: 'Dev', buildId: 'build-1');
    final profile = created.valueOrNull!;
    final root = rootOf(profile.id);
    File(p.join(root, 'user.cfg')).writeAsStringSync('cfg');
    await db.installedAddonsDao.save(sampleAddon(profileId: profile.id));
    await db.pythonPackagesDao.save(samplePackage(profileId: profile.id));
    await db.macrosDao.save(sampleMacro(profileId: profile.id));

    final result = await repository.delete(profile.id);

    expect(result.isOk, isTrue);
    expect(Directory(root).existsSync(), isFalse);
    expect(await repository.getById(profile.id), isNull);
    expect(await db.installedAddonsDao.getByProfile(profile.id), isEmpty);
    expect(await db.pythonPackagesDao.getByProfile(profile.id), isEmpty);
    expect(await db.macrosDao.getByProfile(profile.id), isEmpty);
    expect((await repository.delete('nope')).isErr, isTrue);
  });
}
