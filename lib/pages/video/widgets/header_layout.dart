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

/// Header groups keep their native hit regions. Titles and metadata are given
/// their own readable line instead of painting beneath a scaled action row.
class HeaderLayout extends StatelessWidget {
  const HeaderLayout({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.subactions,
  });

  final Widget? leading;
  final Widget? title;
  final Widget? subtitle;
  final Widget actions;
  final Widget? subactions;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          ?leading,
          Expanded(
            child: title == null
                ? actions
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [?title, ?subtitle],
                  ),
          ),
        ],
      ),
      if (title != null) actions,
      ?subactions,
    ],
  );
}
