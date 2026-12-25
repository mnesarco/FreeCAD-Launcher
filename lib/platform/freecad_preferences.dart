// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:xml/xml.dart';

class FreeCadPreferences {
  const FreeCadPreferences();

  /// Forces `User parameter:BaseApp/Preferences/Macro` → `MacroPath` to
  /// [macroPath] in the profile's `user.cfg`, creating a minimal configuration
  /// when the file does not exist yet. Returns false when an existing file
  /// cannot be edited (it is left untouched).
  bool ensureMacroPath({required String userCfgPath, required String macroPath}) {
    final value = '${macroPath.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '')}/';
    try {
      final file = File(userCfgPath);
      final XmlDocument document;
      if (!file.existsSync() || file.readAsStringSync().trim().isEmpty) {
        document = _emptyDocument();
      } else {
        document = XmlDocument.parse(file.readAsStringSync());
      }

      var group = _ensureGroup(document.rootElement, 'Root');
      group = _ensureGroup(group, 'BaseApp');
      group = _ensureGroup(group, 'Preferences');
      group = _ensureGroup(group, 'Macro');
      final existing = group.childElements
          .where((element) => element.name.local == 'FCText')
          .where((element) => element.getAttribute('Name') == 'MacroPath')
          .toList();
      if (existing.length == 1 && existing.single.innerText == value) {
        return true;
      }
      for (final node in existing) {
        node.parent?.children.remove(node);
      }
      group.children.add(
        XmlElement(
          XmlName.parts('FCText'),
          [XmlAttribute(XmlName.parts('Name'), 'MacroPath')],
          [XmlText(value)],
        ),
      );

      file.parent.createSync(recursive: true);
      // Never pretty-print: it collapses the line breaks inside multi-line FCText values.
      // The rename goes to the resolved path so a symlinked user.cfg stays a symlink.
      final target = file.existsSync() ? file.resolveSymbolicLinksSync() : file.path;
      File('$target.part')
        ..writeAsStringSync(document.toXmlString(), flush: true)
        ..renameSync(target);
      return true;
    } on Object {
      return false;
    }
  }

  XmlDocument _emptyDocument() {
    final macro = XmlElement(XmlName.parts('FCParamGroup'), [
      XmlAttribute(XmlName.parts('Name'), 'Macro'),
    ]);
    final preferences = XmlElement(
      XmlName.parts('FCParamGroup'),
      [XmlAttribute(XmlName.parts('Name'), 'Preferences')],
      [macro],
    );
    final baseApp = XmlElement(
      XmlName.parts('FCParamGroup'),
      [XmlAttribute(XmlName.parts('Name'), 'BaseApp')],
      [preferences],
    );
    final root = XmlElement(
      XmlName.parts('FCParamGroup'),
      [XmlAttribute(XmlName.parts('Name'), 'Root')],
      [baseApp],
    );
    final declaration = XmlDeclaration()
      ..version = '1.0'
      ..encoding = 'utf-8';
    return XmlDocument([
      declaration,
      XmlElement(XmlName.parts('FCParameters'), [], [root]),
    ]);
  }

  XmlElement _ensureGroup(XmlElement parent, String name) {
    for (final child in parent.childElements) {
      if (child.name.local == 'FCParamGroup' && child.getAttribute('Name') == name) {
        return child;
      }
    }
    final group = XmlElement(XmlName.parts('FCParamGroup'), [
      XmlAttribute(XmlName.parts('Name'), name),
    ]);
    parent.children.add(group);
    return group;
  }
}
