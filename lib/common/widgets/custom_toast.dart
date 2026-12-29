import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class CustomToast extends StatelessWidget {
  const CustomToast(this.msg, {super.key});

  final String msg;
  static double toastOpacity = Pref.defaultToastOp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return ViewSafeArea.horizontal(
      bottom: true,
      minLeft: Style.pageSpace,
      minRight: Style.pageSpace,
      minBottom: 30,
      child: Semantics(
        liveRegion: true,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const .symmetric(
            horizontal: Style.pageSpace,
            vertical: Style.safeSpace,
          ),
          decoration: BoxDecoration(
            color: c.inverseSurface.withValues(alpha: toastOpacity),
            borderRadius: Style.mdRadius,
          ),
          child: Text(
            msg,
            textAlign: .center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: c.onInverseSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget(this.msg, {super.key});
  final String msg;

  @override
  Widget build(BuildContext context) =>
      _FeedbackBody(message: msg, loading: true);
}

class NotifyWarning extends StatelessWidget {
  const NotifyWarning(this.msg, {super.key});
  final String msg;

  @override
  Widget build(BuildContext context) =>
      _FeedbackBody(message: msg, loading: false);
}

class _FeedbackBody extends StatelessWidget {
  const _FeedbackBody({required this.message, required this.loading});
  final String message;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const .symmetric(horizontal: Style.pageSpace),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          border: Border.all(color: c.outlineVariant, width: 0),
          borderRadius: Style.mdRadius,
        ),
        padding: const .symmetric(
          horizontal: Style.pageSpace,
          vertical: Style.safeSpace,
        ),
        child: Row(
          mainAxisSize: .min,
          spacing: Style.safeSpace,
          children: [
            if (loading && !MediaQuery.disableAnimationsOf(context))
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else
              Icon(
                loading
                    ? Icons.hourglass_empty_rounded
                    : Icons.info_outline_rounded,
                color: c.primary,
                size: 22,
              ),
            Flexible(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: c.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
