// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Narrowest section that fits a list and its detail side by side.
const double masterDetailWidth = 840;

/// A list next to its detail. In a narrow section only one of them is shown: the detail once the
/// user [opened] it, with a way back, and the list otherwise.
class MasterDetail extends StatefulWidget {
  const MasterDetail({
    super.key,
    required this.list,
    required this.detail,
    required this.opened,
    required this.onBack,
    this.listFraction = 0.4,
  });

  /// Built with whether the detail is visible next to the list. Read signals before the builders:
  /// they run during layout, where reads are not tracked.
  final Widget Function(bool sideBySide) list;

  /// Null when there is nothing to show, which leaves the list alone. `onBack` is null side by
  /// side.
  final Widget Function(VoidCallback? onBack)? detail;
  final bool opened;
  final VoidCallback onBack;
  final double listFraction;

  @override
  State<MasterDetail> createState() => _MasterDetailState();
}

class _MasterDetailState extends State<MasterDetail> {
  /// Keeps the state of the detail when a resize switches the layout.
  final GlobalKey _detailKey = GlobalKey();

  Widget _detail(BuildContext context, Widget child) => Material(
    key: _detailKey,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final detail = widget.detail;
        final width = constraints.maxWidth;
        if (detail == null || (width < masterDetailWidth && !widget.opened)) {
          return widget.list(false);
        }
        if (width < masterDetailWidth) {
          return _detail(context, detail(widget.onBack));
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: math.max(420, width * widget.listFraction), child: widget.list(true)),
            const VerticalDivider(width: 1),
            Expanded(child: _detail(context, detail(null))),
          ],
        );
      },
    );
  }
}
