// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/platform/freecad_preferences.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

void main() {
  late Directory tempDirectory;
  late String userCfgPath;
  const preferences = FreeCadPreferences();

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync('fcl_freecad_prefs');
    userCfgPath = p.join(tempDirectory.path, 'user.cfg');
  });

  tearDown(() {
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  String? macroPath() {
    final document = XmlDocument.parse(File(userCfgPath).readAsStringSync());
    final matches = document.rootElement
        .findAllElements('FCText')
        .where((element) => element.getAttribute('Name') == 'MacroPath')
        .toList();
    expect(matches, hasLength(1));
    return matches.single.innerText;
  }

  String cfgValue(String path) => '${path.replaceAll('\\', '/')}/';

  test('creates a minimal config with the forced MacroPath', () {
    final ok = preferences.ensureMacroPath(
      userCfgPath: userCfgPath,
      macroPath: p.join(tempDirectory.path, 'profiles', 'p1', 'Macros'),
    );

    expect(ok, isTrue);
    final document = XmlDocument.parse(File(userCfgPath).readAsStringSync());
    expect(document.rootElement.name.local, 'FCParameters');
    expect(
      document.rootElement.findAllElements('FCParamGroup').map(
        (element) => element.getAttribute('Name'),
      ),
      containsAll(['Root', 'BaseApp', 'Preferences', 'Macro']),
    );
    expect(macroPath(), endsWith('Macros/'));
  });

  test('replaces an existing MacroPath and preserves other settings', () {
    File(userCfgPath).writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<FCParameters>
  <FCParamGroup Name="Root">
    <FCParamGroup Name="BaseApp">
      <FCParamGroup Name="Preferences">
        <FCParamGroup Name="Macro">
          <FCText Name="MacroPath">/old/Macro/</FCText>
        </FCParamGroup>
      </FCParamGroup>
      <FCParamGroup Name="RecentFiles">
        <FCText Name="File1">/data/model.FCStd</FCText>
      </FCParamGroup>
    </FCParamGroup>
    <FCParamGroup Name="Gui">
      <FCBool Name="ShowSplash">true</FCBool>
    </FCParamGroup>
  </FCParamGroup>
</FCParameters>
''');

    final ok = preferences.ensureMacroPath(
      userCfgPath: userCfgPath,
      macroPath: p.join(tempDirectory.path, 'Macros'),
    );

    expect(ok, isTrue);
    expect(macroPath(), cfgValue(p.join(tempDirectory.path, 'Macros')));
    final document = XmlDocument.parse(File(userCfgPath).readAsStringSync());
    expect(
      document.rootElement
          .findAllElements('FCText')
          .where((element) => element.getAttribute('Name') == 'File1')
          .single
          .innerText,
      '/data/model.FCStd',
    );
    expect(
      document.rootElement
          .findAllElements('FCBool')
          .where((element) => element.getAttribute('Name') == 'ShowSplash')
          .single
          .innerText,
      'true',
    );
  });

  test('is idempotent', () {
    final macroDirectory = p.join(tempDirectory.path, 'Macros');
    preferences.ensureMacroPath(userCfgPath: userCfgPath, macroPath: macroDirectory);
    preferences.ensureMacroPath(userCfgPath: userCfgPath, macroPath: macroDirectory);

    expect(macroPath(), cfgValue(macroDirectory));
  });

  test('leaves an unreadable config untouched', () {
    File(userCfgPath).writeAsStringSync('<not-valid');

    final ok = preferences.ensureMacroPath(
      userCfgPath: userCfgPath,
      macroPath: p.join(tempDirectory.path, 'Macros'),
    );

    expect(ok, isFalse);
    expect(File(userCfgPath).readAsStringSync(), '<not-valid');
  });

  test('keeps multi-line and spaced text values byte for byte', () {
    const text = 'line one\n  line  two\n\nline four';
    File(userCfgPath).writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<FCParameters>
  <FCParamGroup Name="Root">
    <FCText Name="Template">$text</FCText>
  </FCParamGroup>
</FCParameters>
''');

    preferences.ensureMacroPath(
      userCfgPath: userCfgPath,
      macroPath: p.join(tempDirectory.path, 'Macros'),
    );

    final document = XmlDocument.parse(File(userCfgPath).readAsStringSync());
    expect(
      document.rootElement
          .findAllElements('FCText')
          .singleWhere((element) => element.getAttribute('Name') == 'Template')
          .innerText,
      text,
    );
    expect(File('$userCfgPath.part').existsSync(), isFalse);
  });

  test('does not rewrite a config that already has the right MacroPath', () {
    final macroDirectory = p.join(tempDirectory.path, 'Macros');
    preferences.ensureMacroPath(userCfgPath: userCfgPath, macroPath: macroDirectory);
    final past = DateTime(2020);
    File(userCfgPath).setLastModifiedSync(past);

    final ok = preferences.ensureMacroPath(userCfgPath: userCfgPath, macroPath: macroDirectory);

    expect(ok, isTrue);
    expect(File(userCfgPath).lastModifiedSync(), past);
  });
}
