/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:flutter/widgets.dart';

/// Header groups keep their native hit regions. In landscape full screen the
/// action row owns its natural width and the title uses only leftover space.
class HeaderLayout extends StatelessWidget {
  const HeaderLayout({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.subactions,
    this.inlineActions = false,
  });

  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget actions;
  final Widget? subactions;
  final bool inlineActions;

  Widget _titleColumn() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [?title, ?subtitle],
  );

  Widget _inlineTitleAndActions() => LayoutBuilder(
    builder: (context, constraints) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: _titleColumn(),
            ),
          ),
        ),
        ConstrainedBox(
          // The outer row already reserved the leading controls. Give the
          // actions that entire remaining width before laying out the title.
          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
          child: actions,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: inlineActions
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          ?leading,
          Expanded(
            child: title == null
                ? actions
                : inlineActions
                ? _inlineTitleAndActions()
                : _titleColumn(),
          ),
        ],
      ),
      if (title != null && !inlineActions) actions,
      ?subactions,
    ],
  );
}
