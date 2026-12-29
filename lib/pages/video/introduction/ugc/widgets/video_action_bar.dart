import 'package:material_ui/material_ui.dart';

/// Each action owns an Expanded slot. Keep the actions in the same order and
/// on one line, even when the system text scale changes.
class VideoActionBar extends StatelessWidget {
  const VideoActionBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}
