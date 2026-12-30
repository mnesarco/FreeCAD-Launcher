// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:drift/drift.dart';

import 'package:freecad_launcher/data/tables/builds.dart';

@DataClassName('Profile')
class Profiles extends Table {
  TextColumn get id => text()();

  TextColumn get name => text().unique()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  TextColumn get description => text().nullable()();

  /// JSON object of user-defined environment variables (D-132).
  TextColumn get envVars => text().nullable()();

  /// JSON list of extra macro folders passed to FreeCAD at launch (D-138).
  TextColumn get macroPaths => text().nullable()();

  TextColumn get buildId => text().references(Builds, #id, onDelete: KeyAction.restrict)();

  TextColumn get pythonVersion => text()();

  IntColumn get iconColor => integer().nullable()();

  /// Curated profile icon id (see `domain/profiles/profile_icons.dart`).
  TextColumn get icon => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  DateTimeColumn get updatedAt => dateTime()();

  DateTimeColumn get lastUsedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
