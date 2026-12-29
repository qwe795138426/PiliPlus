import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/widgets/header_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/player_control_bar.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class BottomControl extends StatefulWidget {
  const BottomControl({
    super.key,
    required this.plPlayerController,
    required this.liveRoomCtr,
    required this.onRefresh,
    this.subTitleStyle = const TextStyle(fontSize: 12),
    this.titleStyle = const TextStyle(fontSize: 14),
  });

  final PlPlayerController plPlayerController;
  final LiveRoomController liveRoomCtr;
  final VoidCallback onRefresh;

  final TextStyle subTitleStyle;
  final TextStyle titleStyle;

  @override
  State<BottomControl> createState() => _BottomControlState();
}

class _BottomControlState extends State<BottomControl> with HeaderMixin {
  late final LiveRoomController liveRoomCtr = widget.liveRoomCtr;
  @override
  late final PlPlayerController plPlayerController = widget.plPlayerController;
  @override
  ThemeData get theme => ThemeUtils.darkTheme;

  @override
  Widget build(BuildContext context) {
    final isFullScreen = plPlayerController.isFullScreen.value;
    return Padding(
      padding: const .symmetric(horizontal: 12, vertical: 6),
      child: Material(
        type: .transparency,
        child: PlayerControlBar(
          children: [
            PlayOrPauseButton(plPlayerController: plPlayerController),
            ComBtn(
              height: 44,
              tooltip: '刷新',
              icon: const Icon(
                Icons.refresh,
                size: 18,
                color: Colors.white,
              ),
              onTap: widget.onRefresh,
            ),
            ComBtn(
              height: 44,
              tooltip: '屏蔽',
              icon: const Icon(
                size: 18,
                Icons.block,
                color: Colors.white,
              ),
              onTap: () {
                if (kDebugMode || liveRoomCtr.isMainLogin) {
                  Get.toNamed(
                    '/liveDmBlockPage',
                    parameters: {
                      'roomId': liveRoomCtr.roomId.toString(),
                    },
                    arguments: liveRoomCtr,
                  );
                } else {
                  SmartDialog.showToast('账号未登录');
                }
              },
            ),
            Obx(
              () {
                final enableShowLiveDanmaku =
                    plPlayerController.enableShowLiveDanmaku.value;
                return ComBtn(
                  height: 44,
                  tooltip: "${enableShowLiveDanmaku ? '关闭' : '开启'}弹幕",
                  icon: enableShowLiveDanmaku
                      ? const Icon(
                          size: 18,
                          CustomIcons.dm_on,
                          color: Colors.white,
                        )
                      : const Icon(
                          size: 18,
                          CustomIcons.dm_off,
                          color: Colors.white,
                        ),
                  onTap: () {
                    final newVal = !enableShowLiveDanmaku;
                    plPlayerController.enableShowLiveDanmaku.value = newVal;
                    if (!plPlayerController.tempPlayerConf) {
                      GStorage.setting.put(
                        SettingBoxKey.enableShowLiveDanmaku,
                        newVal,
                      );
                    }
                  },
                );
              },
            ),
            ComBtn(
              height: 44,
              tooltip: '弹幕设置',
              icon: const Icon(
                size: 18,
                CustomIcons.dm_settings,
                color: Colors.white,
              ),
              onTap: () => showSetDanmaku(isLive: true),
            ),
            Obx(
              () => PopupMenuButton<VideoFitType>(
                tooltip: '画面比例',
                initialValue: plPlayerController.videoFit.value,
                color: const Color(0xF01C1C1C),
                itemBuilder: (context) {
                  return VideoFitType.values
                      .map(
                        (boxFit) => PopupMenuItem<VideoFitType>(
                          height: 48,
                          padding: const EdgeInsets.only(left: 30),
                          value: boxFit,
                          onTap: () =>
                              plPlayerController.toggleVideoFit(boxFit),
                          child: Text(
                            boxFit.desc,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                      .toList();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  child: Text(
                    plPlayerController.videoFit.value.desc,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
            Obx(
              () {
                final quality = liveRoomCtr.currentQn.value;
                if (quality == null) {
                  return const SizedBox.shrink();
                }
                return PopupMenuButton<LiveQuality>(
                  tooltip: '画质',
                  padding: .zero,
                  initialValue: quality,
                  onSelected: liveRoomCtr.changeQn,
                  color: const Color(0xF01C1C1C),
                  itemBuilder: (context) {
                    return liveRoomCtr.acceptQnList
                        .map(
                          (e) => PopupMenuItem<LiveQuality>(
                            height: 48,
                            padding: const EdgeInsets.only(left: 30),
                            value: e,
                            child: Text(
                              e.desc,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                        .toList();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Text(
                      quality.desc,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                );
              },
            ),
            if (!plPlayerController.isDesktopPip)
              ComBtn(
                height: 44,
                tooltip: isFullScreen ? '退出全屏' : '全屏',
                icon: isFullScreen
                    ? const Icon(
                        Icons.fullscreen_exit,
                        size: 24,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.fullscreen,
                        size: 24,
                        color: Colors.white,
                      ),
                onTap: () =>
                    plPlayerController.triggerFullScreen(status: !isFullScreen),
                secondaryActionLabel: isFullScreen ? '退出应用内全屏' : '应用内全屏',
                onSecondaryTap: () => plPlayerController.triggerFullScreen(
                  status: !isFullScreen,
                  inAppFullScreen: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
