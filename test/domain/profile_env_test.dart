// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/profiles/launch_environment.dart';
import 'package:freecad_launcher/domain/profiles/launch_plan.dart';
import 'package:freecad_launcher/domain/profiles/profile_env.dart';
import 'package:freecad_launcher/domain/profiles/profile_paths.dart';
import 'package:path/path.dart' as p;

void main() {
  final posixPaths = ProfilePaths('/data/profiles/p1', context: p.Context(style: p.Style.posix));

  group('codec', () {
    test('decodes stored maps and tolerates null, empty and malformed values', () {
      expect(decodeProfileEnvironment(null), isEmpty);
      expect(decodeProfileEnvironment('  '), isEmpty);
      expect(decodeProfileEnvironment('not json'), isEmpty);
      expect(decodeProfileEnvironment('[]'), isEmpty);
      expect(decodeProfileEnvironment(jsonEncode({'A': '1', 'B': 2, 'C': null})), {'A': '1'});
    });

    test('encodes maps and stores an empty map as null', () {
      expect(encodeProfileEnvironment(const {}), isNull);
      expect(decodeProfileEnvironment(encodeProfileEnvironment({'A': '1', 'B': ''})), {
        'A': '1',
        'B': '',
      });
    });
  });

  group('validation', () {
    test('accepts valid names, empty values and underscores', () {
      expect(validateProfileEnvironment(const {'MY_VAR': ''}), isNull);
      expect(validateProfileEnvironment(const {'_private': 'x'}), isNull);
      expect(profileEnvironmentKeyProblem('GOOD_1'), isNull);
    });

    test('rejects empty, malformed, duplicate and reserved keys', () {
      expect(profileEnvironmentKeyProblem(''), ProfileEnvironmentProblem.emptyKey);
      expect(profileEnvironmentKeyProblem('1BAD'), ProfileEnvironmentProblem.invalidKey);
      expect(profileEnvironmentKeyProblem('BAD-NAME'), ProfileEnvironmentProblem.invalidKey);
      expect(
        profileEnvironmentKeyProblem('DUP', otherKeys: const ['dup']),
        ProfileEnvironmentProblem.duplicateKey,
      );
      expect(
        profileEnvironmentKeyProblem('freecad_user_home'),
        ProfileEnvironmentProblem.reservedKey,
      );
      expect(validateProfileEnvironment(const {'A': '1', 'a': '2'}), contains('Duplicate'));
      expect(validateProfileEnvironment(const {'FREECAD_USER_HOME': '/tmp'}), contains('managed'));
    });
  });

  group('apply', () {
    test('adds and overrides inherited values on top of the isolation env', () {
      final base = {'PATH': '/usr/bin', 'EXISTING': 'old'};
      applyProfileEnvironment(base, const {
        'EXISTING': 'new',
        'ADDED': 'yes',
      }, platform: BuildPlatform.linux);

      expect(base['EXISTING'], 'new');
      expect(base['ADDED'], 'yes');
      expect(base['PATH'], '/usr/bin');
    });

    test('never overrides launcher-managed keys', () {
      final base = {'FREECAD_USER_HOME': '/data/profiles/p1', 'TMPDIR': '/tmp'};
      applyProfileEnvironment(base, const {
        'freecad_user_home': '/tmp',
        'TMPDIR': '/evil',
      }, platform: BuildPlatform.linux);

      expect(base['FREECAD_USER_HOME'], '/data/profiles/p1');
      expect(base['TMPDIR'], '/tmp');
    });

    test('matches existing keys case-insensitively on Windows only', () {
      final windows = {'Path': r'C:\Windows'};
      applyProfileEnvironment(windows, const {
        'PATH': r'C:\Tools',
      }, platform: BuildPlatform.windows);
      expect(windows, {'PATH': r'C:\Tools'});

      final linux = {'Path': '/bin'};
      applyProfileEnvironment(linux, const {'PATH': '/usr/bin'}, platform: BuildPlatform.linux);
      expect(linux, {'Path': '/bin', 'PATH': '/usr/bin'});
    });
  });

  test('the managed-key list covers every key the isolation env writes', () {
    for (final platform in BuildPlatform.values) {
      final environment = LaunchEnvironment.build(
        platform: platform,
        paths: posixPaths,
        inherited: const {},
        appImageExtractAndRun: true,
      );
      for (final key in environment.keys) {
        expect(
          launcherManagedEnvironmentKeys,
          contains(key),
          reason: '$key is written by LaunchEnvironment but not reserved',
        );
      }
    }
  });

  test('the launch plan carries the profile variables and ignores reserved ones', () {
    final plan = LaunchPlanBuilder.build(
      platform: BuildPlatform.linux,
      paths: posixPaths,
      executablePath: '/data/builds/b1/FreeCAD',
      inheritedEnvironment: const {'PATH': '/usr/bin'},
      profileEnvironment: const {
        'MY_PLUGIN_HOME': '/opt/plugin',
        'FREECAD_USER_HOME': '/tmp/escape',
      },
    );

    expect(plan.environment['MY_PLUGIN_HOME'], '/opt/plugin');
    expect(plan.environment['FREECAD_USER_HOME'], posixPaths.root);
    expect(plan.environment['PATH'], '/usr/bin');
  });
}
