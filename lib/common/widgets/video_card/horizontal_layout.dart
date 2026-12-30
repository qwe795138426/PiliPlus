import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

/// Shared by a horizontal card and its loading state. Measure the actual grid
/// cell (not the window) so both have the same cover and title origin.
class VideoCardHLayout extends StatelessWidget {
  const VideoCardHLayout({
    super.key,
    required this.cover,
    required this.details,
    this.flush = false,
  });

  final Widget cover;
  final Widget details;
  // True when the surrounding list already owns the page gutter.
  final bool flush;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: flush ? 0 : Style.safeSpace,
      vertical: flush ? Style.compactSpace : 5,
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
