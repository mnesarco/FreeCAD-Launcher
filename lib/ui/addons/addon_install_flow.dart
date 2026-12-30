// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:freecad_launcher/core/log.dart';
import 'package:freecad_launcher/core/result.dart';
import 'package:freecad_launcher/domain/addons/addon.dart';
import 'package:freecad_launcher/domain/addons/addon_dependencies.dart';
import 'package:freecad_launcher/domain/addons/addon_source.dart';
import 'package:freecad_launcher/l10n/gen/app_localizations.dart';
import 'package:freecad_launcher/state/app_services.dart';
import 'package:freecad_launcher/ui/addons/addon_dependencies_dialog.dart';
import 'package:freecad_launcher/ui/addons/addon_install_warnings_dialog.dart';
import 'package:freecad_launcher/ui/jobs/jobs_dialog.dart';

Future<void> installAddonIntoProfile(
  BuildContext context, {
  required Addon addon,
  required String branchRef,
  required String profileId,
  bool autoShowJobs = false,
}) async {
  final l10n = AppLocalizations.of(context);
  final controller = AppScope.of(context).addons;
  final messenger = ScaffoldMessenger.of(context);

  try {
    final plan = await controller.prepareDependencies(
      addonId: addon.id,
      branchRef: branchRef,
      profileId: profileId,
    );
    if (!context.mounted) {
      return;
    }
    AddonDependencySelection? selection;
    if (plan.hasInstallable || plan.invalidRequirements.isNotEmpty) {
      selection = await showAddonDependenciesDialog(
        context,
        addonName: addon.displayName,
        plan: plan,
      );
      if (!context.mounted || selection == null) {
        return;
      }
    }

    await _runInstall(
      context,
      addonId: addon.id,
      addonName: addon.displayName,
      profileId: profileId,
      autoShowJobs: autoShowJobs,
      run: (onDependencies) => controller.install(
        addonId: addon.id,
        branchRef: branchRef,
        profileId: profileId,
        selection: selection,
        onDependencies: onDependencies,
      ),
    );
  } on Object catch (error, stackTrace) {
    _reportFailure(messenger, l10n, error, stackTrace);
  }
}

Future<void> installCustomAddonIntoProfile(
  BuildContext context, {
  required CustomAddon addon,
  required String profileId,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await _runInstall(
      context,
      addonId: addon.addonId,
      addonName: addon.addonId,
      profileId: profileId,
      autoShowJobs: true,
      run: (onDependencies) => AppScope.of(
        context,
      ).addons.installCustom(addon: addon, profileId: profileId, onDependencies: onDependencies),
    );
  } on Object catch (error, stackTrace) {
    _reportFailure(messenger, l10n, error, stackTrace);
  }
}

Future<void> _runInstall(
  BuildContext context, {
  required String addonId,
  required String addonName,
  required String profileId,
  required bool autoShowJobs,
  required Future<Result<void>> Function(AddonDependencyHandler onDependencies) run,
}) async {
  final l10n = AppLocalizations.of(context);
  final controller = AppScope.of(context).addons;
  final messenger = ScaffoldMessenger.of(context);
  // The navigator outlives the caller: switching profile must not cancel a pending question.
  final host = Navigator.of(context).context;

  final installFuture = run((plan) async {
    if (!host.mounted) {
      return null;
    }
    return showAddonDependenciesDialog(host, addonName: addonName, plan: plan);
  });
  if (autoShowJobs) {
    unawaited(showJobsDialog(host));
  }
  final result = await installFuture;
  if (!host.mounted) {
    return;
  }
  result.fold(
    (_) {
      final requirementsError =
          controller.requirementsErrors.value[requirementErrorKey(profileId, addonId)];
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            requirementsError == null
                ? l10n.addonsInstalledMessage
                : '${l10n.addonsInstalledMessage}. '
                      '${l10n.addonsRequirementsFailed}: $requirementsError',
          ),
        ),
      );
      final warnings = controller.installWarnings.value[addonId] ?? const <String>[];
      if (warnings.isNotEmpty) {
        showAddonInstallWarningsDialog(host, addonName: addonName, warnings: warnings);
      }
    },
    (error) =>
        messenger.showSnackBar(SnackBar(content: Text('${l10n.addonsInstallFailed}: $error'))),
  );
}

void _reportFailure(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  Object error,
  StackTrace stackTrace,
) {
  appLogger.error(
    'addon install failed before the job started',
    error: error,
    stackTrace: stackTrace,
    tag: 'addons',
  );
  if (messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text('${l10n.addonsInstallFailed}: $error')));
  }
}
