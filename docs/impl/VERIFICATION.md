# VERIFICATION

How to prove work is done. Run the relevant section at the end of every session; run the
milestone exit section before declaring a milestone complete.

## 1. Common commands

```sh
flutter pub get
dart run build_runner build   # after schema/model changes
flutter analyze
flutter test
flutter run -d linux          # or -d windows / -d macos
```

Codegen freshness (CI and locally before commit):

```sh
dart run build_runner build
git diff --exit-code -- 'lib/**/*.g.dart'
```

Rules:

- No test may hit the network. HTTP is injected; fixtures live under `test/fixtures/`.
- Platform-specific tests are tagged `@Tags(['platform'])` and are allowed to spawn processes
  only in local/CI smoke runs, never in the fast unit suite.
- Never verify by "the UI looked fine" when a test can assert the behavior.

## 2. Milestone exit verification

### M1 — Foundation

- [ ] `flutter analyze` and `flutter test` green on Linux, Windows, macOS in CI
- [ ] `git diff --exit-code` after `build_runner` (generated files current)
- [ ] App starts and navigates all six sections on each OS
- [ ] In-memory drift tests cover every DAO
- [ ] Env-builder unit tests cover all three OS matrices

### M2 — Builds

- [ ] Stable build installs from the catalog on each OS and launches by hand
- [ ] Corrupted/mismatched SHA-256 is rejected and leaves no partial files
- [ ] Offline mode shows stale cached catalog with a warning; no crash
- [ ] Custom build import works for a local file (each OS) and a URL
- [ ] Custom executable import references the binary in place, rejects
      missing/non-executable files, and blocks non-executable picks (D-020)
- [ ] Custom executable Python is detected via the headless probe or the manual
      interpreter picker fallback (D-020)
- [ ] AppImage Python is detected without extraction via the headless macro probe (D-022)
- [ ] A local custom AppImage is symlinked into `builds/<id>/` (no duplicate bytes) and removing
      it leaves the original file intact (D-023)
- [ ] Importing a local file without a checksum performs no hashing; when a checksum is given,
      the UI shows the hashing stage/progress, then installing and detecting Python (D-024)
- [ ] Deleting a build used by a profile is blocked; unused build delete removes files
- [ ] Removing a build directory externally flips status to `missing` on restart
- [ ] Relabeling an installed build stores a trimmed label shown on every build surface
      (Installed tile, profile cards/detail, manifest picker, CLI `list`); clearing the field
      restores the version label (D-069)

Manual real-data test (Linux, network required, skipped by default):

```sh
FCL_REAL_INSTALL=1 flutter test test/manual/real_install_linux_test.dart
FCL_REAL_PROBE=1 flutter test test/manual/real_python_probe_test.dart
# override the probed binary: FCL_PROBE_BINARY=/path/to/FreeCAD
```

Windows equivalent (once a Windows machine/CI is available): run `7zr.exe` from
`third_party/7zip/` against the real FreeCAD `.7z`; macOS: verify `hdiutil` attach/copy/detach
and quarantine handling.

### M3 — Profiles and launch

- [ ] Two profiles on one build: `user.cfg`, `Mod/`, macros, `AdditionalPythonPackages`,
      `temp/` are independent (documented with paths in the session log)
- [ ] `freecad-launcher run "<profile>"` works from a fresh shell after wrapper install
- [ ] "Show launch command" output, when pasted into a shell, reproduces the launch
- [ ] AppImage on a FUSE-less system launches via the extract-and-run fallback
- [ ] macOS `.app` launches from `builds/` with quarantine handled

Manual real-data checks (Linux, skipped by default):

```sh
FCL_REAL_LAUNCH=1 flutter test test/manual/real_launch_linux_test.dart
FCL_REAL_WRAPPER=1 flutter test test/manual/cli_wrapper_linux_test.dart
FCL_REAL_ISOLATION=1 flutter test test/manual/isolation_e2e_linux_test.dart
# override the binary with FCL_LAUNCH_BINARY / FCL_WRAPPER_TARGET
```
- [ ] Create/duplicate failures leave no partial `profiles/<id>.part` directories or DB rows
      (D-028)
- [ ] Duplicate asks config-only vs full payload and copies the chosen contents

### M4 — Addons and Python

- [ ] Real workbench installs into `Mod/`, appears in FreeCAD's AddonManager, and only in
      that profile
- [ ] Addon with `requirements.txt`: consent flow shown; imported module resolves in FreeCAD
- [ ] Addon update creates a backup and leaves a working install
- [ ] Addon remove deletes only that profile's copy
- [ ] Addon with embedded `.FCMacro` files (e.g. LiveSectionAnalyzer) copies them into
      `<profile>/Macros/` and matches the AddonManager digest/manifest (D-126); remove deletes
      them
- [ ] Concurrent downloads work; cancel leaves no `.part` files
- [ ] Module installed in profile A is not importable in profile B

### M5 — Collections, macros, config, export

- [ ] Bundle export → import on another machine/OS installs the same addon set
- [ ] Bundle apply preview matches executed actions
- [ ] Macro installed via catalog appears in FreeCAD's Macro menu only in its profile
- [ ] Config backup/restore round-trips `user.cfg`
- [ ] Manifest export/import recreates a profile; absolute-path issues are reported

### M6 — Updates and polish

- [ ] Addon and build update badges appear only when newer content exists
- [ ] Pinned addons never badge or update in that profile; other profiles still see their own
      updates; bundle apply reports them as skipped; the v3 → v4 migration opens an old DB
- [ ] Manifest export/import round-trips pinned addons
- [ ] Batch update applies only confirmed items and reports per-item results
- [x] All screens pass the state checklist below (see the M6-07 matrix)
- [x] Keyboard shortcuts from `../spec/03-ux.md` §4 work
- [x] Warm startup < 2 s measured on the dev machine (numbers recorded)

M6-09 timings (release build, warm data root, 3 runs): wall to first frame 553/559/561 ms;
in-process bootstrap 14–23 ms, first frame 142–186 ms; addon/macro catalog parses moved off the
UI isolate (176 addons, 262 macros).

### M6-07 state coverage pass (2026-09-20)

Legend: **live** = seen in the running app, **test** = widget/unit test, **code** = handled but
not exercised automatically, **n/a** = not applicable. Overflow means long text/rows do not
overflow (ellipsis/wrap or a regression test). "Offline/stale" means cached catalogs with a
stale banner; local DB screens are n/a.

| Screen | Loading | Empty | Filtered-empty | Error | Offline/stale | Partial data | Overflow |
|---|---|---|---|---|---|---|---|
| Home | n/a | live | n/a | n/a | n/a | n/a | live |
| Profiles list | code | test | n/a | test | n/a | code (missing/broken chips) | test |
| Profile → Overview | n/a | code | n/a | code | n/a | code | live |
| Profile → Addons | n/a | test | n/a | code (pin/remove snackbars) | n/a | test (icons fall back when the catalog is not cached) | test |
| Profile → Python | n/a | test | n/a | code (inline install errors) | n/a | code | test |
| Profile → Macros | n/a | code | n/a | code | n/a | live (reconcile drops missing files) | test |
| Profile → Config | n/a | code ("created on first launch") | n/a | code | n/a | live | live |
| Profile → Backups | code | code (no snapshots) | n/a | test (manifest import) | n/a | code | test |
| Versions → Installed | n/a | live | n/a | code (verify/remove snackbars; rename label validation) | n/a | code (missing/broken badges) | test (tile overflow, rename/reset) |
| Versions → Available | code (install progress) | code | n/a | code (catalog error state) | code (stale banner) | live (installed badge) | live |
| Versions → Custom | code (import stages) | n/a | n/a | code (validation + Python fallback dialog) | n/a | n/a | live |
| Addons → Catalog | code | live | live | code (catalog load failed state) | code (stale banner) | live (installed/update badges) | live |
| Addons → Collections | test | test | n/a | test | n/a | test (not-in-catalog items) | live |
| Addons → addon picker | code | n/a | code | test (catalog unavailable) | n/a | n/a | code |
| Macros → Installed | n/a | test | n/a | code | n/a | live | test |
| Macros → Catalog | code | live | code | code | code (stale banner) | live (installed-in-N chip) | live |
| Settings | n/a | n/a | n/a | live (wrapper/cache/bundle snackbars) + test (open-folder failure) | n/a | live (cache sizes 0 B when empty) | live |
| Jobs dialog | n/a | code (no jobs) | n/a | test (failed + retry) | n/a | n/a | live |
| Updates sheet | code | code (all up to date) | n/a | test (apply failures) | code (no catalog) | n/a | live |

Known gaps (not v0.1 blockers): spec 03 §2.1's "Guided setup" wizard and recent-jobs list on
Home are deferred (the dashboard, first-run checklist, stats, last-used launch, update check and
news feed landed in M6-12/D-067); the diagnostics `gatekeeper` result is `notApplicable` outside
macOS. The addon picker previously showed "No matching addons" even when the catalog was
unavailable; fixed in M6-07 with a widget test.

Fix (2026-09-21): open-folder/reveal buttons spawned `xdg-open` without the parent environment
and swallowed failures, so they did nothing on Linux. `FileActions` now inherits the environment
and throws `FileActionException` on non-zero exits; Settings and the profile Config tab show a
failure snackbar. Covered by `test/platform/file_actions_test.dart` (env inheritance, reveal
target, exception).

R-13 (2026-10-01, D-090): the profile Overview `Log` row is a clickable link that opens the
launch log with the OS default application (`FileActions.open`); failures show a snackbar.
Covered by `test/ui/profiles_view_test.dart` (asserts `xdg-open <log path>`).

### R-25 visual refresh (2026-10-03)

- [x] `flutter analyze` clean; `flutter test` 634 green (9 platform probes skipped); the suite
      includes `test/ui/app_theme_test.dart` (brand seed, `AppStatusColors`, card/button shape
      policy), `test/ui/compact_badge_test.dart` (six tones and the empty-state bubble) and the
      updated Home hero tests
- [x] `test/ui/a11y_test.dart` passes the labeled-tap-target, Android tap-target and text-contrast
      guidelines with the new theme (the dark hero gradient end was lightened so the quick
      actions keep ≥ 4.5:1 contrast)
- [x] Live Linux pass (2026-10-03, dev machine, 1280×720): app launched from the branch, all six
      sections rendered in dark and light with no overflow and zero runtime errors; the theme was
      switched to Light in Settings and survived a hot restart (persisted `theme_mode`)
- [x] README screenshots (`docs/images/*.jpg`) recaptured from the refreshed light theme

R-27 (2026-10-03, branch `profile-catalog-pickers`): profile-context catalog pickers for addons
and macros (D-107). `test/ui/profile_addons_picker_test.dart` (4 tests) and
`test/ui/profile_macros_picker_test.dart` (2 tests) cover the header/empty entry points,
text/`#tag` filtering, the installed badge/disabled rows, the requirements-consent gate (cancel
aborts) and the install call arguments; the install side effects stay covered by the controller
tests. `collections_view_test` and `addons_view_test` prove the shared-picker refactor is
behavior preserving. Live pass: the dialogs were opened from the real Addons and Macros tabs,
searched, and the installed/disabled rows verified without installing into the owner's profiles.

R-28 (2026-10-03, same branch): Profile ▸ Addons removal reuses the shared
`removeAddonFromProfile` dialog (also used by the catalog detail); the widget test in
`profile_addons_picker_test` covers cancel (no call) and confirm (remove called with the profile
id + `Addon removed` snackbar). The profile tab now matches the Macros/Python rows (card layout,
trash action, 8 px header separation) — R-27e.

R-26 (2026-10-03, same branch): addon/macro catalog bitmaps now render through the shared
`RasterIcon` at native resolution with `FilterQuality.high` and anti-aliasing (the pre-downscale
`cacheWidth` in `MacroIcon` is gone), while SVG detection is shared and BOM-safe; XPM/missing
icons still fall back per D-076. `test/ui/raster_icon_test.dart` covers the SVG detection, the
filter flags and the addon SVG/bitmap dispatch; a live GDK_SCALE=2 pass (DPR ≈ 1.6) on Macros
and the Addons catalog showed smooth upscaling and crisp vector icons.


### M7 — Linux v0.1 completion

- [x] Linux manual smoke matrix (`§4` Linux column) completed (M7-06, 2026-09-24)
- [x] AppImage builds reproducibly locally (S5/M7-01) and runs on the host with/without FUSE
- [x] `LICENSE` and `THIRD_PARTY_NOTICES.md` present; SPDX headers on sources; the AppImage
      ships both under `/usr/share/doc/freecad-launcher/` (M7-03/D-074, 2026-09-24)
- [x] README + user guide written, links checked, screenshots current (M7-04, 2026-09-24;
      screenshots recaptured from the current build 2026-10-01, R20)
- [x] No secrets or tokens in logs or artifacts — debug-bundle review (M6-06), notices/scripts
      scanned, v0.1 has no token support (OQ-3 deferred)

S5 (D-068) pre-checks: two consecutive local builds produced identical AppImage/zsync hashes
(`a83b1ffb…` / `9da830f1…`); host runs pass with FUSE and extract-and-run; clean ubuntu:24.04
and fedora:41 containers print the version and exit 0.

M7-01 (D-071) productionization checks (2026-09-21):

- [x] `packaging/check_version.sh` passes; a mismatched tag (`v0.2.0` vs `0.1.0`) fails; CI pins
      Flutter 3.41.4 and runs the check.
- [x] `build_appimage.sh` aborts on placeholder `APPIMAGE_OWNER`/`APPIMAGE_REPO` unless
      `ALLOW_PLACEHOLDER_UPDATE_INFO=1`.
- [x] Full hicolor icon tree (16–512 px) staged plus `.DirIcon`; `desktop-file-validate` OK.
- [x] Local build `721cdb2b…` (29,903,352 bytes): `sha256` sidecar verifies, host FUSE and
      extract-and-run `--version` exit 0, and three consecutive packaging runs produce identical
      AppImage/zsync hashes (`a5c38072…`).
- [x] Clean `ubuntu:24.04` and `fedora:41` (Xvfb + Mesa, the S5 desktop-baseline proxy): CLI
      `--version` exit 0, GUI window opens (first frame 53–104 ms), no gdk-pixbuf/GTK asset
      errors.
- Note: the GTK runner initializes before Dart `main`, so even `--version` needs a `DISPLAY`;
  the release smoke test runs under `xvfb-run`. Truly minimal headless containers cannot run the
  AppImage because `libX11` is treated as desktop baseline by the AppImage excludelist.
- Clean VMs remain open for M7-05.

### M8 — Packaging, CI & cross-platform release (deferred, D-072)

- [x] Manual GitHub run of `appimage-release.yml` (2026-10-01, run 36810294004): AppImage built,
      sidecar verified and smoke-tested on CI (`--version` under Xvfb); artifact downloaded and
      re-verified locally (29.9 MB, `sha256sum -c` OK, `FreeCAD Launcher 0.1.0`)
- [x] GitHub Release published with `FreeCADLauncher-<ver>-x86_64.AppImage` + SHA-256 + zsync
      (`v0.1.0` pre-release, 2026-10-01, created by the manual `appimage-release.yml` run
      36812429637; assets match the CI-built artifact)
- [x] Release workflow: matrix tests, changelog, release creation; release notes contain no
      tokens (generated by the workflow; checksums verified on CI and locally)
- [x] First CI matrix run green on GitHub (ubuntu + windows; macOS removed per D-083, tests
      Linux-only per D-082)
- [x] `flutter test` green on Windows and Linux in CI after the M8-06 portability fixes
      (run 36897077869, 2026-10-01; Windows 576 passed / 14 skipped)
- [x] Windows portable zip built by the release workflow (manual run 36898044793, 2026-10-01):
      `FreeCADLauncher-0.2.0-windows-x86_64.zip` (15.4 MB), `sha256sum -c` OK, POSIX zip entry
      names, `7zr.exe` present and hash-identical to D-018 (`ad4c82fa…`), license/notices/README
      bundled, `freecad_launcher.exe --version` smoke-tested on CI
- [x] Windows artifact extracted and launched on a clean Windows machine (2026-10-01, D-094):
      startup, every catalog load and downloads verified with the run 36907901612 artifact; after
      R-14/D-095, R-15/D-096 and R-17 the owner ran the full §4 smoke matrix with the run
      36941684639 artifact and all scenarios passed. The TLS-inspection VM was not re-checked
      (AV/TLS caveat documented in the user guide)
- [x] GitHub Release creation path exercised for tagged/manual publishes (both OS artifacts): the
      tag path with `v0.3.0` (run 36943644212) and the manual `workflow_dispatch`
      `create_release=true` input path with `v0.4.0` (run 36947395864)
- [x] Cross-platform release `v0.3.0` (tag push `v0.3.0` → `release.yml`, run 36943644212): the
      `publish` job created the release with `FreeCADLauncher-0.3.0-windows-x86_64.zip` +
      `.sha256` and `FreeCADLauncher-0.3.0-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars
      verified locally after download from the release page (release later withdrawn by the owner,
      D-100)
- [x] Pre-release `v0.4.0` (manual `create_release=true`, tag `v0.4.0`, `prerelease=true`, run
      36947395864): `FreeCADLauncher-0.4.0-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.0-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars verified from
      the release page; tag points at `b8e17f7` (Linux regression fixes R-18..R-20)
- [x] Pre-release `v0.4.1` (manual `create_release=true`, tag `v0.4.1`, `prerelease=true`, run
      36955018205): `FreeCADLauncher-0.4.1-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.1-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars verified from
      the release page; tag points at `0c61e25` (Python install-dialog fix R-22)
- [x] Pre-release `v0.4.2` (manual `create_release=true`, tag `v0.4.2`, `prerelease=true`, run
      37080913815): `FreeCADLauncher-0.4.2-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.2-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars verified from
      the release page, AppImage `--version` = 0.4.2 (exit 0) and the zip contains
      `7zr.exe`/license/notices; carries the Home “Recent profiles” work and cache guards
      (B-18, R-24, D-104/D-105)
- [x] Pre-release `v0.4.3` (manual `create_release=true`, tag `v0.4.3`, `prerelease=true`, run
      37148725010): `FreeCADLauncher-0.4.3-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.3-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars verified after
      download, AppImage `--version` = 0.4.3 (exit 0) and the zip contains
      `7zr.exe`/license/notices; carries the R-25/R-26 visual refresh (D-106), squash-merged into
      `devel` (`1dc65b6`, bump `b9bdbed`)
- [x] Pre-release `v0.4.4` (manual `create_release=true`, tag `v0.4.4`, `prerelease=true`, run
      37162641299): `FreeCADLauncher-0.4.4-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.4-x86_64.AppImage` + `.sha256` + `.zsync`; both sidecars verified after
      download, AppImage `--version` = 0.4.4 (exit 0) and the zip contains
      `7zr.exe`/license/notices; carries the profile-context catalog pickers (R-27/D-107), tab
      consistency (R-27e), addon remove (R-28) and the icon box-fit (R-26), fast-forward-merged
      into `devel` (`95bc3b7`, bump `f3ca5d4`)
- [x] Pre-release `v0.4.5` (manual `create_release=true`, tag `v0.4.5`, `prerelease=true`, run
      37263850706): `FreeCADLauncher-0.4.5-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.5-x86_64.AppImage` + `.sha256` + `.zsync`; appimage/windows/publish all
      green, both sidecars verified after download (`sha256sum -c` OK), AppImage `--version` =
      0.4.5 (exit 0) and the zip contains `7zr.exe`/`LICENSE`/`README.md`/notices; carries B-19
      (`<depend>` dependencies), B-20 (AppImage macro Python execution), R-29 (create profile →
      detail), R-30/D-113 (symlinks skipped with warnings) and the Windows env hardening
- [x] Pre-release `v0.4.9` (manual `create_release=true`, tag `v0.4.9` on `e3ca073`,
      `prerelease=true`, run 37371511156): platform metadata alignment (M8-07/D-116) + data-root
      regression fix (M8-08/D-117); the Windows job was cancelled once by a GitHub hosted-runner
      outage and passed on rerun; `FreeCADLauncher-0.4.9-windows-x86_64.zip` + `.sha256` and
      `FreeCADLauncher-0.4.9-x86_64.AppImage` + `.sha256` + `.zsync` published; both sidecars
      verified after download, AppImage `--version` = 0.4.9 (exit 0)
- [x] M8-07 metadata/data-root (D-116): `AppPaths.resolve` unit tests cover the pinned Windows
      root, the legacy-dir rename, pinned-root precedence, the failed-move fallback (legacy root +
      warning) and a missing `APPDATA`; `packaging/windows/check_version_info.ps1` asserts the exe
      `LegalCopyright`/`CompanyName`/`ProductName`/`ProductVersion` and is wired into the CI and
      release Windows jobs; `flutter analyze` clean, 709 tests green (10 skipped); CI green on
      `09c4ded` (run 37362656403, `windows-latest` build + metadata guard and `ubuntu-latest`)
- [x] M8-08 data-root regression (D-117): resolver tests (pinned vs legacy `config.db`,
      precedence, empty legacy dir, missing `APPDATA`) and `DataRootRepair` tests (rewrites only
      existing mapped targets, case-insensitive prefix, unrelated/identical-root no-ops);
      analyze clean, 713 tests green (10 skipped)
- [ ] M8-08 live Windows retest: an install whose data was moved by 0.4.8 recovers (builds show
      Installed, no Broken) and a legacy-only install keeps its directory untouched — pending a
      Windows machine (the B-16 smoke is also on hold)
- [ ] macOS artifacts built, installed and launched on clean machines (M8-04, OQ-1)
- [ ] Clean-machine Linux first-run flow completes with the published AppImage (M8-05)
- Note (D-100): `v0.1.0`–`v0.3.0` releases were withdrawn by the owner; `v0.4.15` is the current
  release (pre-release) and the `0.4.x` line continues. The entries above document the
  historical verification; the tags still exist.

## 3. UI state checklist (per screen)

For every list/detail screen, verify all of: loading, empty, filtered-empty, error,
offline/stale, partial-data (some files missing), and long-content overflow.

For every job: queued, running, cancel requested, cancelled, failed (with retry), completed.

## 4. Manual smoke matrix (v0.1)

Record results in the `STATUS.md` session log (date, OS, FreeCAD version, result, notes).

| Scenario | Linux | Windows | macOS |
|---|---|---|---|
| Install latest stable build | ✅ 2026-09-24 — 1.1.3 AppImage (782.8 MiB), Python 3.11 detected (M7-06); post-upgrade re-run 2026-10-02 — real catalog install with the upgraded app (B-16, owner-verified, no issues) | ✅ 2026-10-01 — 1.1.3 `.7z` extracted with the bundled `7zr.exe`, Python probed (owner matrix pass, artifact run 36941684639) | |
| Install a weekly build | ✅ 2026-09-30 — real `weekly-2026.09.30` AppImage (767.3 MiB, checksum verified, Python 3.13 probed, headless `--version` = FreeCAD 26.3.0); two profiles created/launched isolated on it (B-01d) | | |
| Install a legacy build | ✅ 2026-10-16 — real 1.0.2 conda AppImage: published SHA-256 verified, installed as a managed copy (795,892,216 bytes), headless launch exit 0 (`real_install_linux_test`); catalog derivation + stable→legacy flip verified against the real catalog (`real_stable_line_test`) | | |
| Create two profiles, verify isolation | ✅ 2026-09-30 — real 1.0.2: distinct markers in `FREECAD_USER_HOME`/`TMPDIR`/`Mod`, inherited `HOME` passed through, no `home/` dir (R-09; M3-10) | ✅ 2026-10-01 (same pass) | |
| Launch from app | ✅ 2026-09-24 — GUI launch (1.1.3), running badge, log, exit tracking; headless M3-04/M3-05; post-upgrade profile launch smoke 2026-10-02 (B-16, owner-verified) | ✅ 2026-10-01 (same pass) | |
| Launch via CLI wrapper | ✅ 2026-09-19 — wrapper ran the built CLI (M3-09) | ✅ 2026-10-01 (same pass) | |
| Install addon from catalog | ✅ 2026-09-19 — real A2plus install (M4-03); catalog renders live 2026-09-24 | ✅ 2026-10-01 (same pass) | |
| Install addon requirement via pip | ✅ 2026-09-19 — real `six` install/uninstall (M4-06/M4-07) | ✅ 2026-10-01 (same pass) | |
| Install addon `<depend>` dependencies | ✅ 2026-10-04 — real Ondsel-Lens from the catalog: `<depend>` parsed (pyjwt/requests/tzlocal), probe skipped system-available `requests`/PyJWT, pip installed `tzlocal` into the profile, `python_packages` rows recorded with `source=addon:Ondsel-Lens`, `import tzlocal` verified (B-19, `real_addon_dependencies_test`); real catalog parse check: 67 addons with `<depend>`, Beltrami → Curves + numpy/scipy + part/sketcher/spreadsheet (`real_addon_catalog_test`) | | |
| Install dependent addons / optional checkboxes | ⚠ controller + widget tests (dependent addon ordering, optional addon/Python selection, failure leniency, removal warning); no live multi-addon install | | |
| Update an outdated addon | ✅ 2026-09-19 — real A2plus install → update (backup) → remove (M4-04) | | |
| Install addon from repository URL + ref | ✅ 2026-10-01 — real `https://github.com/obelisk79/FreeCAD-Nxt` @ `main` installed via Addons → Custom (`Mod/FreeCAD-Nxt`, package.xml 0.3.1, DB `source=repo`, stored URL); removed afterwards (B-10b) | ✅ 2026-10-01 (same pass) | |
| Install addon from a local archive | ✅ 2026-10-01 — real `nxt.zip` installed (`Mod/nxt`, DB `source=zip` + `sourcePath`); removed afterwards (B-10c) | ✅ 2026-10-01 (same pass) | |
| Dev-link a local addon folder | ✅ 2026-10-01 — working copy symlinked as `Mod/FreeCAD-Nxt`, live edit visible through the link, remove deleted only the link (source intact) (B-10d) | ✅ 2026-10-01 (same pass; Developer Mode) | |
| Install a custom addon into another profile | ✅ 2026-10-01 — copied the `FreeCAD-Nxt` dev link from Development into Production 1 via the Custom tab action (profile picker hides profiles that already have it); copy removed, original and source intact (B-10f) | | |
| Enable/disable an installed addon | ✅ 2026-10-01 — real toggles on Development: File Explorer (managed) and Nxt (dev link) wrote/removed `ADDON_DISABLED` (managed marker under the profile `Mod/`, dev-link marker in the working copy); UI shows the Disabled badge and dimmed row (B-15a) | ✅ 2026-10-01 (same pass) | |
| Apply a bundle | ⚠ planner/runner/UI tests only (M5-02); no live apply | | |
| Install + manage a macro | ✅ 2026-09-19 — real catalog install (M5-04/M5-05); Installed list live 2026-09-24 | ✅ 2026-10-01 (same pass) | |
| Export/import profile manifest | ✅ 2026-09-20 — codec/controller/UI + cross-OS test (M5-07) | ✅ 2026-10-01 (same pass) | |
| Offline start with cached catalog | ✅ 2026-09-19 — stale/cached states with warning (M4-01/M6-07) | ✅ 2026-10-01 (same pass) | |

Legend: ✅ verified (date, session) · ⚠ tests only · empty = not done. M7-06 (2026-09-24) findings
filed as R-03..R-07 and fixed the same day (unit/widget tests plus live re-checks); Windows/macOS
columns are deferred to M8.

Note (Windows, 2026-10-01, M8-03/D-094): on a clean Windows machine (different from the
TLS-inspection VM) the artifact from run 36907901612 started, loaded all catalogs and completed
downloads. The first full-matrix attempts exposed three blockers, all fixed and covered by tests:
R-14/D-095 (`FileSystemException` — colon build IDs used as directory names), R-15/D-096
(7zr `CreateProcessW` ERROR_INVALID_PARAMETER from an empty environment block) and R-17
(`PathNotFoundException` in the recursive size walk over a >260-char FreeCAD path). The owner
then ran the full smoke matrix with the artifact from run 36941684639 and **all scenarios
passed**. Windows rows not covered by that pass: weekly build install, addon update (needs an
outdated addon), custom-addon copy into another profile, and bundle apply (tests-only on every
OS). Known Windows caveats stay documented: unsigned zip/SmartScreen, dev links need Developer
Mode, Qt registry state is shared across profiles.

### B-19 (2026-10-04, branch `b19-addon-dependencies`)

FreeCAD `package.xml` `<depend>` support: parser + pure resolver (D-108), batched
`PythonPackageProbe` with stdlib fallback (D-110), unified install pipeline with dependency
ordering/provenance/leniency (D-111) and one consent dialog (D-109). Evidence:

- Unit/domain: `addon_dependencies_test` (14 cases: types, optional casing, internal
  normalization, automatic fallback, installed-addon recursion, cycles, ordering, dedupe,
  availability filter, merge), catalog parser wiring, stdlib list sanity.
- Platform: `python_package_probe_test` (parsing, PYTHONPATH, failure→null, no launch without
  candidates).
- Controller: `addons_controller_test` dependency group (dependent addon + pip ordering, probe
  skip, lenient dependent failure, cancel discard, `dependentsOf`, custom staged `<depend>`);
  `bundle_apply_controller_test`, `profile_manifest_controller_test` updated to selections.
- Widget: `addon_dependencies_dialog_test` (sections, optional checkboxes, addon-only/cancel,
  invalid/unresolved), `profile_addons_picker_test` (consent gating, “Required by” removal
  warning).
- Manual (gated): `real_addon_dependencies_test` (`FCL_REAL_DEPS=1`) — real Ondsel-Lens install
  from GitHub with probe skip + pip + import check, 3 s; `real_addon_catalog_test`
  (`FCL_REAL_CATALOG=1`) — real catalog dependency resolution (Ondsel-Lens, Beltrami).
- **Live desktop pass (2026-10-04, isolated `XDG_DATA_HOME`)**: real UI, profile `Tes2` on the
  stable 1.1.3 AppImage with no extracted tree — Profile ▸ Addons → Add addon → Ondsel-Lens →
  Install showed the dependency dialog in ~1 s (pyjwt/requests/tzlocal, no extraction); “Install
  dependencies” ran the AppImage extraction with `Preparing Python (N files)` job progress, the
  full probe filtered bundled `requests`, pip installed pyjwt+tzlocal (`source=addon:Ondsel-Lens`)
  and the addon appeared in the profile. This pass caught and verified the fix for the original
  owner report (silent extraction before consent, B19-2).
- Not yet live-checked: optional checkbox installs, dependent-addon load inside FreeCAD,
  bundle/batch optional selection.

### B-20 (2026-10-04, branch `b19-addon-dependencies`)

AppImage Python execution via headless macros (D-112), removing the persistent
`builds/<id>/extracted/` tree on FUSE systems. Evidence:

- Platform: `freecad_macro_runner_test` (headless args, isolated env, tagged payload, cleanup,
  FUSE fallback retry), `pip_runner_test` (in-image pip macro, log + result, failure, exactly-one
  target), `python_package_probe_test` (in-image availability, no payload → null),
  `python_execution_test` (FUSE/interpreter/legacy selection).
- Controller: `addons_controller_test` and `python_controller_test` assert the AppImage path is
  passed to pip (no interpreter resolution/extraction) when FUSE is available and the legacy
  interpreter path otherwise.
- Manual prototype on the real 1.1.3 AppImage: in-process pip installed `tzlocal` to `--target`;
  availability macro (`requests`, `math`) ran in **0.96 s**.
- **Live desktop pass** on an isolated `XDG_DATA_HOME` with a symlinked AppImage and no
  `extracted/`: catalog Ondsel-Lens install (dialog instant; macro pip installed pyjwt+tzlocal,
  bundled `requests` filtered; row `source=addon:Ondsel-Lens`, `has_requirements=1`) and Python
  tab `six` install (macro pip). The data root stayed at **7.5 MB** (no extraction; only
  `cache/pip` + logs) and no FreeCAD mount processes remained.
- Not verified live: FUSE-less fallback (unit-tested only).

### R-30 (2026-10-04, `devel`)

Archive symlink policy (D-113): the extractor skips symlink entries instead of failing, reports
them, and the addon install surfaces a “Some files were skipped” dialog. Evidence: unit tests
(extractor skip + report + rest extracted, installer propagation, controller `installWarnings`),
warnings-dialog widget test, and the real `HistoryWorkbench-release.zip` (495 entries) extracting
with the 3 expected skips and `package.xml` + workbench resources present.

### R-31 (2026-10-05, `devel`)

Windows portable zip self-containment (D-114): the zip bundles the Microsoft Visual C++ runtime
app-local so a clean machine without the system-wide redistributable can start
`freecad_launcher.exe`. Evidence:

- `packaging/windows/build_portable.ps1` resolves the VS x64 CRT redist folder via `vswhere`
  (`$env:VCToolsRedistDir` fallback), copies every `*.dll` from it next to `freecad_launcher.exe`,
  requires `vcruntime140.dll`/`vcruntime140_1.dll`/`msvcp140.dll` in the staged bundle and in the
  written zip, and fails the build otherwise (CI exercises the full path).
- `THIRD_PARTY_NOTICES.md` gained the “Microsoft Visual C++ runtime” section via
  `tool/generate_third_party_notices.dart` (regenerated, deterministic); the CI drift check runs
  on the committed file.
- `flutter analyze` clean; 698 tests green (10 platform probes skipped).
- Release workflow no-publish run **37323499192** (`devel` `0793158`): appimage/windows green, publish
  skipped; the downloaded `FreeCADLauncher-0.4.6-windows-x86_64.zip` sidecar verifies and the zip
  carries the full app-local runtime set (`concrt140`, `msvcp140`/`_1`/`_2`/`_atomic_wait`/
  `_codecvt_ids`, `vccorlib140`, `vcruntime140`/`_1`/`_threads`).
- `v0.4.6` publish run **37324089592** (manual `create_release=true`, tag `v0.4.6`,
  `prerelease=true`): all jobs green; both assets re-verified after download from the release page
  (`sha256sum -c` OK), AppImage `--version` = 0.4.6 (exit 0), release zip contains the runtime DLLs.
- Residual: no Windows machine without the redistributable was available for a live no-redist
  start; the app-local load path is Microsoft-documented and the DLLs are inside the zip.

### R-32 (2026-10-05, `devel`)

Windows addon-dependency install popped FreeCAD's “unrecognised option '-m'” dialog because the
asset-name `pyXY` hint stored `FreeCAD.exe` as `builds.pythonPath` and pip executed it (D-115).
Evidence:

- `python_probe_test`: a known version alone yields version-only detection (no `python`, no
  process); with `bin\python.exe` present the probe is executed and the real path is returned;
  probe failure keeps the hint version without fabricating an interpreter; the AppImage hint
  fallback is version-only.
- `python_env_test`: a stored path equal to the build executable, or naming `FreeCADCmd`, is
  ignored and discovery returns `bin\python.exe`; the custom stored-interpreter preference is
  unchanged.
- `pip_runner_test`: a FreeCAD executable is refused (`ArgumentError`) without spawning a process;
  the interpreter probe now runs with a sanitized Python environment.
- `flutter analyze` clean; 703 tests green (10 platform probes skipped).
- **Release**: `v0.4.7` published as a pre-release (manual `create_release=true`, run
  37341658955; appimage/windows/publish all green) with the AppImage + sidecars/zsync and the
  Windows zip + sidecar; both sidecars verified after download, AppImage `--version` = 0.4.7
  (exit 0), the zip carries `7zr.exe`, license/notices and the app-local MSVC runtime DLLs.
- Not verified live: no Windows retest yet (install an addon with `<depend>` packages using the
  published `v0.4.7` and confirm the pip log shows `bin\python.exe`; existing builds are healed at
  install time).

### R-33 (2026-10-05, `devel`)

Windows-only `Unhandled Exception: Bad state: StreamSink is closed` console spam during launches
(the app kept working): `ProfilesController._trackLaunch` closed the launch log `IOSink` after the
5 s stdout/stderr drain timeout, but `Future.timeout` does not cancel the `listen(logSink.add)`
subscriptions, so a late pipe chunk from a process whose stdio outlives it (inherited write handles
on Windows) hit the closed sink (`_Socket._onData` → `_StreamSinkImpl.add`). Evidence:

- `profiles_controller_test` “ignores pipe output that arrives after the process exit”: the fake
  process exits while its stdout/stderr controllers stay open (new
  `FakeProcessHandle.exitWithoutClosingStreams`), a short injected `logDrainTimeout` forces the
  drain timeout, and afterwards the test writes a late chunk and asserts the log keeps the
  pre-exit content with no unhandled `StateError`. The test was verified to **fail on the old
  code** (cancel calls removed) and pass with the fix.
- `flutter analyze` clean; 714 tests green (10 platform probes skipped).
- Not verified live: no Windows retest yet (launch a profile and confirm the console stays clean
  after the process exits and a lingering child pipe closes).

### R-34 (2026-10-05, `windows-1`)

Windows weekly profile: addon `<depend>` pip install failed with `ssl` unavailable
(`WARNING: Disabling truststore since ssl support is missing`,
`The 'ssl' module is unavailable but required for HTTPS URLs`). The bootstrap diagnostics added in
this fix produced the exact error on the owner's machine:
`ImportError: cannot import name 'RAND_pseudo_bytes' from '_ssl'` at `Lib/ssl.py:109`. Root cause:
both 1.1 bundles ship the same stale Python 3.11-era `Lib/ssl.py` (byte-identical md5
`e5498196…` in 1.1.3 and weekly-2026.10.01), but Python 3.11's `_ssl` still exports
`RAND_pseudo_bytes` while 3.13 removed it (verified with `strings` on both `_ssl.pyd`). Interpreter
pip now runs through a generated bootstrap (D-118) that aliases the missing symbol before importing
`ssl`, registers the interpreter's `bin`/`DLLs` with `os.add_dll_directory` (Windows), logs the
interpreter identity and any `ssl` traceback, then runs pip with `runpy`. Evidence:

- `pip_runner_test`: interpreter installs pass the generated `run_pip.py` plus the unchanged
  `install --upgrade --target … --disable-pip-version-check --no-warn-script-location` arguments;
  the bootstrap contains `RAND_pseudo_bytes`, `os.add_dll_directory`, `import ssl` and
  `runpy.run_module("pip"`; the AppImage-macro tests are unchanged.
- Reproduced the Windows failure on Linux: Python 3.13.11 + the archive's stale `ssl.py` on
  `PYTHONPATH` fails `import ssl` with the same `RAND_pseudo_bytes` error; the extracted bootstrap
  then logs `patched _ssl.RAND_pseudo_bytes for a stale ssl.py`, `ssl OpenSSL 3.5.4` and installs
  `pyjwt`/`tzlocal` through pip 26.2.1. A plain Python 3.13 + pip 26 smoke (healthy `ssl.py`) also
  passes, and `real_pip_install_test` passes with the system Python (pip 24).
- `addons_controller_test`: dependency failures are recorded under `profile-1:WithReqs` and no
  packages are recorded; `profile_addons_picker_test`: the failure appears on the installed addon
  row and in the install snackbar.
- `flutter analyze` clean; 716 tests green (10 platform probes skipped).
- Not verified live: Windows weekly retest (install an addon with `<depend>` packages; the pip log
  must show `patched _ssl.RAND_pseudo_bytes …` + `freecad-launcher: ssl …` and the packages must
  land in `AdditionalPythonPackages/pyXY`).

### R-35 (2026-10-05, `devel`)

Status bar active-jobs indicator animation. Evidence:

- `app_shell_test` “status bar jobs indicator animates while a job is active”: with a queued job the
  `statusBarJobsIndicator` key is present, its child `RotationTransition` turns value changes after
  a 350 ms pump, and the indicator disappears once the job completes.
- `app_shell_test` “status bar jobs indicator stays static when animations are disabled”: with a
  faked `FakeAccessibilityFeatures(disableAnimations: true)` the key is present but no
  `RotationTransition` is built.
- `flutter analyze` clean; 718 tests green (10 platform probes skipped).
- Not verified live: visual pass (trigger a long job and confirm the sync icon spins; enable the OS
  “disable animations” setting and confirm it stays static).

### R-36 (2026-10-08, `devel`)

Release candidates are installable. `26.3rc1` (GitHub prerelease, 2026-10-08) was fetched but
dropped because the stable tag regex rejected the `rcN` suffix. Evidence:

- Live data: `GET /repos/FreeCAD/FreeCAD/releases/tags/26.3rc1` returns `prerelease: true` with
  `FreeCAD_26.3rc1-Linux-x86_64.AppImage`, `…-Windows-x86_64.7z`, `…-macOS15-arm64.dmg` (no
  `pyXY` hint; the existing probe fallback covers Python).
- `freecad_version_test`: `26.3rc1`/`26.3.0rc2`/`1.1rc3` parse with an `rc` component;
  `26.3rc1 < 26.3rc2 < 26.3`; `1.0rc1` stays below the support floor; `ReleaseTag.parse` maps
  supported prereleases to `BuildChannel.rc` and still rejects `0.21rc1` and `1.1.3-rc1`.
- `asset_classifier_test` with the new `github_releases_26.3rc1.json` fixture: 6 installable
  candidates, all `rc`, `versionLabel` `26.3rc1`, Linux/Windows/macOS selections resolve and the
  installer/source/`.zsync` assets are skipped.
- `builds_controller_test`: `loadCatalog` separates `rcBuilds` from `availableBuilds`; installing
  an rc candidate stores `channel = rc` and `version = 26.3rc1`.
- `updates_controller_test`: an installed rc build and an rc candidate never surface as
  stable/weekly build updates.
- `builds_view_test`: the Available RC filter hides the candidate under Stable, shows it with the
  RC badge, and the install action opens the release-candidate confirmation before installing.
- Portable paths (hard rule): `path_segments_test`/`paths_test` assert
  `rc:26.3rc1:linux:x86_64` → `rc_26.3rc1_linux_x86_64` in POSIX and Windows contexts.
- `flutter analyze` clean; 726 tests green (10 platform probes skipped).
- Not verified live: install `26.3rc1` from a real catalog refresh and launch a profile on it; the
  GitHub release is an RC, so expect the normal pre-release quality caveat.

### R-37 (2026-10-14, `devel`)

Profile name search on the Profiles screen (D-120). Evidence:

- `profiles_view_test` “filters profiles by name and clears with the suffix action”: with `Dev`
  and `Prod` both cards render; typing `prod` leaves only `Prod`; the suffix clear action restores
  both.
- `profiles_view_test` “shows the filtered-empty state”: a non-matching query shows
  “No profiles match the current search.” and clearing restores the list.
- `profiles_view_test` “focusSearch focuses the search field”: `ProfilesViewState.focusSearch()`
  gives the search `TextField` focus.
- `profiles_view_test` “keeps the query when visiting a profile detail”: the query survives
  opening a card and returning via Back.
- The first-run empty-state test asserts the search row is hidden when no profiles exist.
- Live pass (2026-10-14, `flutter run -d linux` on the real dev data root): the inspector widget
  tree showed the search `TextField` between the header and the 10 real profile cards; `Ctrl+F`
  focused it (typing went straight into the field); `dev` narrowed the list to `Development` and
  `Lens Dev`; `devzzz` showed “No profiles match the current search.” with zero cards; clearing
  restored all 10 cards; zero runtime errors. No profile data was modified.
- `flutter analyze` clean; 730 tests green (10 platform probes skipped).

### B-16b (2026-10-14, merged via PR [#6](https://github.com/mnesarco/FreeCAD-Launcher/pull/6), rebase)

Toolchain 3.47.7 + patch/minor dependency refresh (D-121). Evidence:

- `flutter pub upgrade` on Flutter 3.47.7 changed exactly the 11 predicted packages: `archive`
  4.3.0→4.5.2, `drift` 2.35.1→2.35.2, `url_launcher` 6.3.2→6.3.3, `build_runner` 2.16.1→2.16.2,
  `sqlite3` 3.7.0→3.7.1, `analyzer` 14.4.0→14.5.0, `_fe_analyzer_shared` 108→109, `source_gen`
  4.3.0→4.3.1, `build_daemon` 4.1.6→4.1.7, `jni_flutter` 1.0.3→1.0.4+1, `vector_graphics_compiler`
  1.3.0→1.3.1; `pubspec.yaml` untouched; blocked majors unchanged (`xml` 7.1.0 capped by
  `vector_graphics_compiler` `<=7.0.1`; `build` 5.x ecosystem; Flutter-pinned transitives).
- `build_runner` regen wrote outputs with **no `.g.dart` diff**; `THIRD_PARTY_NOTICES.md`
  regenerated (version-reference-only diff; CI drift check covered it in the run below).
- Local: `flutter analyze` clean; **730 tests green (10 skipped)** on 3.47.7.
- CI run [38628668530](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/38628668530)
  green on Flutter 3.47.7: ubuntu-latest 4m19s, windows-latest 9m34s (tests, generated-files and
  notices drift checks, both desktop builds).
- No-publish release smoke: run
  [38630400790](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/38630400790) green
  (appimage + windows, publish skipped). Artifacts downloaded and verified: AppImage
  `sha256sum -c` OK and `--version` = 0.4.11 (exit 0); an isolated `XDG_DATA_HOME` CLI `list` run
  created/opened `config.db` (sqlite3 native assets load); Windows zip sidecar OK and listing
  includes `freecad_launcher.exe`, `7zr.exe`, the app-local MSVC runtime, `sqlite3.dll` and
  `dartjni.dll`, `LICENSE`, `THIRD_PARTY_NOTICES.md`.
- Live pass (`flutter run -d linux`, real dev DB): startup on 3.47.7, addon (178) + macro (263)
  catalogs loaded, Addons grid rendered 15 cards, Profiles search re-checked (10 cards restored
  after clear), Settings rendered, zero runtime errors.
- Not repeated: the owner-dependent Windows-machine smoke stays on hold (B-16, unchanged).

### R-40 (2026-10-14, `devel`, committed `494612f`)

Profiles screen rendered as an Addons-style card grid (D-123). Evidence:

- Widget tests (`test/ui/profiles_view_test.dart`): the screen renders a `GridView` (no
  `ListView`), one `Card` with the circular Launch play button (`Launch` tooltip) and the
  `more_vert` menu; the narrow-cell case (340 px surface, running + missing build + one outdated
  addon) renders `Running` and the `+2` overflow chip (`Build missing` intentionally collapses
  into the chip) with no `RenderFlex` overflow. 736 tests green (10 platform probes skipped);
  `flutter analyze` clean.
- Live pass (`flutter run -d linux` + DTD connection, real dev data root): the Profiles screen
  renders 10 profiles in a 3-column grid (1280x720) with the circular play button at each card's
  bottom right, and a 480 px window falls back to a single column; zero runtime errors (only
  startup perf INFO logs).
- Amendment (2026-10-14, owner request “too much wasted white space”): the cell tightened to
  140 px (12x8 padding, compact 32 px popup, 34 px icon) and the detail became two fixed lines
  (`Addons · Packages` / `Size · Last used`). Re-verified: full suite 745 green (10 skipped),
  `flutter analyze` clean, live pass at 1280 px (3 columns, gap removed) and 480 px (single
  column, no overflow), zero runtime errors.

### R-41 (2026-10-14, `devel`, committed `494612f`)

Manual profile ordering with a long-press drag & drop grid (D-124). Evidence:

- Unit tests: `profiles_dao_test` (order by `sortOrder, name`; `saveOrder` renumber; `nextSortOrder`),
  `profiles_repository_test` (create/duplicate append; `saveOrder` round-trip),
  `profiles_controller_test` (reorder updates the signal and persists; mismatched ids rejected).
  745 tests green (10 platform probes skipped); `flutter analyze` clean.
- Widget tests: `profiles_view_test` “reorders profiles with a long-press drag” moves the first
  card to position 1 (checked against the repository); “does not reorder while the search filter
  is active” leaves the order unchanged.
- Migration (live, real dev DB): opened at `PRAGMA user_version = 7` with `sort_order` backfilled
  in the previous name order (`123=0, CAM-Test-1=1, …`), so the grid looked unchanged after the
  upgrade.
- Drag + persistence (live): dragged `Draft` (row 2) to the first slot — the DB showed
  `Draft=0, 123=1, …`; after an app restart the grid still showed `Draft` first. Zero runtime
  errors (startup perf INFO logs only). The dev profile order was restored to its pre-session
  alphabetical state afterwards with the same backfill SQL.

### R-42 (2026-10-14, `devel`, uncommitted)

Profile color identity: curated palette + subtle tinted cards (D-125). Evidence:

- Palette model tests (`test/domain/profile_palette_test.dart`): unique ids/seeds, default
  fallback, first-unused and least-used assignment.
- Contrast tests (`test/ui/profile_palette_theme_test.dart`): 10 palettes x light/dark, every
  used pair (global body text on the tinted card, tonal button, neutral badge, container pairs)
  >= 4.5:1 at the 8 %/14 % tint — all pass.
- Repository/controller: auto-assign on create, `setColor` round-trip, duplicate keeps the
  source color, one-pass startup backfill fills null colors.
- Manifest: the color round-trips through the codec; legacy manifests without the field decode
  to null and auto-assign on import.
- Widget: the card tint and icon follow the profile scheme; the create and edit dialogs persist
  the selected swatch.
- A11y: new seeded test “profile cards pass the a11y guidelines” (cards on screen for the
  contrast/tap-target checks); the base six-section test stays green. Full suite 778 green
  (10 platform probes skipped); `flutter analyze` clean.
- Live pass (real 22-profile dev DB): startup backfill colored all 22 profiles (10 distinct
  seeds); dark and light screenshots verified the grid, Home recent cards, detail header and the
  create dialog; zero runtime errors; `theme_mode` restored to dark afterwards.
- Note: seeding a build in the a11y harness surfaced a pre-existing 24 px tap target on the
  Addons “Any version” dropdown (unrelated to R-42; follow-up candidate).

### R-48 (2026-10-15, `devel`)

Addon-embedded macro parity with FreeCAD's AddonManager (D-126). Evidence:

- Platform tests: `addon_macros_test.dart` (recursive case-insensitive `.fcmacro` copy by base
  name, overwrite, no-op without macros, digest write/read, removal confined to the macro
  directory) and `addon_installation_manifest_test.dart` (new-entry schema, update merge keeping
  `first_installed`, remove, invalid JSON, `freecad_version` parsing).
- Controller tests (`addons_controller_test.dart`): catalog install copies `macro/Tool.FCMacro`
  into `Macros/`, writes the digest and the `manifest.json` entry (`branch_display_name`,
  `freecad_version ["1","1","3"]`, `extra_files`); preference-pack addons are skipped; update
  refreshes macros and merges `extra_files`; remove deletes the macro and the manifest entry;
  a tampered digest cannot delete files outside `Macros/`; dev symlink installs copy nothing and
  never write into the working copy; local archive installs get the same extras.
- Full suite 797 green (10 platform probes skipped), `flutter analyze` clean.
- Live pass (real network, isolated data root, real catalog): `test/manual/real_addon_macros_test.dart`
  (`FCL_REAL_ADDON_MACROS=1`, reference `FCL_ADDON_MANAGER_PROFILE` = the owner's
  AddonManager-installed `Section` profile) installed the real `LiveSectionAnalyzer` (main
  branch) through `AddonsController`: `Macros/LiveSectionAnalyzer.FCMacro` byte-identical to the
  addon's `macro/LiveSectionAnalyzer.FCMacro`, digest header equal to the AddonManager one
  (modulo timestamp), `Mod/manifest.json` entry with the same keys/`migrated`/`branch_display_name`
  (`freecad_version ["1","1","3"]`); remove deleted the macro, the addon directory and the
  manifest entry. Note: the owner's `Section2` profile keeps its launcher install without extras
  until the addon is updated/reinstalled there; no automatic healing is performed (D-126).

### R-49 (2026-10-15, `devel`)

Auto-open jobs dialog for installs from the profile detail tabs (D-127). Evidence:

- Widget tests: `profile_macros_picker_test` — with `showJobs: true` the jobs dialog opens after
  installing from the profile Macros list and the Close button dismisses it; the existing default
  test asserts no jobs dialog for the global (non-profile) `InstalledMacrosList`.
  `profile_addons_picker_test` — installing from the profile Addons tab opens the jobs dialog and
  Close dismisses it; the consent/dependency flows stay green.
- Full suite 798 green (11 platform probes skipped), `flutter analyze` clean.
- Live pass (real dev app + data root, `Demo` profile, scripted click-through): “Add macro” →
  Install opened the **Jobs** dialog automatically showing `Install macro 3d Printer Slicer ·
  Completed` with the `Macro installed` snackbar behind it; Close dismissed the dialog while the
  app stayed usable; the test macro was deleted afterwards (profile restored to only `FCCamera`).
  Zero runtime errors (only the pre-existing SVG loader notices).

### B-14 + B-01 legacy (2026-10-16, `devel`)

Four-channel model: catalog-derived stable line + Legacy channel (D-128). Evidence:

- `freecad_version_test`: `deriveStableLine` picks the highest supported non-RC `major.minor`
  (empty → null; 1.0.2 → 1.0; 1.0.2+1.1.3 → 1.1; `26.3rc1` present does not define 26.3;
  26.3 present → 26.3; patch tags define their own line; pre-1.0 ignored); `sameLine`, and
  `ReleaseTag.parse` returns the provisional `stable` channel for non-RC tags (the split is
  computed at catalog load).
- `asset_classifier_test`: 1.0.2 is `legacy` under a 1.1 line; 1.1.3 flips stable→legacy under
  a 26.3 line with a `legacy:1.1.3…` candidate id; RCs stay `rc` under any line; a lower
  derived line never reclassifies newer versions.
- `builds_controller_test`: `loadCatalog` sets `derivedStableLine` (RC ignored), collects
  `legacyBuilds` (1.0.2, `legacy:` id), dedupes `26.3`/`26.3.0` into one canonical candidate,
  heals an installed `stable:1.1.3` row to `legacy` under a 26.3 line (row id and `updatedAt`
  of untouched rows preserved; no heal when the row is on the line) and `isInstalled` matches
  a reclassified release across stable/legacy without a re-download.
- `updates_controller_test`: stable/legacy installs get notify-only updates only within their
  own `major.minor` line (1.0.1 → 1.0.2, 1.1.3 → 1.1.4, 26.3 → 26.3.1); cross-line jumps
  (1.1.3 → 2.0.0) and kind mismatches are never suggested; RC/weekly behavior unchanged.
- `profile_manifest_controller_test`: a manifest exported as `stable` matches a build healed to
  `legacy` (same release, D-128).
- `builds_view_test`: the Legacy filter hides legacy candidates under Stable, shows the badge,
  opens the “Install a legacy version?” confirmation on Install (cancel keeps the list), and
  shows the dedicated empty state when no legacy builds exist; the installed-tile update chip
  now asserts the same-line `1.1.3 → 1.1.4`.
- Full suite **814 green (13 platform probes skipped)**, `flutter analyze` clean.
- Real-catalog dry run (`test/manual/real_stable_line_test.dart`, `FCL_REAL_STABLE_LINE=1`,
  network): the real `FreeCAD/FreeCAD` catalog yields `line=1.1.0 stable=5 newest=1.1.4
  legacy=3 newest=1.0.2 oldest=1.0.0 rc=4 newest=26.3rc1 weekly=52` with no duplicate
  candidates; a synthetic `26.3` tail flips the real 1.1.x line to legacy — `1.1.4`
  stable→legacy, `legacy=8`, row id `stable:1.1.4:linux:x86_64` unchanged and
  `isInstalled(flipped)=true` (no re-download on the transition).
- Real legacy install (2026-10-16, Linux, network, explicit manual invocation only —
  hard-disabled on CI): `FCL_REAL_INSTALL=1 FCL_INSTALL_TAG=1.0.2
  FCL_INSTALL_ASSET=FreeCAD_1.0.2-conda-Linux-x86_64-py311.AppImage flutter test
  test/manual/real_install_linux_test.dart` — the real 1.0.2 conda AppImage downloaded with its
  published SHA-256 verified, installed as a managed copy (795,892,216 bytes) and ran headless
  with exit 0.
- Not repeated live: the full UI click-through of a 1.0.x download (the Install action path is
  the same `BuildsController.install` covered by controller/widget tests); optional owner check.

### R-51 (2026-10-16, `devel`)

Deterministic fake-process waits (flaky platform tests). Evidence:

- `FakeProcessLauncher.whenStarted(index)` completes as soon as `start` adds the handle
  (queued completers are flushed inside `start`); the identical `waitForHandle` helpers in
  `dmg_extractor`, `build_installer`, `pip_runner`, `python_env`, `seven_zip_extractor`,
  `python_probe`, `freecad_macro_runner` and `python_package_probe` tests now delegate to it,
  removing the 250 × 2 ms polling window.
- `pip_runner_test` green on three consecutive runs, one with all 12 cores saturated by `yes`
  (the load condition under which the old 500 ms budget could be exceeded); `test/platform/`
  **217 green**; full suite **814 green (13 skipped)**; `flutter analyze` clean.
- Grep-verified that no test depended on the old timeout behavior: every
  `launcher.specs, isEmpty` assertion lives in tests that never call `waitForHandle`.
- Follow-up (same session, owner request): `manifest_import_dialog_test` no longer uses fixed
  delay/pump windows; a local bounded `_pumpUntil` yields the real event loop
  (`tester.runAsync`) and pumps a frame until the preview state (the `Import` button exists and
  is enabled) or the import state (`ManifestImportDialog` gone) holds, failing with a clear
  message after ~300 attempts. Green on repeated runs including 3 with all 12 cores saturated
  by `yes`.

### R-55 (2026-12-02, `devel`)

Per-profile environment variables (D-132). Evidence:

- `profile_env_test`: decode tolerates null/empty/malformed/non-string payloads, encode stores
  `null` for empty maps; validation rejects empty, malformed, duplicate and reserved names;
  apply overrides inherited values, never the managed keys, and matches case-insensitively on
  Windows only; the managed-key set covers every key `LaunchEnvironment.build` writes on all
  three platforms; `LaunchPlanBuilder` carries the variables into the plan.
- Repository: `create(environment:)` persists and rejects managed keys; `setEnvironment`
  updates, clears (`null`) and validates; `duplicate` copies `envVars`.
- Controller: `planFor` includes the profile variables next to the isolation env.
- Manifest: codec round-trips `profile.environment`, legacy manifests decode empty; import keeps
  valid entries and warns about reserved ones.
- Widget: create and edit dialogs persist variables; a reserved key shows "Managed by the
  launcher" and disables Create.
- Migration: a copy of the real v7 dev DB (33 profiles) opened through `AppDatabase` reports
  `PRAGMA user_version = 8`, all 33 rows kept and `env_vars IS NULL` for all of them.
- `flutter analyze` clean; full suite **838 green (13 skipped)**.
- Not run live: the GUI click-through and a real FreeCAD launch with a user variable (the launch
  env path is covered by `launch_plan_test` and `profiles_controller_test`); owner check
  optional.

### B-16c (2026-12-02, `devel`, committed `1fcfb36`)

Patch/minor dependency refresh on Flutter 3.47.7 (35 packages, no constraint changes). Evidence:

- `flutter pub upgrade` changed 35 lock entries, `pubspec.yaml` untouched: `archive` 4.5.2→4.7.1,
  `build` 4.0.11→5.0.0, `build_config` 1.3.3→1.4.0, `build_runner` 2.16.2→2.17.1,
  `built_collection` 5.1.2→6.0.0, `drift` 2.35.2→2.35.4, `drift_dev` 2.35.1→2.35.3,
  `flutter_reorderable_grid_view` 5.7.0→5.10.0, `flutter_svg` 2.3.0→2.5.1 (with
  `vector_graphics` 1.2.3→1.3.2 and `vector_graphics_compiler` 1.3.1→1.3.8), `jni` 1.1.0→1.2.1,
  `jni_flutter` 1.0.4+1→1.1.0, `sqlite3` 3.7.1→3.9.2, `sqlparser`, `analyzer` 14.5.0→14.7.0,
  `_fe_analyzer_shared` 109→111 plus the matching transitives. Still unresolvable (unchanged):
  `cross_file`, `material_color_utilities`, `test_api` (SDK-pinned), `petitparser` 7.2.0,
  `xml` 7.1.0 (`vector_graphics_compiler` cap).
- Regression found and fixed, not pinned: `flutter_reorderable_grid_view` 5.8 added a 200 ms
  fade-out for removed children. The profiles grid re-filters on every keystroke, so clearing the
  search re-inserted a card while its fading ghost still sat in the same slot — measured **two
  `Dev` cards at the same offset (68,146) for 250 ms** (doubled text in the UI) and one test
  tapping a card that was still moving into the freed slot. Fix: `remove:
  ReorderableItemTransition(duration: Duration.zero)` on `ReorderableBuilder.builder` (the
  package documents `Duration.zero` as “removed children disappear immediately”) and
  `pumpAndSettle()` before that tap. Ghost count is 1 from the first frame after the fix.
- Codegen: `dart run build_runner build` (2.17 rejects the removed
  `--delete-conflicting-outputs`, which is now dropped from the docs and `ci.yml`) rewrote
  `lib/data/database.g.dart` only — generated prefetch calls become
  `$_getPrefetchedDataByColumns` for the `profile`→`build` join; no schema/migration change.
  `flutter gen-l10n` produced no diff.
- `THIRD_PARTY_NOTICES.md` regenerated (86 packages, 32 license texts): version table changes plus
  the new `cli_util` 0.6.2 row, no license-kind or license-text changes.
- `flutter analyze` clean; full suite **838 green (13 skipped)**;
  `flutter build linux --release` green (bundle carries `libsqlite3.so`, `libdartjni.so`,
  `libapp.so`).
- Not yet verified: commit, CI on Ubuntu + Windows (covers the Windows build and the generated
  files/notices drift checks), the portable-zip/AppImage smoke and the real-install + live pass.

### R-56 (2026-12-02, `devel`, committed `8706bd3`, released in `v0.4.19`)

Profile icons (D-133). Evidence:

- `profile_icons_test`: ids are unique and include the default; `profileIconId` keeps known ids
  and maps `null`/unknown to `workspaces`; every id has a glyph and `profileIconOf` falls back to
  the default glyph for `null`/unknown values.
- Repository: create defaults to `workspaces`, an explicit id is kept, an unknown id normalizes to
  the default, `setIcon` persists (and errors on an unknown profile), duplicate copies the source
  icon (asserted with a non-default icon).
- Dialog: creating a profile with the **Science** icon and **Purple** color persists both
  (`icon == 'science'`, palette seed) and the grid card renders `Icons.science`; editing changes
  both (Chip + Teal) and persists them.
- Manifest: export carries `profile.icon` (default id for an unset profile); import applies a
  known id, and `null`/unknown ids import as the default without failing.
- Migration: a copy of the real dev DB (v8, 33 profiles) opened through `AppDatabase` reports
  `PRAGMA user_version = 9`, all 33 rows kept, `icon IS NULL` for all of them and all 33 colors
  preserved.
- `flutter analyze` clean; full suite **844 green (13 skipped)**.
- Not run live: the GUI click-through of the icon row (the dialog path is covered by the widget
  tests); owner check optional.

### R-57 (2026-12-25, `devel`, committed `1671408`)

- [x] Every new behavior test fails on the old `lib/` and passes on the new one (scratch copy).
- [x] AppImage environment scrub: pip, probe and macro-runner tests run with `APPDIR` set.
- [x] Real pip install of `six` from the packaged 0.4.20 AppImage (isolated data folder), through
  FreeCAD 1.1.4's AppImage and through a custom build's own Python; uninstall checked on the
  first. pip got the real `HOME` and none of the launcher's `LD_LIBRARY_PATH`.
- [x] CI run [51818038467](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/51818038467) green on ubuntu + windows.
- [ ] Windows machine: Explorer opens without an error message; a `.7z` custom import still works.
- [x] Live pass on the real app: owner click-through on 2026-12-25, no issues.
- `flutter analyze` clean; full suite **859 green (13 skipped)**.

### R-58 (2026-12-25, `devel`, committed `84def9e`)

- [x] The new shell test fails on the old `app_shell.dart` and passes on the new one.
- [x] analyze clean, full suite **860 green (13 skipped)**.
- [x] CI run [51823091038](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/51823091038) green on ubuntu + windows.
- [x] Owner click-through on 2026-12-25, no issues.

### B-16d (2026-12-25, `devel`, committed `cbd27d2`)

- [x] `flutter pub upgrade` moved 25 lock entries; `sqlite3_flutter_libs` removed; no `.g.dart` diff.
- [x] analyze clean, full suite **859 green (13 skipped)**, `flutter build linux --release` green.
- [x] Without `sqlite3_flutter_libs` the release bundle has the same native libraries, and the
  built app creates its database in an isolated `XDG_DATA_HOME`.
- [x] CI run [51818038467](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/51818038467) green on ubuntu + windows.
- [x] Owner click-through on 2026-12-25, no issues.
- [x] `release.yml` run [51845197983](https://github.com/mnesarco/FreeCAD-Launcher/actions/runs/51845197983)
  (0.4.20, publishing off) green: AppImage/zip smoke, checksums, `sqlite3.dll` in the zip.

### R-59 (2026-12-30, `redesign2`, uncommitted)

- [x] Parity against `18dfa89`: every localized string and every controller call used in `lib/ui`
  is still used, none fewer times.
- [x] New widget tests: list next to detail (Profiles, Addons), tab kept when switching profile,
  reorder by handle, WCAG AA contrast of the theme colors.
- [x] Every section rendered with sample data in light and dark at 1280×720, light at 900×600 and
  dark at 1030×640; no overflow.
- [x] analyze clean, full suite **864 green (13 skipped)**, `flutter build linux --release` green.
- [ ] Owner click-through; Windows machine.

### R-60 (2026-12-30, `redesign2`, uncommitted)

- [x] Widget tests: both menu entries, install into the open profile, already-installed error in the
  dialog, the Python packages question after leaving the tab.
- [x] analyze clean, full suite **868 green (13 skipped)**, `flutter build linux --release` green.
- [ ] Owner click-through with a real repository, archive and folder.

### R-61 (2026-12-30, `redesign2`, uncommitted)

- [x] Unit tests: v1 → v10 migration keeps collection items; planner (install, skip, conflict,
  unusable source); sources survive export/import without local paths; Apply uses the custom source.
- [x] Widget test: add a repository to a collection, duplicate refused, Apply offers Install and the
  dependencies checkbox.
- [x] analyze clean, affected test files green (full suite not run, owner request).
- [ ] Owner click-through: apply a collection with a real repository, archive and folder.

### R-62 (2026-12-30, `redesign2`, uncommitted)

- [x] Unit tests: version rule, duplicate and `;` paths, migration to v11, launch arguments (missing
  folders skipped, nothing passed to 1.0.2, duplicate keeps the list).
- [x] Widget tests: add, duplicate, missing folder and remove in the dialog; button hidden for 1.0.2.
- [x] analyze clean, affected test files green (full suite not run, owner request).
- [ ] Owner click-through: a macro from a custom folder shows in FreeCAD's macro dialog.

### Review fixes on R-59..R-61 (2026-12-30, `redesign2`, uncommitted)

- [x] New tests, run against the previous `lib/` where they fail: a catalog item never replaces a
  custom addon; a resize keeps the Custom form and the open profile tab; another addon opens at the
  top; the Custom tab still asks and reports after leaving it.
- [x] analyze clean, affected test files green (full suite not run).
- [ ] The "Could not save the collection" message has no test.

### Release v0.4.21 (2026-12-30)

- [x] Full suite 885 green (13 skipped), analyze clean; CI green on ubuntu + windows for `46902b8`.
- [x] `release.yml` run 52843360064 green: AppImage smoke prints 0.4.21, Windows `--version` exits 0.
- [x] Release is Latest, not a pre-release; tag on `46902b8`; asset digests match the `.sha256` files.
- [ ] Assets not downloaded and run on a local machine; no click-through; no real Windows machine;
      `-E` not checked against a real FreeCAD.

## 5. When something fails

1. Capture the job log tail and app logs from `logs/`.
2. Do not mark the task `DONE`; set `WIP`/`BLOCKED` with the failure in `STATUS.md`.
3. If the failure reveals a bad assumption, record a new decision (or supersede the old one)
   before changing course.
