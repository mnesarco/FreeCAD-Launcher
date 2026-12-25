// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:freecad_launcher/domain/addons/package_xml.dart';
import 'package:freecad_launcher/platform/addon_installer.dart';

PackageXmlInfo readPackageXmlInfo(String directory) {
  final file = File(p.join(directory, 'package.xml'));
  if (!file.existsSync()) {
    throw const AddonInstallException('package.xml not found at the addon root');
  }
  final info = parsePackageXml(file.readAsStringSync());
  if (info == null) {
    throw const AddonInstallException('package.xml is not valid XML');
  }
  return info;
}

String? readRequirementsFromDirectory(String directory) {
  return _readRequirementsFile(File(p.join(directory, 'requirements.txt')));
}

String? _readRequirementsFile(File file) {
  if (!file.existsSync()) {
    return null;
  }
  final text = file.readAsStringSync();
  return text.trim().isEmpty ? null : text;
}
