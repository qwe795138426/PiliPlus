import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

/// Shared by a horizontal card and its loading state. Measure the actual grid
/// cell (not the window) so both have the same cover and title origin.
class VideoCardHLayout extends StatelessWidget {
  const VideoCardHLayout({
    super.key,
    required this.cover,
    required this.details,
  });

  final Widget cover;
  final Widget details;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Style.safeSpace,
      vertical: 5,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * .4).clamp(112.0, 160.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: width,
              height: width / Style.aspectRatio,
              child: cover,
            ),
            const SizedBox(width: 10),
            Expanded(child: details),
          ],
        );
      },
    ),
  );
}
