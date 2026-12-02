# Plan — R-55: Per-profile environment variables

- **Status**: implemented (2026-12-02); live GUI check pending
- **Owner request**: configure environment variables in the profile create/edit dialog
- **Decision**: D-132
- **Effort**: M

## Goal

A profile can carry user-defined environment variables. They are applied to the FreeCAD launch
environment on top of the isolation env, previewed by "Show launch command", copied on duplicate
and round-tripped by the profile manifest.

## Confirmed choices (D-132)

| Choice | Result |
|---|---|
| Editor location | Shared create/edit profile dialog |
| Launcher-managed keys | Blocked in the editor (cannot break isolation) |
| Manifest | Included (`profile.environment`) |
| Scope | Launch only — pip, probes and the macro runner keep their current sanitized env |

## Design

**Storage** — schema v8 adds nullable `profiles.envVars` (JSON object text, no new table). `null`
or `{}` both mean "none"; encode stores `null` for an empty map so rows stay clean.

**Domain** — new `lib/domain/profiles/profile_env.dart` (pure, no imports from ui/state/data):

- `decodeProfileEnvironment(String? raw)`: tolerant, malformed JSON or non-string values are
  ignored (log once at the caller).
- `encodeProfileEnvironment(Map<String, String>)`: `null` when empty.
- `validateProfileEnvironment(Iterable<MapEntry>)` → issue enum: empty/invalid key
  (`^[A-Za-z_][A-Za-z0-9_]*$`), duplicate key (case-insensitive, Windows semantics), reserved key.
  Empty values are valid.
- `launcherManagedEnvironmentKeys`: every key `LaunchEnvironment.build` writes plus `HOME`
  (`FREECAD_USER_HOME`, `FREECAD_USER_TEMP`, `HOME`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME`,
  `XDG_CACHE_HOME`, `TMPDIR`, `TEMP`, `TMP`, `APPDATA`, `LOCALAPPDATA`,
  `APPIMAGE_EXTRACT_AND_RUN`). A test asserts the list covers the actual builder output so it
  cannot drift.
- `applyProfileEnvironment(Map<String, String> base, Map<String, String> user, BuildPlatform)`:
  applied last; on Windows matching is case-insensitive (remove the existing key first), on
  Linux/macOS exact. `PYTHON*` stays settable because the user is opting in explicitly.

**Launch** — `LaunchPlanBuilder.build` gains `Map<String, String> profileEnvironment = const {}`
and calls `applyProfileEnvironment` after `LaunchEnvironment.build`. `FreeCadRuntime.planFor`
forwards it; `ProfilesController._resolveLaunch` decodes `profile.envVars` and passes it. Both
`launch()` and `planFor()` (preview, Show launch command) go through `_resolveLaunch`, so no
extra wiring: `LaunchCommand.fromPlan` already diffs the plan env against the inherited env and
will list the user variables.

**Data/state** — `ProfilesRepository.create` gains `Map<String, String> environment = const {}`
(validated before the directory is staged); new `setEnvironment({profileId, environment})`
mirroring `setColor`; `duplicate` copies `source.envVars`. `ProfilesController` exposes
`setEnvironment` and passes the environment on create.

**UI** — `_ProfileFormDialog` gains an "Environment variables" section below the color row:

- rows of key + value `TextField`s (theme outline, D-059) with a delete icon; "Add variable"
  button; row list starts empty on create and from `decodeProfileEnvironment(profile.envVars)`
  on edit.
- inline validation under the section: invalid key, duplicate, reserved key. The Save/Create
  button is disabled while any issue exists (same pattern as the build guard).
- dialog content wrapped in a max-height scroll view (`MediaQuery.sizeOf(context).height * 0.6`)
  because the form can now grow.
- `_edit` calls `setEnvironment` only when the map changed; `_submit` passes the map on create.
- l10n keys: `profilesEnvironment`, `profilesEnvironmentHint`, `profilesEnvironmentAdd`,
  `profilesEnvironmentKey`, `profilesEnvironmentValue`, `profilesEnvironmentRemove`,
  `profilesEnvironmentInvalidKey`, `profilesEnvironmentDuplicate`, `profilesEnvironmentReserved`.

**Manifest** — `ManifestProfileInfo` gains `Map<String, String> environment`; codec writes
`profile.environment` and decodes it tolerantly (legacy manifests → empty; schema version stays
1). Export reads `profile.envVars`; import passes the valid, non-reserved entries to `create`
and logs (no new dialog) any skipped invalid/reserved entry.

## Files

- `lib/data/tables/profiles.dart`, `lib/data/database.dart` (+ generated `database.g.dart`
  migration v7→v8: `m.addColumn(profiles, profiles.envVars)`).
- `lib/domain/profiles/profile_env.dart` (new), `launch_plan.dart`.
- `lib/data/repositories/profiles_repository.dart`, `lib/state/profiles_controller.dart`.
- `lib/platform/launch.dart` (`planFor` parameter).
- `lib/ui/profiles/profile_dialogs.dart`, `lib/l10n/app_en.arb` (+ generated).
- `lib/domain/profiles/profile_manifest.dart`, `lib/state/profile_manifest_controller.dart`.
- Tests: `test/domain/profile_env_test.dart` (new), `launch_plan_test`, `test/data/`
  (migration + repository), `test/state/profiles_controller_test`,
  `test/domain/profile_manifest_test`, `test/ui/profiles_view_test` / dialog tests.
- Docs: spec 03 §2.3, spec 04 §4.1, spec 05 profiles table, `docs/user-guide.md`,
  `VERIFICATION.md`, `TASKS.md`, `STATUS.md`.

## Task breakdown

| Step | Work | Done when |
|---|---|---|
| R-55a | Domain helper + launch wiring (schema, codec, validation, apply, builder/runtime/controller) | Unit matrix green: decode/encode, validation (invalid/duplicate/reserved), apply on Linux/Windows/macOS, reserved list covers builder writes, preview contains the variables |
| R-55b | Repository/controller: create env, `setEnvironment`, duplicate copy | Repository round-trip + duplicate tests; `setEnvironment` Result path |
| R-55c | Dialog editor + l10n + scroll | Widget tests: add/remove row, invalid/duplicate/reserved disable Save, create and edit persist, existing dialog tests still green |
| R-55d | Manifest export/import | Round-trip test, legacy manifest decodes empty, invalid/reserved import entries skipped and logged |
| R-55e | Docs + verification | spec 03/04/05, user guide, VERIFICATION §R-55; `flutter analyze` clean, full suite green; live pass |

## Verification

- `flutter analyze`, `flutter test`, `build_runner` after the drift change.
- Migration v7→v8 on an in-memory DB and the real dev DB (profile rows keep working).
- Live pass on Linux: edit a profile, add `FREECAD_TEST_VAR=hello`, Save; reopen the dialog
  (persisted), open "Show launch command" (contains `FREECAD_TEST_VAR=hello`), launch a real
  build headless (`--version`, exit 0); confirm `FREECAD_USER_HOME` is rejected by the editor.
- Manifest export/import of that profile keeps the variable.

## Risks / notes

- Values are stored in plain text in the DB and shown by "Show launch command" (by design); the
  launch log does not record env values.
- Blocking is a UI/repository validation guard, not a security boundary; reserve list and
  `LaunchEnvironment` must stay in sync (tested).
- Launch-only by decision: pip/macro executions do not see these variables.
