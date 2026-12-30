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

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Keep a legible measure on a wide display without making the width depend
/// on a short landscape viewport (or shrinking it when the keyboard appears).
class ModalBottomSheetLayout extends StatelessWidget {
  const ModalBottomSheetLayout.width({super.key, required this.child})
    : adjustHeight = false;
  const ModalBottomSheetLayout.all({super.key, required this.child})
    : adjustHeight = true;

  final bool adjustHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(box.maxWidth, 640.0);
      final height = box.maxHeight;
      return Align(
        alignment: Alignment.bottomCenter,
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox(
          width: width,
          height: adjustHeight && height.isFinite
              ? (height < 640 && box.maxWidth > height ? height : height * .7)
              : null,
          child: child,
        ),
      );
    },
  );
}
