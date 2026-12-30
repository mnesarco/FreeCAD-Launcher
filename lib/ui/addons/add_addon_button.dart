// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

import 'package:freecad_launcher/l10n/gen/app_localizations.dart';

/// A click opens the catalog; the arrow also offers a custom source (D-136).
class AddAddonButton extends StatelessWidget {
  const AddAddonButton({super.key, required this.onCatalog, required this.onCustom});

  final VoidCallback onCatalog;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const radius = Radius.circular(6);
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.extension_outlined, size: 18),
          onPressed: onCatalog,
          child: Text(l10n.addonsAddFromCatalog),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.link, size: 18),
          onPressed: onCustom,
          child: Text(l10n.addonsAddCustom),
        ),
      ],
      builder: (context, menu, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton.tonalIcon(
            onPressed: onCatalog,
            style: FilledButton.styleFrom(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(left: radius),
              ),
            ),
            icon: const Icon(Icons.add),
            label: Text(l10n.addonsAdd),
          ),
          const SizedBox(width: 1),
          Tooltip(
            message: l10n.addonsAddMore,
            child: FilledButton.tonal(
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              style: FilledButton.styleFrom(
                minimumSize: const Size(36, 40),
                padding: EdgeInsets.zero,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.horizontal(right: radius),
                ),
              ),
              child: const Icon(Icons.arrow_drop_down),
            ),
          ),
        ],
      ),
    );
  }
}
