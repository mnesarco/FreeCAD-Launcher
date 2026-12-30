// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/data/database.dart';

import '../helpers/test_database.dart';

/// Columns added after schema v1, by table. Everything else existed in v1 (commit 196cd56).
const _addedColumns = {
  'builds': ['python_path', 'label'],
  'macros': ['license', 'size_bytes'],
  'installed_addons': ['pinned_at', 'source', 'source_path'],
  'profiles': ['sort_order', 'env_vars', 'icon', 'macro_paths'],
  'bundle_items': ['source', 'source_url', 'source_path'],
};

const _now = '2026-01-01T00:00:00.000Z';

void main() {
  test('upgrades a v1 database to the current schema and keeps its rows', () async {
    final reference = createTestDatabase();
    final current = await _tableSql(reference);
    await reference.close();

    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          for (final sql in current.values) {
            raw.execute(sql);
          }
          for (final MapEntry(key: table, value: columns) in _addedColumns.entries) {
            for (final column in columns) {
              raw.execute('ALTER TABLE $table DROP COLUMN $column');
            }
          }
          raw
            ..execute(
              'INSERT INTO builds (id, kind, version, channel, platform, arch, local_path, '
              'status, installed_at, updated_at) '
              "VALUES ('b', 'appimage', '1.0', 'stable', 'linux', 'x86_64', '/b', "
              "'installed', '$_now', '$_now')",
            )
            ..execute(
              'INSERT INTO profiles (id, name, build_id, python_version, created_at, updated_at) '
              "VALUES ('p1', 'Zeta', 'b', '3.11', '$_now', '$_now'), "
              "('p2', 'Alpha', 'b', '3.11', '$_now', '$_now')",
            )
            ..execute(
              'INSERT INTO installed_addons '
              '(id, profile_id, addon_id, display_name, installed_at, updated_at) '
              "VALUES ('a', 'p1', 'A2plus', 'A2plus', '$_now', '$_now')",
            )
            ..execute(
              'INSERT INTO macros '
              '(id, profile_id, name, file_name, source, installed_at, updated_at) '
              "VALUES ('m', 'p1', 'M', 'M.FCMacro', 'local', '$_now', '$_now')",
            )
            ..execute(
              'INSERT INTO bundles (id, name, created_at, updated_at) '
              "VALUES ('c', 'Base', '$_now', '$_now')",
            )
            ..execute(
              "INSERT INTO bundle_items (bundle_id, addon_id) VALUES ('c', 'A2plus')",
            )
            ..execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(db.close);

    expect((await db.buildsDao.getAll()).single.pythonPath, isNull);
    final addon = (await db.installedAddonsDao.getByProfile('p1')).single;
    expect(addon.source, 'catalog');
    expect(addon.pinnedAt, isNull);
    expect((await db.macrosDao.getByProfile('p1')).single.license, isNull);
    expect((await db.bundlesDao.getItems('c')).single.source, 'catalog');
    final profiles = await db.profilesDao.getAll();
    expect({for (final profile in profiles) profile.name: profile.sortOrder}, {
      'Alpha': 0,
      'Zeta': 1,
    });

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, db.schemaVersion);
    expect((await _tableSql(db)).keys, current.keys);
    for (final table in current.keys) {
      final columns = await db.customSelect("SELECT name FROM pragma_table_info('$table')").get();
      final expected = db.allTables.singleWhere((info) => info.actualTableName == table);
      expect(
        columns.map((row) => row.read<String>('name')),
        unorderedEquals(expected.$columns.map((column) => column.$name)),
        reason: table,
      );
    }
  });
}

Future<Map<String, String>> _tableSql(AppDatabase db) async {
  final rows = await db
      .customSelect(
        "SELECT name, sql FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' "
        'ORDER BY name',
      )
      .get();
  return {for (final row in rows) row.read<String>('name'): row.read<String>('sql')};
}
