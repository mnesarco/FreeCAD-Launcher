// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:signals_flutter/signals_flutter.dart';

import 'package:freecad_launcher/core/constants.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/ui/addons/addons_view.dart';
import 'package:freecad_launcher/ui/builds/builds_view.dart';
import 'package:freecad_launcher/ui/home/home_view.dart';
import 'package:freecad_launcher/ui/icons.dart';
import 'package:freecad_launcher/ui/jobs/jobs_dialog.dart';
import 'package:freecad_launcher/ui/macros/macros_view.dart';
import 'package:freecad_launcher/ui/profiles/profiles_view.dart';
import 'package:freecad_launcher/ui/settings/settings_view.dart';
import 'package:freecad_launcher/ui/updates/updates_status_chip.dart';
import 'package:freecad_launcher/state/app_services.dart';
import 'package:freecad_launcher/state/shell_controller.dart';
import 'package:freecad_launcher/ui/theme/app_colors.dart';

class AppShell extends SignalStatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _started = false;

  final _profilesKey = GlobalKey<ProfilesViewState>();
  final _buildsKey = GlobalKey<BuildsViewState>();
  final _addonsKey = GlobalKey<AddonsViewState>();
  final _macrosKey = GlobalKey<MacrosViewState>();

  /// In [AppSection] order. Created once: new instances would rebuild all six sections, hidden
  /// ones included, on every navigation.
  late final List<Widget> _views = [
    HomeView(
      onOpenProfile: (profileId) {
        AppScope.of(context).shell.select(AppSection.profiles);
        _profilesKey.currentState?.openProfile(profileId);
      },
    ),
    ProfilesView(key: _profilesKey),
    BuildsView(key: _buildsKey),
    AddonsView(key: _addonsKey),
    MacrosView(key: _macrosKey),
    const SettingsView(),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    final services = AppScope.of(context);
    services.updates.start();
    unawaited(services.updates.checkIfDue(services.settings.updateCadence.value));
    unawaited(services.cache.prune(services.settings.cacheRetention.value));
  }

  void _newProfile() {
    final shell = AppScope.of(context).shell;
    shell.select(AppSection.profiles);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _profilesKey.currentState?.createProfile();
    });
  }

  void _refreshActiveSection() {
    switch (AppScope.of(context).shell.section.value) {
      case AppSection.home:
        break;
      case AppSection.profiles:
        _profilesKey.currentState?.refresh();
      case AppSection.versions:
        _buildsKey.currentState?.refresh();
      case AppSection.addons:
        _addonsKey.currentState?.refresh();
      case AppSection.macros:
        _macrosKey.currentState?.refresh();
      case AppSection.settings:
        break;
    }
  }

  void _focusActiveSearch() {
    switch (AppScope.of(context).shell.section.value) {
      case AppSection.home:
      case AppSection.versions:
      case AppSection.settings:
        break;
      case AppSection.profiles:
        _profilesKey.currentState?.focusSearch();
      case AppSection.addons:
        _addonsKey.currentState?.focusSearch();
      case AppSection.macros:
        _macrosKey.currentState?.focusSearch();
    }
  }

  Map<ShortcutActivator, VoidCallback> _shortcutBindings() {
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
    ];
    final bindings = <ShortcutActivator, VoidCallback>{};
    for (var index = 0; index < digits.length; index++) {
      bindings[SingleActivator(digits[index], control: true)] = () =>
          AppScope.of(context).shell.selectIndex(index);
      bindings[SingleActivator(digits[index], meta: true)] = () =>
          AppScope.of(context).shell.selectIndex(index);
    }
    bindings[const SingleActivator(LogicalKeyboardKey.keyN, control: true)] = _newProfile;
    bindings[const SingleActivator(LogicalKeyboardKey.keyN, meta: true)] = _newProfile;
    bindings[const SingleActivator(LogicalKeyboardKey.f5)] = _refreshActiveSection;
    bindings[const SingleActivator(LogicalKeyboardKey.keyF, control: true)] = _focusActiveSearch;
    bindings[const SingleActivator(LogicalKeyboardKey.keyF, meta: true)] = _focusActiveSearch;
    return bindings;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shell = AppScope.of(context).shell;
    final section = shell.section.value;
    final sections = [
      _Section(icon: Icons.home_outlined, selectedIcon: Icons.home, label: l10n.navHome),
      _Section(
        icon: Icons.workspaces_outlined,
        selectedIcon: Icons.workspaces,
        label: l10n.navProfiles,
      ),
      _Section(
        icon: FreeCADIcons.freecad,
        selectedIcon: FreeCADIcons.freecad,
        label: l10n.navVersions,
      ),
      _Section(
        icon: Icons.extension_outlined,
        selectedIcon: Icons.extension,
        label: l10n.navAddons,
      ),
      _Section(
        icon: Icons.auto_fix_high_outlined,
        selectedIcon: Icons.auto_fix_high,
        label: l10n.navMacros,
      ),
      _Section(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: l10n.navSettings,
      ),
    ];

    return CallbackShortcuts(
      bindings: _shortcutBindings(),
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              _Sidebar(
                key: const ValueKey('sidebar'),
                sections: sections,
                selectedIndex: AppSection.values.indexOf(section),
                onSelected: shell.selectIndex,
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: IndexedStack(index: AppSection.values.indexOf(section), children: _views),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section {
  const _Section({required this.icon, required this.selectedIcon, required this.label});

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    super.key,
    required this.sections,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_Section> sections;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SizedBox(
        width: 188,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 4, 14),
                child: Row(
                  children: [
                    SvgPicture.asset(
                      'assets/images/freecad-logo.svg',
                      width: 22,
                      height: 22,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.appTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final (index, section) in sections.indexed)
                      _SidebarItem(
                        section: section,
                        shortcut: '${index + 1}',
                        selected: index == selectedIndex,
                        onTap: () => onSelected(index),
                      ),
                  ],
                ),
              ),
              const _SidebarStatus(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.section,
    required this.shortcut,
    required this.selected,
    required this.onTap,
  });

  final _Section section;
  final String shortcut;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final modifier = theme.platform == TargetPlatform.macOS ? '⌘' : 'Ctrl+';
    return Tooltip(
      message: '${section.label} ($modifier$shortcut)',
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 600),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onTap,
            child: Container(
              height: 48 + theme.visualDensity.baseSizeAdjustment.dy,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(selected ? section.selectedIcon : section.icon, size: 20, color: color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      section.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Active jobs, pending updates and the app version.
class _SidebarStatus extends SignalWidget {
  const _SidebarStatus();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final jobs = AppScope.of(context).jobs.jobs.value;
    final active = jobs.where((job) => job.isActive).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.isNotEmpty)
          TextButton.icon(
            onPressed: () => showJobsDialog(context),
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: AppStatusColors.of(context).info,
              iconSize: 16,
              textStyle: theme.textTheme.bodySmall,
            ),
            icon: const _JobsActivityIcon(key: ValueKey('statusBarJobsIndicator')),
            label: Text(
              '${active.length} · ${active.first.label}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        const UpdatesStatusChip(),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: Text(appVersion, style: theme.textTheme.bodySmall),
        ),
      ],
    );
  }
}

/// Rotating sync icon shown next to the active-jobs label in the sidebar so
/// running work is visible at a glance. Honors the OS "disable animations"
/// accessibility setting with a static icon.
class _JobsActivityIcon extends StatefulWidget {
  const _JobsActivityIcon({super.key});

  @override
  State<_JobsActivityIcon> createState() => _JobsActivityIconState();
}

class _JobsActivityIconState extends State<_JobsActivityIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.sync);
    if (MediaQuery.disableAnimationsOf(context)) {
      return icon;
    }
    return RotationTransition(turns: _controller, child: icon);
  }
}
