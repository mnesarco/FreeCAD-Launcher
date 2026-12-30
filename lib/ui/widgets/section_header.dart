// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';

/// Title of a section, with its left-aligned tabs when it has any.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.tabs, this.controller});

  final String title;
  final List<String>? tabs;
  final TabController? controller;

  @override
  Widget build(BuildContext context) {
    final tabs = this.tabs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, tabs == null ? 12 : 0),
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (tabs != null)
          TabBar(
            controller: controller,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: [for (final tab in tabs) Tab(text: tab, height: 40)],
          ),
      ],
    );
  }
}
