import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:material_ui/material_ui.dart';

/// Inline empty/error state shared by feeds, management lists and detail
/// panels. Keep the server explanation selectable and the action optional.
class HttpError extends StatelessWidget {
  const HttpError({
    super.key,
    this.isSliver = true,
    this.errMsg,
    this.onReload,
    this.btnText,
    this.safeArea = true,
  });

  final bool isSliver;
  final String? errMsg;
  final VoidCallback? onReload;
  final String? btnText;
  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final message = errMsg?.trim();
    final hasDetails = message != null && message.isNotEmpty;
    final content = Padding(
      padding: const .fromLTRB(
        Style.pageSpace,
        Style.sectionGap,
        Style.pageSpace,
        Style.pageSpace,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: .min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  borderRadius: Style.mdRadius,
                ),
                child: Padding(
                  padding: const .all(Style.safeSpace),
                  child: Icon(
                    hasDetails
                        ? Icons.info_outline_rounded
                        : Icons.video_library_outlined,
                    color: c.onSurfaceVariant,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(height: Style.safeSpace),
              // Some callers supply an empty-state explanation, not an error
              // (e.g. an empty reply list). Do not invent a network failure.
              SelectionText(
                hasDetails ? message : '暂无内容',
                textAlign: .center,
                style: theme.textTheme.titleSmall?.copyWith(color: c.onSurface),
              ),
              if (onReload != null) ...[
                const SizedBox(height: Style.safeSpace),
                FilledButton.tonalIcon(
                  onPressed: onReload,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(btnText ?? '点击重试', textAlign: .center),
                ),
              ],
              if (safeArea)
                const ViewSafeArea.bottom(minBottom: Style.pageSpace),
            ],
          ),
        ),
      ),
    );
    if (isSliver) {
      return SliverLayoutBuilder(
        builder: (context, constraints) {
          // Give a standalone state breathing room. An inline state after other
          // list content remains compact; its extent must not change on scroll.
          final available =
              constraints.viewportMainAxisExtent -
              constraints.precedingScrollExtent;
          final top = ((available - 320) / 3).clamp(0.0, 120.0);
          return SliverToBoxAdapter(
            child: Padding(
              padding: .only(top: top),
              child: content,
            ),
          );
        },
      );
    }
    return LayoutBuilder(
      builder: (context, box) => box.hasBoundedHeight
          ? SingleChildScrollView(primary: false, child: content)
          : content,
    );
  }
}
