// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

import 'package:freecad_launcher/ui/theme/app_colors.dart';

enum CompactBadgeTone { neutral, info, success, warning, danger, running }

class CompactBadge extends StatelessWidget {
  const CompactBadge({
    super.key,
    required this.label,
    this.icon,
    this.tone = CompactBadgeTone.neutral,
  });

  final String label;
  final IconData? icon;
  final CompactBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);
    final (background, foreground) = switch (tone) {
      CompactBadgeTone.neutral => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
      CompactBadgeTone.info => (status.infoContainer, status.onInfoContainer),
      CompactBadgeTone.success => (status.successContainer, status.onSuccessContainer),
      CompactBadgeTone.warning => (status.warningContainer, status.onWarningContainer),
      CompactBadgeTone.danger => (scheme.errorContainer, scheme.onErrorContainer),
      CompactBadgeTone.running => (status.runningContainer, status.onRunningContainer),
    };

    return Container(
      constraints: const BoxConstraints(minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(4)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: foreground), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontSize: 12,
                height: 1.2,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
