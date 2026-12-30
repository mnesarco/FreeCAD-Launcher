// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/domain/builds/build_types.dart';
import 'package:freecad_launcher/domain/profiles/macro_paths.dart';

void main() {
  test('needs FreeCAD 1.1.0; custom builds are always accepted', () {
    bool supported(BuildChannel channel, String version) =>
        supportsMacroPaths(channel: channel, version: version);

    expect(supported(BuildChannel.legacy, '1.0.2'), isFalse);
    expect(supported(BuildChannel.rc, '1.1rc1'), isFalse);
    expect(supported(BuildChannel.legacy, '1.1.0'), isTrue);
    expect(supported(BuildChannel.stable, '26.3'), isTrue);
    expect(supported(BuildChannel.rc, '26.3rc2'), isTrue);
    expect(supported(BuildChannel.weekly, 'weekly-2024.12.30'), isFalse);
    expect(supported(BuildChannel.weekly, 'weekly-2026.10.28'), isTrue);
    expect(supported(BuildChannel.custom, 'My build'), isTrue);
    expect(supported(BuildChannel.custom, '1.0.2'), isTrue);
  });

  test('refuses repeated folders and the FreeCAD separator', () {
    expect(macroPathProblem('/a/b/', existing: ['/a/b']), MacroPathProblem.duplicate);
    expect(macroPathProblem('/a;b', existing: const []), MacroPathProblem.separator);
    expect(macroPathProblem('/a/c', existing: ['/a/b']), isNull);
  });

  test('ignores malformed stored values', () {
    expect(decodeMacroPaths(encodeMacroPaths(['/a', '/b'])), ['/a', '/b']);
    expect(encodeMacroPaths(const []), isNull);
    expect(decodeMacroPaths('{'), isEmpty);
    expect(decodeMacroPaths('{"a": 1}'), isEmpty);
  });
}
