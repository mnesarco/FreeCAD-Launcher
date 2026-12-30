<!-- SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail> -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# FreeCAD Launcher — User Guide

This guide covers everything needed to install the launcher, manage FreeCAD builds and run
isolated profiles.

- [Concepts](#concepts)
- [Installing the launcher](#installing-the-launcher)
- [First run](#first-run)
- [Builds](#builds)
- [Profiles](#profiles)
- [Addons](#addons)
- [Collections (bundles)](#collections-bundles)
- [Python packages](#python-packages)
- [Macros](#macros)
- [Config and backups](#config-and-backups)
- [Profile manifest export/import](#profile-manifest-exportimport)
- [Updates](#updates)
- [Settings](#settings)
- [Command line interface](#command-line-interface)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Data locations](#data-locations)
- [Troubleshooting](#troubleshooting)
- [Known limitations (v0.3)](#known-limitations-v03)

## Concepts

- **Build** — an installed FreeCAD version. Catalog builds are downloaded once into a managed
  directory; local custom AppImages are symlinked; self-compiled executables are referenced
  where they are (never copied or deleted).
- **Profile** — isolated user data for a task or project: its own `user.cfg`/`system.cfg`,
  addons (`Mod/`), macros, Python packages and temporary files. Profiles share the installed
  build, so multiple profiles do not duplicate FreeCAD binaries.
- **Isolation** — when a profile is launched, FreeCAD gets a private `FREECAD_USER_HOME` (plus
  private XDG and temporary directories; your `HOME` is left untouched), so nothing touches your
  global FreeCAD setup.
- **Job** — any download/install/uninstall runs through a shared job queue with progress,
  cancel/retry and logs, visible at the foot of the sidebar.

## Installing the launcher

### Linux (AppImage)

Download the latest AppImage from the
[Releases page](https://github.com/mnesarco/FreeCAD-Launcher/releases) (built by CI through the
manually triggered *Release* workflow) or build it locally (see the README). Then:

```sh
chmod +x FreeCADLauncher-<version>-x86_64.AppImage
./FreeCADLauncher-<version>-x86_64.AppImage
```

- If the system has no FUSE (`libfuse2`), run the launcher with
  `APPIMAGE_EXTRACT_AND_RUN=1 ./FreeCADLauncher-<version>-x86_64.AppImage`.
- Optional desktop integration: install the AppImage with AppImageLauncher or copy the bundled
  `.desktop` file from `usr/share/applications/freecad-launcher.desktop` inside the AppImage.

### Windows (portable zip)

Download `FreeCADLauncher-<version>-windows-x86_64.zip` from the Releases page, verify its
`.sha256` sidecar if you like, and extract it anywhere (the folder contains
`freecad_launcher.exe`, the Flutter runtime, the Microsoft Visual C++ runtime DLLs, `7zr.exe` and
the license/notices). Run `freecad_launcher.exe`.

- Windows 10/11 x86_64.
- The executable is **unsigned**: SmartScreen may warn on first run (More info → Run anyway).
- The Microsoft Visual C++ runtime is included next to the executable (D-114); no separate Visual
  C++ Redistributable install is needed. Do not delete the `*.dll` files shipped in the folder.
- `7zr.exe` must stay next to `freecad_launcher.exe`; it is what extracts the official FreeCAD
  `.7z` portable builds.
- Dev-link addons need symlink privileges (enable Developer Mode or run elevated).

### From source (development)

```sh
flutter pub get
dart run build_runner build
flutter run -d linux    # or -d windows
```

Requires Flutter 3.47.7 (stable) and the usual desktop build dependencies for the target OS.
On Windows, build the portable zip with `flutter build windows --release` followed by
`packaging/windows/build_portable.ps1`.

## First run

1. The launcher fetches the official FreeCAD release catalog (cached for 6 hours; it works
   offline with a stale-data notice).
2. Go to **Versions → Available** and install a stable release (1.0 or newer). The first visit
   loads the catalog automatically; use *Check for updates* to refresh.
3. Go to **Profiles → New profile**, name it and bind it to the installed build.
4. Click **Launch**. FreeCAD starts with a clean, isolated configuration; the first start creates
   `user.cfg`/`system.cfg` in the profile directory.

The Home dashboard shows counts, the last-used profile with a launch button, update checks and a
news feed with a short excerpt of each post (URL configurable in Settings).

## Builds

### Install from the catalog (Versions → Available)

- Each entry shows version, size and detected Python version.
- Use the **Stable | RC | Weekly | Legacy** channel selector: release candidates (`26.3rc1`)
  preview the next stable release and ask for confirmation before installing (they are never
  offered as updates); weekly builds are dated development snapshots (`weekly-YYYY.MM.DD`)
  shown with a badge; the latest 52 (one year) are listed, newest first. Installing one asks
  for confirmation because they are development-quality and not covered by support. Legacy
  lists the supported lines below the current stable line (for example 1.1.x and 1.0.x once
  26.3 is current), newest first; legacy builds keep working but no longer receive fixes, so
  installing one asks for confirmation.
- **Install** downloads the asset (`.part` file, cancellable), verifies the published SHA-256
  when available, installs it as a managed copy and detects the bundled Python interpreter.
- Successful installs switch to the **Installed** tab automatically.

### Import custom builds (Versions → Custom)

- **Local file** — pick an AppImage, an archive (`.7z`, `.zip`, `.tar.gz`, `.tgz`, `.tar`; Windows
  only, elsewhere unpack it and pick the executable) or a self-compiled executable. Executables are validated (exist, executable bit) and referenced in
  place: the launcher never copies, moves or deletes them. Local AppImages are symlinked into
  the launcher's build directory (the original stays untouched).
- **URL** — paste a direct download URL; an optional SHA-256 checksum is verified when given
  (hashing is skipped otherwise).
- Custom imports are confirmed with a trust dialog; when Python cannot be detected automatically
  the launcher offers *Choose Python…* to select the interpreter the build uses.
- Local custom builds without a detected Python cannot be bound to a profile (addons and pip
  need an interpreter); the picker or a build with a detectable interpreter solves this.

### Manage installed builds

- **Relabel** (pencil) — give a build a friendly name; clear the field to restore the version.
- **Verify** (shield) — re-check that the executable/files still exist and that AppImage hashes
  match; the status badge updates to Missing/Broken when needed. A Broken build stays Broken until
  Verify succeeds.
- **Remove** (trash) — catalog/URL installs delete their managed files; custom executables and
  local AppImages only lose the launcher entry (your file stays where it is). Removing a build
  used by a profile is blocked until the profile is reassigned or deleted.
- Builds that disappear from disk are marked **Missing** at startup and cannot be launched.

## Profiles

### Create and edit

- **New profile** from the Profiles header; name rules: trimmed, 1–64 characters, unique.
- The build list only offers installed builds with a detected Python.
- Edit (pencil on the profile detail), duplicate (kebab menu; config only by default, or
  with payload), delete (removes the profile directory and database rows; shared builds are not
  affected).

### Find a profile

- The search box above the list filters the profiles by name as you type (case-insensitive); the
  clear button shows all profiles again. `Ctrl/Cmd+F` focuses the search.

### Reorder profiles

- Drag a profile by its handle (left edge), or press and hold the row and drag. The order is saved
  and used everywhere profiles are listed (including the CLI `list`). Reordering is disabled
  while the search box has text; clear it first.

### Profile colors and icons

- Every profile gets a color that fills its icon and Launch button (in the list, the detail and
  Home), so a long list is easy to scan. New profiles receive the first unused palette
  color automatically; use the **Color** swatch row in the create/edit dialog to change it. The
  color is included in exported manifests and comes back on import.
- The **Icon** row above the colors picks the glyph shown in the list, the detail header and
  the Home recent cards: 16 curated icons (Workspaces is the default) on a tile in the
  profile color. The icon is copied when you duplicate a profile and is included in exported manifests.

### Profile environment variables

- Some addons or plugins need environment variables (API keys, library or plugin paths). Open
  the profile's **Edit** dialog and use **Environment variables** → **Add variable** to set a
  name and value.
- They apply only when that profile launches FreeCAD. The launcher's isolation variables
  (`FREECAD_USER_HOME`, the temp/XDG/AppData directories and `HOME`) are reserved and the dialog
  rejects them, so a mistake cannot break the profile isolation.
- Values are stored in plain text and shown by **Show launch command**; do not put secrets there
  unless you accept that. They are copied when duplicating a profile and included in exported
  manifests.

### The profile detail

In a wide window the selected profile opens next to the list; in a narrow one it replaces the list
and **Back** returns to it.

- **Overview** — build, channel, Python, health, paths and config file state.
- **Addons / Python / Macros** — per-profile content (see below). The arrow next to **Add addon**
  offers **Custom…** to install from a repository, an archive or a local folder into this profile. Adding an addon or macro from
  these tabs opens the jobs dialog automatically so you can follow the work; closing it any time
  leaves the job running in the background.
- **Config / Backups** — config snapshots and restore.
- **Launch** — starts FreeCAD; while running, a **Running** badge appears (and on the profile
  row) with a live log path. The badge clears when the process exits.
- **Show launch command** (terminal icon) — the exact executable, arguments and environment
  overrides, ready to copy. You can run the printed POSIX command in a shell to reproduce a
  launch.

### Isolation details

Each launch sets a private `FREECAD_USER_HOME` pointing at the profile directory, plus private
XDG and temporary variables (`HOME` is inherited unchanged). FreeCAD therefore reads/writes only
inside the profile:

```
<data>/profiles/<id>/
  user.cfg, system.cfg     # FreeCAD settings
  Mod/                     # addons
  Macros/                  # macros (FreeCAD's MacroPath is pointed here)
  AdditionalPythonPackages/# pip --target packages (pyXY subdirectory)
  backups/                 # config snapshots, addon pre-update backups
  temp/, xdg/              # private temp/cache
```

Per-launch logs are written to `<data>/logs/launch-<profile>-<timestamp>.log` with the command
header and FreeCAD's console output.

## Addons

The **Addons** section shows the official catalog (cached 6 hours; stale cache is used offline
with a notice).

- Search by text or `#tag`; filter by content type, installed state and, when builds are
  installed, required FreeCAD version. The filter button applies multiple filters at once.
- The detail page shows description, authors, version, license, tags and branches. Pick a branch
  and **Install**, then choose the target profile in the dialog.
- If the addon declares dependencies (`package.xml` `<depend>` and/or `requirements.txt`), a
  consent dialog lists the dependent addons, the required Python packages and the optional ones
  (unchecked by default; `package.xml` internal workbenches are informational): choose install
  dependencies, install the addon only, or cancel. Packages already bundled with the build, in
  the standard library, or installed in the profile are detected with a probe and skipped.
- Removing an addon that other installed addons depend on shows a “Required by” warning but is
  still allowed.
- Archives that contain symbolic links install with the links skipped (links are never created);
  a “Some files were skipped” dialog lists every skipped path and its target.
- Addons that ship macros (any `.FCMacro` file in the addon, e.g. LiveSectionAnalyzer) get them
  copied into `<profile>/Macros/` on install and update, exactly like FreeCAD's AddonManager
  (addons declaring a preference pack are excluded). An `AM_INSTALLATION_DIGEST.txt` is written
  inside the addon and `<profile>/Mod/manifest.json` is kept in sync, so FreeCAD's AddonManager
  and the launcher can both clean up; removing the addon deletes the copied macros. Dev-link
  addons are excluded (the working copy is never written to).
- Installed addons are listed per profile (Addons tab) with **Update** and **Remove**; updates
  keep a backup under `<profile>/backups/addon-<id>-<timestamp>/`.
- **Pin** an addon per profile to freeze it: pinned addons are skipped by update checks, batch
  updates and bundle apply in that profile. Other profiles are unaffected.
- **Enable/disable**: the switch on each row writes or removes FreeCAD's `ADDON_DISABLED`
  marker in the addon folder. Disabled addons stay installed (and updatable/pinnable) but are
  not loaded by FreeCAD. For a dev link the marker is written into the working copy, since
  FreeCAD reads the linked folder.
- Installed addons show `Installed in N profile(s)` in the catalog; the profile Addons tab uses
  cached catalog icons offline.

### Custom sources (repository, archive, dev link)

The **Custom** tab installs addons that are not in the official catalog. Pick the target
profile, then choose one of the three source tabs — **Repository**, **Archive** or **Dev Link**.
All three sources require a `package.xml` at the addon root, and an id that is already installed
in the profile must be removed first:

- **Repository**: paste a GitHub/GitLab/Gitea/Codeberg repository URL and a branch/ref — or a
  direct `.zip`/`.tar.gz` URL — and pick the target profile. The resolved archive URL is shown
  before installing. Repository addons get an **Update** action that re-downloads the stored
  URL/ref (backup under `<profile>/backups/addon-<id>-<timestamp>/`).
- **Archive file**: choose a local `.zip`/`.tar.gz` addon archive; **Reinstall from file** later
  replaces it from a new archive.
- **Local folder (development)**: choose an addon working copy; it is symlinked into
  `<profile>/Mod/<id>`, so edits are visible in FreeCAD immediately. Removing the addon deletes
  only the link — the working copy is untouched. This requires symlink support (no copy
  fallback; Windows needs the appropriate privileges).

Each custom addon in the list has an **Install in another profile…** action: the addon is
installed into the chosen profile from the same source (repository re-fetch, the same archive —
or pick the file again if it moved — or a second link to the same working copy). Profiles that
already have the addon are not offered.

Custom addons are excluded from catalog update checks, and profile manifest import skips them.
Collections can include them (see below).

## Collections (bundles)

Collections are named lists of addons with optional branch pins, used to reproduce a setup.

- Create/edit a collection; seed it from a profile's installed addons or add entries with
  **Add addon**: a click opens the catalog, its arrow also offers **Custom…** (repository, archive or
  dev link). This only saves the source; the addon is installed when you apply the collection.
- **Apply** to a profile: a preview shows install/update/skip/unavailable actions (pinned
  addons and up-to-date ones are skipped), then runs sequentially through the job queue with a
  summary; dependency consent is requested once (dependent addons and required Python packages;
  optional dependencies are not offered in the batch flow).
- Custom addons already installed from the same source are skipped (use **Update** in the Custom
  tab to fetch newer code). If the profile has the same addon from another source or branch, it is
  not touched: remove it first.
- **Export/import** as JSON. Repository addons keep their URL and branch; archives and dev links are
  exported without their local path and must be added again after an import. Imports validate the format, skip malformed entries, deduplicate
  and report addon ids that are not in the current catalog.

## Python packages

- The profile **Python** tab lists packages installed into that profile
  (`AdditionalPythonPackages/pyXY`) with their source (manual or `addon:<id>`).
- **Install** takes a requirements string (e.g. `six>=1.16`); the launcher resolves the
  interpreter (detected `pythonPath`, nearby, bundled or AppImage extraction), runs pip with a
  sanitized environment and records the result. Per-run logs are kept.
- **Remove** uses the package's `RECORD` file to delete exactly its files inside the profile and
  prunes empty directories. Pip has no native `--target` uninstall; updates therefore reinstall
  cleanly.
- The system Python is never touched; packages are visible only in the profile that installed
  them.

## Macros

- **Catalog** lists the official macro catalog with search; install targets a profile. Macros
  show their catalog icon when one is available (PNG/SVG; iconless and XPM macros use a generic
  icon). Icons are served from `cache/macros/icons/`, cleared with the macros cache in Settings.
- **Installed** lists macros per profile (name, size, date) with open/reveal/delete actions.
  Deleting removes the file from the profile.
- Macros live in `<profile>/Macros/`; the launcher rewrites FreeCAD's `MacroPath` preference at
  launch so FreeCAD uses that directory.
- **Custom paths** (profile → Macros, FreeCAD 1.1.0 or newer and custom builds) adds folders whose
  macros FreeCAD also shows. They are used from the next launch, are not listed in the launcher and
  are not part of an exported profile. FreeCAD can also load Python modules from them.
- Use *Open with editor* / *Reveal in file manager* to edit or inspect a macro outside the
  launcher.

## Config and backups

The profile **Config** tab shows the paths of `user.cfg` and `system.cfg` (created on first
launch) and lets you:

- **Snapshot** the current configuration (both files) — timestamped, newest first, capped at 10
  snapshots per profile.
- **Restore** a snapshot (overwrites the current config files).
- **Delete** individual snapshots; **Open/reveal** the config directory.

Addon updates additionally store backups of the replaced addon under `<profile>/backups/` (the 3
newest per addon). Close FreeCAD before restoring a snapshot or deleting its profile.

## Profile manifest export/import

Manifest export/import recreates a profile on another machine without copying payloads:

- **Export manifest** (profile row kebab or detail) writes a JSON file with the profile
  name, build version/channel, embedded `user.cfg`/`system.cfg` text (≤ 4 MiB each), installed
  addons (with branch and pinned state) and Python package specs.
- **Import manifest** (Profiles header) previews the contents, resolves the build by
  version/channel with a picker fallback, and optionally reinstalls addons and Python packages
  from their sources. Name clashes get a `(imported)` suffix.
- Absolute paths found in configs are reported so you can adjust them; `MacroPath` is rewritten
  to the new profile automatically.

## Updates

- The status chip / Updates sheet checks addons against the cached catalog and catalog builds
  against stable releases. Checks run manually or automatically according to the Settings
  cadence (default Manually).
- Updates are **notify-only** — nothing is installed silently. Addons can be updated
  individually or with *Update selected* (per-item toggles), sequentially through the job queue
  with a summary and *Retry failed*.
- **Build updates** are shown as `installed → latest` badges on Versions → Installed and in the
  summary sheet; installing the newer version is a manual action in Versions → Available.
- Pinned addons are skipped per profile.

## Settings

- **General** — theme (System/Light/Dark), update-check cadence, data directory shortcut.
- **Logs** — log level (applied live), open the logs folder, export a **debug bundle** (zip with
  redacted logs, environment and diagnostics; no database) and reveal it.
- **CLI wrapper** — installs a `freecad-launcher` wrapper into a user binary directory
  (`~/.local/bin` on Linux, `%LOCALAPPDATA%\FreeCADLauncher\bin` on Windows), so you can launch
  profiles from a terminal; shows PATH guidance (report-only) and removal.
- **Cache** — per-category sizes (downloads, GitHub releases, addons, macros, news), clear a
  category, and *Clean up now* to prune downloads and logs older than the retention period
  (Forever/7/30/90 days, default 30). The next catalog load refetches cleared data.
- **Diagnostics** — FUSE presence, disk/permissions, platform checks.
- **About** — launcher version and project links.

## Command line interface

When the CLI wrapper is installed (Settings → CLI wrapper):

```sh
freecad-launcher list                      # list profiles
freecad-launcher run "My profile"          # launch a profile
freecad-launcher run "My profile" -- --arg # pass arguments through to FreeCAD
freecad-launcher --version
freecad-launcher --help
```

On Windows the wrapper is `freecad-launcher.cmd` under
`%LOCALAPPDATA%\FreeCADLauncher\bin`; call it with the full path or add that directory to `PATH`.

Exit codes: `0` success, `1` failure, `2` usage error. Running the binary without arguments opens
the graphical application.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `Ctrl/Cmd+1..6` | Jump to Home, Profiles, Versions, Addons, Macros, Settings |
| `Ctrl/Cmd+N` | New profile |
| `Ctrl/Cmd+F` | Focus search (Macros switches to its Catalog tab) |
| `F5` | Refresh the current section |
| `Esc` | Close the open dialog |

## Data locations

Linux: `~/.local/share/org.freecad.ext.launcher/`. Windows:
`%APPDATA%\org.freecad.ext.launcher\` for fresh installs. macOS:
`~/Library/Application Support/`.

Windows installs upgraded from 0.4.7 or older keep their existing
`%APPDATA%\FreeCAD Launcher contributors\FreeCAD Launcher\` directory in place. If an early 0.4.8
build moved the data, the stored paths are repaired automatically on the next start; Settings →
General always shows the active location.

```
config.db          # index over the filesystem (builds, profiles, addons, packages, bundles, macros)
builds/            # managed build copies and local AppImage symlinks
profiles/          # isolated profile directories
cache/             # downloaded assets and catalog payloads
exports/           # manifest/bundle exports
logs/              # app logs and per-launch logs
ca-bundle.pem      # optional extra CA certificates trusted at startup (e.g. TLS inspection)
```

The database is an index — if you move or delete files behind its back, the startup reconciler
marks the entries as missing/broken instead of losing data.

## Troubleshooting

### The AppImage does not start

- Install FUSE 2 (`libfuse2`) or run with `APPIMAGE_EXTRACT_AND_RUN=1`.
- On a truly headless system the GTK runner still needs an X/Wayland display (even for
  `--version`).

### "No versions available"

- Check your connection and press *Check for updates*. The catalog is cached for 6 hours and
  reused offline (a stale banner appears). GitHub's API may rate-limit unauthenticated requests
  (~60/hour); wait and retry.

### Windows blocks the catalogs or news (firewall, antivirus, TLS inspection)

The Versions/Addons/Macros catalogs and the Home news need outbound HTTPS. The failure message
includes the underlying cause (for example a `SocketException` or a `HandshakeException`), and
the error is written to the log.

- Open **Settings → Diagnostics** and run the checks: the **Network** row probes the GitHub API,
  `addons.freecad.org` and the news feed and reports the exact failure.
- If Windows Firewall or your antivirus/EDR blocks the app, allow `freecad_launcher.exe`
  (Windows Security → Firewall & network protection → *Allow an app through firewall* → check
  Private and Public; add the app if it is not listed). Third-party security suites have their
  own allow lists.
- On startup the launcher trusts the Windows certificate stores in addition to its built-in
  roots, so corporate TLS-inspection or antivirus root certificates work without configuration.
  If `CERTIFICATE_VERIFY_FAILED` persists, export the root CA as PEM and save it as
  `ca-bundle.pem` in the data directory (see [Data locations](#data-locations)).
- The launcher connects directly; system proxy settings are not used yet (known limitation).

### A build is Missing or Broken

- The Installed tab badge explains the state: the executable or its directory is gone
  (**Missing**) or files are corrupted (**Broken**).
- Use *Verify* to re-check; reinstall the build or remove the entry if unused.

### FreeCAD does not launch

- The launcher refuses to launch unhealthy builds; fix or rebind the profile's build first.
- Read the launch log (Running row / `<data>/logs/launch-*.log`) and the app log.
- If the profile's FreeCAD exits immediately, launch it once from a terminal using
  **Show launch command** to see the raw output.

### An addon or pip install fails

- Open the job's log from the jobs dialog (foot of the sidebar) for the full pip/extraction output.
- Check the profile has a detected Python (profile row / Overview).
- Requirements installs run in the profile only; conflicts with FreeCAD's bundled modules can
  break addons — the consent dialog exists for that reason.

### Report a bug

Settings → Logs → **Export debug bundle** and attach the zip. It contains redacted logs,
environment details and diagnostics — never your database, profiles or tokens.

## Known limitations (v0.3)

- The Windows portable zip is unsigned (SmartScreen warning) and macOS artifacts are still
  planned (M8-04).
- On Windows, Qt keeps some registry state shared between profiles; FreeCAD-level isolation
  (`FREECAD_USER_HOME`, config, `Mod/`, macros, temporary files) is still per profile.
- Network access is direct: system proxy settings are not used yet, so a mandatory proxy
  blocks the catalogs and the news feed (Settings → Diagnostics → Network shows the failure).
- Release candidates (Versions → Available → RC), weekly builds (Weekly) and older supported
  lines (Legacy, for example 1.1.x and 1.0.x once 26.3 is current) are all installable; builds
  below FreeCAD 1.0 are not offered (support floor, D-021).
- Build updates are notify-only and only suggested within the same version line: install the
  new version from Versions → Available and rebind profiles manually.
- No launcher self-update yet; replace the AppImage manually (on Windows, extract the newer zip
  over a fresh folder).
- i18n scaffolding is in place but v0.2 ships English only.
