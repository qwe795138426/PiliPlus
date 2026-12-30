import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

Future<bool> showConfirmDialog({
  required BuildContext context,
  required Widget title,
  Widget? content,
  VoidCallback? onConfirm,
}) async {
  return await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.dialog(context),
        builder: (context) => AlertDialog(
          scrollable: true,
          title: title,
          content: content,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              style: TextButton.styleFrom(
                foregroundColor: ColorScheme.of(context).onSurfaceVariant,
              ),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context, true);
                onConfirm?.call();
              },
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
}

void showPgcFollowDialog({
  required BuildContext context,
  required String type,
  required int followStatus,
  required ValueChanged<int> onUpdateStatus,
}) {
  showDialog(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) {
      final c = ColorScheme.of(context);
      void update(int status) {
        Navigator.pop(context);
        onUpdateStatus(status);
      }

      return SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .all(Style.cardSpace),
        children: [
          for (final (status, title) in const [(3, '看过'), (2, '在看'), (1, '想看')])
            ListTile(
              shape: const RoundedRectangleBorder(borderRadius: Style.mdRadius),
              selected: status == followStatus,
              selectedTileColor: c.primaryContainer,
              selectedColor: c.onPrimaryContainer,
              title: Text('标记为$title'),
              trailing: status == followStatus
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: status == followStatus ? null : () => update(status),
            ),
          ListTile(title: Text('取消$type'), onTap: () => update(-1)),
        ],
      );
    },
  );
}
