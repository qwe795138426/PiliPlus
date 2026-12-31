import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/portrait_player_layout.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BottomControl extends StatelessWidget {
  const BottomControl({
    super.key,
    required this.isFullScreen,
    required this.toolbarAnimCtr,
    required this.controller,
    required this.buildBottomControl,
    required this.videoDetailController,
    this.portraitLayout,
    this.buildInlineControls,
  });

  final bool isFullScreen;
  final AnimationController toolbarAnimCtr;
  final PlPlayerController controller;
  final ValueGetter<Widget> buildBottomControl;
  final VideoDetailController videoDetailController;
  final PortraitPlayerLayout? portraitLayout;
  final Widget Function(Widget timeline)? buildInlineControls;

  void onDragStart(ThumbDragDetails duration) {
    feedBack();
    controller.onSeekStart(duration.seconds);
  }

  void onDragUpdate(ThumbDragDetails duration) {
    if (!controller.isFileSource && controller.showSeekPreview) {
      controller.updatePreviewIndex(duration.seconds);
      if (controller.hoverDx != null) {
        controller.hoverDx = duration.localPosition.dx;
      }
    }
    controller.seekPosition.value = duration.seconds;
  }

  void onSeek(int milliseconds) {
    controller
      ..hoverDx = null
      ..position.value = milliseconds ~/ 1000
      ..onSeekEnd()
      ..seekTo(Duration(milliseconds: milliseconds));
  }

  void _onHover(double dx, int seconds) {
    if (toolbarAnimCtr.isAnimating) return;
    if (controller.isSeeking.rawValue) return;
    controller
      ..hoverDx = dx
      ..seekPosition.value = seconds
      ..updatePreviewIndex(seconds);
  }

  void _onExit() {
    if (controller.isSeeking.rawValue || controller.hoverDx == null) {
      return;
    }
    controller
      ..hidePreview()
      ..hideTaskControls();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final primary = colorScheme.isLight
        ? colorScheme.inversePrimary
        : colorScheme.primary;
    final thumbGlowColor = primary.withAlpha(80);

    final enableHover =
        PlatformUtils.isDesktop &&
        controller.showSeekPreview &&
        !controller.isFileSource;

    final portrait = portraitLayout;
    final timeline = Obx(
      () => Offstage(
        offstage: !controller.showControls.value,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            SizedBox(
              height: portrait == null ? null : 22,
              child: Obx(
                () => ProgressBar(
                  progress: controller.progress,
                  buffered: controller.buffered.value,
                  total: controller.duration.value,
                  progressBarColor: primary,
                  baseBarColor: const Color(0x33FFFFFF),
                  bufferedBarColor: const Color(0x66FFFFFF),
                  thumbColor: Colors.white,
                  thumbGlowColor: thumbGlowColor,
                  barHeight: 4,
                  thumbRadius: 7,
                  thumbGlowRadius: 25,
                  onDragStart: onDragStart,
                  onDragUpdate: onDragUpdate,
                  onSeek: onSeek,
                  onHover: enableHover ? _onHover : null,
                  onExit: enableHover ? _onExit : null,
                ),
              ),
            ),
            if (videoDetailController.showBlockControls &&
                videoDetailController.segmentProgressList.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: portrait == null ? 5.25 : 9.25,
                child: SegmentProgressBar(
                  segments: videoDetailController.segmentProgressList,
                ),
              ),
            if (controller.showViewPoints &&
                videoDetailController.viewPointList.isNotEmpty &&
                videoDetailController.showVP.value)
              Padding(
                padding: EdgeInsets.only(
                  bottom: portrait == null ? 8.75 : 12.75,
                ),
                child: ViewPointSegmentProgressBar(
                  segments: videoDetailController.viewPointList,
                  onSeek: PlatformUtils.isDesktop ? controller.seekTo : null,
                ),
              ),
            if (videoDetailController.showDmTrendChart.value)
              if (videoDetailController.dmTrend.value?.dataOrNull
                  case final list?)
                buildDmChart(
                  primary,
                  list,
                  videoDetailController,
                  portrait == null ? 4.5 : 8.5,
                ),
          ],
        ),
      ),
    );
    if (portrait != null) {
      final rail = Padding(
        padding: EdgeInsets.symmetric(horizontal: portrait.inlineSeek ? 8 : 16),
        child: SizedBox(
          height: PortraitPlayerLayout.seekExtent,
          child: Align(alignment: Alignment.bottomCenter, child: timeline),
        ),
      );
      if (portrait.inlineSeek) return buildInlineControls!(rail);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [rail, buildBottomControl()],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: timeline,
          ),
          buildBottomControl(),
        ],
      ),
    );
  }
}
