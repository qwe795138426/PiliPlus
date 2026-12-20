import 'dart:async' show StreamSubscription, Timer;
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/utils/danmaku_time_parser.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

mixin BlockConfigMixin {
  late final pgcSkipType = Pref.pgcSkipType;
  late final enablePgcSkip = pgcSkipType != SkipType.disable;
  late final enableSponsorBlock = Pref.enableSponsorBlock;
  late final enableBlock = enableSponsorBlock || enablePgcSkip;
  late final blockColor = Pref.blockColor;
  late final blockLimit = Pref.blockLimit * 1000;
  late final blockSettings = Pref.blockSettings;
  late final enableList = blockSettings
      .where((item) => item.second != SkipType.disable)
      .map((item) => item.first.name)
      .toSet();

  Color _getColor(SegmentType segment) => blockColor[segment.index];
}

mixin BlockMixin on GetxController {
  int? _lastBlockPos;
  int _blockGeneration = 0;
  int _queryId = 0;
  int _listenerId = 0;
  final _seeking = <SegmentModel>{};
  BlockConfigMixin get blockConfig;
  StreamSubscription<Duration>? _blockListener;
  StreamSubscription<Duration>? get blockListener => _blockListener;
  late final List<SegmentModel> _segmentList = <SegmentModel>[];
  late final RxList<Segment> segmentProgressList = <Segment>[].obs;

  Timer? _skipTimer;
  late final listKey = GlobalKey<AnimatedListState>();
  late final List<Object> listData = [];

  // —— 弹幕时间点跳过（Re:BilibiliSponsorBlock danmakuSkip 移植）——
  /// 弹幕片段在进度条上的展示色（青色，与各类别颜色区分）
  static const Color danmakuSegmentColor = Color(0xFF00BCD4);

  /// 单视频弹幕片段数量上限，防止刷屏弹幕把进度条填满
  static const int _maxDanmakuSegments = 8;

  /// 弹幕出现到片段生效的延迟（插件对普通弹幕取 1s）
  static const int _danmakuStartDelayMs = 1000;

  /// 实时读取（设置变更立即生效；脏数据回退禁用）
  SkipType get danmakuSkipType {
    try {
      return SkipType.values.byName(Pref.danmakuSkipType);
    } catch (_) {
      return SkipType.disable;
    }
  }

  RxString? get videoLabel => null;
  Player? get player;
  bool get autoPlay;
  int? get timeLength;
  bool get preInitPlayer;
  int get currPosInMilliseconds;
  bool get isFullScreen => false;

  bool get isUgc;
  bool get isFileSource => false;
  late final isBlock = isUgc || !blockConfig.enablePgcSkip;

  bool get ownsSkipSource => !isClosed;
  int? get skipCid => null;
  Stream<Duration>? get skipPositions => player?.stream.position;

  Future<LoadingState<List<SegmentItemModel>>> loadSkipSegments(
    String bvid,
    int cid,
  ) => SponsorBlock.getSkipSegments(bvid: bvid, cid: cid);

  Future<void> querySponsorBlock({
    required String bvid,
    required int cid,
  }) async {
    final query = ++_queryId;
    final result = await loadSkipSegments(bvid, cid);
    if (isClosed || query != _queryId || !Pref.enableSponsorBlock) return;
    switch (result) {
      case Success<List<SegmentItemModel>>(:final response):
        handleSBData(
          response
              .where((item) => item.cid == null || item.cid == '$cid')
              .toList(),
        );
      case Error(:final code) when code != 404:
        if (kDebugMode) {
          result.toast();
        }
      default:
    }
  }

  void initSkip() {
    if (!ownsSkipSource || _segmentList.isEmpty || _blockListener != null) {
      return;
    }
    final positions = skipPositions;
    if (positions == null) return;
    final listener = ++_listenerId;
    _blockListener = positions.listen((position) {
      if (listener == _listenerId && ownsSkipSource) _onPosChanged(position);
    });
  }

  SkipType _effectiveType(SegmentModel item) {
    if (item.isDanmaku) return danmakuSkipType;
    if (!isBlock) return Pref.pgcSkipType;
    return Pref.enableSponsorBlock ? item.skipType : SkipType.disable;
  }

  void _onPosChanged(Duration position) {
    final currentPos = position.inSeconds;
    if (currentPos != _lastBlockPos) {
      _lastBlockPos = currentPos;
      final msPos = position.inMilliseconds;
      for (SegmentModel item in _segmentList) {
        // if (kDebugMode) {
        //   debugPrint(
        //       '${position.inSeconds},,${item.segment.first},,${item.segment.second},,${item.skipType.name},,${item.hasSkipped}');
        // }
        if (msPos >= item.segment.$1 && msPos < item.segment.$2) {
          final type = _effectiveType(item);
          if (type == SkipType.disable || type == SkipType.showOnly) continue;
          switch (type) {
            case SkipType.alwaysSkip:
              onSkip(item);
              break;
            case SkipType.skipOnce:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onSkip(item);
              }
              break;
            case SkipType.skipManually:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onAddItem(item);
              }
              break;
            default:
              break;
          }
          break;
        } else {
          switch (item.isDanmaku ? danmakuSkipType : item.skipType) {
            case .skipManually:
              item.hasSkipped = false;
            default:
          }
        }
      }
    }
  }

  void handleSBData(List<SegmentItemModel> list) {
    if (isClosed) return;

    if (list.isNotEmpty) {
      try {
        final valid = list.where(
          (item) =>
              (item.cid == null || skipCid == null || item.cid == '$skipCid') &&
              item.segment.length == 2 &&
              item.segment.first >= 0 &&
              item.segment.last >= item.segment.first &&
              blockConfig.enableList.contains(item.category),
        );
        if (valid.isEmpty) return;
        final duration = valid.first.videoDuration ?? timeLength;
        if (duration == null || duration <= 0 || !duration.isFinite) return;
        final seen = _segmentList.map((e) => e.uuid).toSet();
        final added = valid
            .where(
              (item) => item.uuid.isEmpty || seen.add(item.uuid),
            )
            .map(
              (item) {
                final segmentModel = SegmentModel.fromItemModel(
                  item,
                  isBlock ? blockConfig : null,
                );
                if (segmentModel.segment == const (0, 0)) {
                  videoLabel?.value +=
                      '${videoLabel!.value.isNotEmpty ? '/' : ''}${segmentModel.segmentType.title}';
                }

                return segmentModel;
              },
            )
            .toList();
        _segmentList.insertAll(0, added);

        segmentProgressList.addAll(
          added.map((e) {
            double start = (e.segment.$1 / duration).clamp(0.0, 1.0);
            double end = (e.segment.$2 / duration).clamp(0.0, 1.0);
            return Segment(
              start: start,
              end: end,
              color: blockConfig._getColor(e.segmentType),
            );
          }),
        );

        if (_blockListener == null && (autoPlay || preInitPlayer)) {
          initSkip();
        }
      } catch (e) {
        if (kDebugMode) debugPrint('failed to parse sponsorblock: $e');
      }
    }
  }

  void onAddItem(Object item) {
    if (listData.contains(item)) return;
    listData.insert(0, item);
    listKey.currentState?.insertItem(0);
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (listData.isNotEmpty) {
        onRemoveItem(listData.length - 1, listData.last);
      }
    });
  }

  void onRemoveItem(int index, Object item) {
    EasyThrottle.throttle(
      'onRemoveItem',
      const Duration(milliseconds: 500),
      () {
        try {
          listData.removeAt(index);
          if (listData.isEmpty) {
            _stopSkipTimer();
          }
          listKey.currentState?.removeItem(
            index,
            (context, animation) => buildItem(item, animation),
          );
        } catch (_) {}
      },
    );
  }

  Widget buildItem(Object item, Animation<double> animation) =>
      throw UnimplementedError();

  void _stopSkipTimer() {
    if (_skipTimer != null) {
      _skipTimer!.cancel();
      _skipTimer = null;
    }
  }

  Future<void>? onSeek(Duration duration);

  void _skipToast(SegmentModel item) {
    if (autoPlay && Pref.blockToast) {
      _showBlockToast(
        item.isDanmaku ? '已跳过弹幕指向片段' : '已跳过${item.segmentType.shortTitle}片段',
      );
    }
    // 弹幕片段非服务器数据，不统计上报
    if (!item.isDanmaku && isBlock && Pref.blockTrack) {
      SponsorBlock.viewedVideoSponsorTime(item.uuid);
    }
  }

  Future<void> onSkip(SegmentModel item, {bool isSkip = true}) async {
    if (!ownsSkipSource ||
        !_segmentList.contains(item) ||
        _effectiveType(item) == SkipType.disable ||
        !_seeking.add(item)) {
      return;
    }
    final generation = _blockGeneration;
    final listener = _listenerId;
    bool current() =>
        ownsSkipSource &&
        generation == _blockGeneration &&
        listener == _listenerId &&
        _effectiveType(item) != SkipType.disable;
    try {
      await onSeek(Duration(milliseconds: item.segment.$2));
      if (!current()) return;
      if (isSkip) {
        _skipToast(item);
      } else {
        _showBlockToast(
          item.isDanmaku ? '已跳至弹幕指向片段' : '已跳至${item.segmentType.shortTitle}',
        );
      }
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) debugPrint('failed to skip: $e');
      if (isSkip) {
        _showBlockToast('${item.segmentType.shortTitle}片段跳过失败');
      } else {
        _showBlockToast('跳转失败');
      }
    } finally {
      if (listener == _listenerId) _seeking.remove(item);
    }
  }

  void _showBlockToast(String msg) {
    SmartDialog.showToast(
      msg,
      alignment: isFullScreen ? const Alignment(0, 0.7) : null,
    );
  }

  void _showVoteDialog(SegmentModel segment) {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: [
          DialogOption(
            child: const Text('赞成票', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _doVote(segment.uuid, 1);
            },
          ),
          DialogOption(
            child: const Text('反对票', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _doVote(segment.uuid, 0);
            },
          ),
          DialogOption(
            child: const Text('更改类别', style: TextStyle(fontSize: 14)),
            onPressed: () {
              Get.back();
              _showCategoryDialog(segment);
            },
          ),
        ],
      ),
    );
  }

  void _doVote(String uuid, int type) => SponsorBlock.voteOnSponsorTime(
    uuid: uuid,
    type: type,
  ).then((i) => SmartDialog.showToast(i.isSuccess ? '投票成功' : '投票失败: $i'));

  void _showCategoryDialog(SegmentModel segment) {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: SegmentType.values
            .map(
              (item) => ListTile(
                dense: true,
                onTap: () {
                  Get.back();
                  SponsorBlock.voteOnSponsorTime(
                    uuid: segment.uuid,
                    category: item,
                  ).then((i) {
                    SmartDialog.showToast(
                      '类别更改${i.isSuccess ? '成功' : '失败: $i'}',
                    );
                  });
                },
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: blockConfig._getColor(item),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: ' ${item.title}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void showSBDetail() {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: _segmentList
            .map(
              (item) => ListTile(
                onTap: () {
                  Get.back();
                  if (item.isDanmaku) {
                    // 弹幕片段无服务器 uuid，点击直接跳转
                    onSkip(item, isSkip: false);
                  } else if (isBlock) {
                    _showVoteDialog(item);
                  }
                },
                dense: true,
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: item.isDanmaku
                                ? danmakuSegmentColor
                                : blockConfig._getColor(item.segmentType),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: item.isDanmaku
                            ? ' 弹幕指向片段'
                            : ' ${item.segmentType.title}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
                contentPadding: const EdgeInsets.only(left: 16, right: 8),
                subtitle: Text(
                  '${DurationUtils.formatDuration(item.segment.$1 / 1000)} 至 ${DurationUtils.formatDuration(item.segment.$2 / 1000)}',
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.skipType.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (item.segment.$2 != 0)
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: IconButton(
                          tooltip: item.skipType == SkipType.showOnly
                              ? '跳至此片段'
                              : '跳过此片段',
                          onPressed: () {
                            Get.back();
                            onSkip(
                              item,
                              isSkip: item.skipType != SkipType.showOnly,
                            );
                          },
                          style: IconButton.styleFrom(
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: Icon(
                            item.skipType == SkipType.showOnly
                                ? Icons.my_location
                                : MdiIcons.debugStepOver,
                            size: 18,
                            color: ColorScheme.of(
                              context,
                            ).onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 10),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void cancelBlockListener() {
    _listenerId++;
    _seeking.clear();
    _lastBlockPos = null;
    if (_blockListener != null) {
      _blockListener!.cancel();
      _blockListener = null;
    }
  }

  void resetBlock() {
    _blockGeneration++;
    _queryId++;
    cancelBlockListener();
    for (var i = listData.length - 1; i >= 0; i--) {
      final item = listData[i];
      if (item is! SegmentModel) continue;
      listData.removeAt(i);
      listKey.currentState?.removeItem(
        i,
        (_, animation) => buildItem(item, animation),
      );
    }
    if (listData.isEmpty) _stopSkipTimer();
    videoLabel?.value = '';
    _segmentList.clear();
    segmentProgressList.clear();
    _danmakuSegmentCount = 0;
  }

  int _danmakuSegmentCount = 0;

  /// 从已加载的弹幕中提取「时间点」片段。
  ///
  /// 对齐插件 danmakuSkip.ts 行为：
  /// - 弹幕出现时间 + 1s 为片段起点，解析出的目标时间为终点；
  /// - 目标距起点不足 5s 或超出视频时长则忽略；
  /// - 已有片段（服务器/弹幕）覆盖起点附近 ±5s 则忽略
  ///   （对齐 checkTimeDanmakuSkip）；
  /// - 数量上限 [_maxDanmakuSegments]。
  void addDanmakuSegments(List<DanmakuElem> elems) {
    final skipType = danmakuSkipType;
    if (isClosed || skipType == SkipType.disable) return;
    final durationMs = timeLength ?? 0;
    if (durationMs <= 0) return;

    int added = 0;
    // 允许 2s 容差：弹幕批次异步加载期间播放仍在继续
    final minStartMs = currPosInMilliseconds - 2000;
    for (final elem in elems) {
      if (_danmakuSegmentCount >= _maxDanmakuSegments) break;

      final content = elem.content;
      final targetSec = parseTargetTimeFromDanmaku(
        content,
        elem.progress / 1000,
      );
      if (targetSec == null) continue;

      final startMs = elem.progress + _danmakuStartDelayMs;
      if (targetSec > durationMs / 1000) continue;
      final endMs = (targetSec * 1000).round();
      // 起点已过：插件只在弹幕出现时触发，拖进度条跨窗口加载的历史
      // 弹幕不应生成片段（否则 alwaysSkip 会瞬间把用户拽走）
      if (startMs < minStartMs) continue;
      // 目标过近或超出时长（对齐插件：targetTime < startTime + 5 / > duration）
      if (endMs < startMs + 5000 || endMs > durationMs) continue;
      // 已有片段覆盖起点附近 ±5s（对齐 isSegmentMarkedNearCurrentTime）
      if (_segmentList.any(
        (item) =>
            item.segment.$1 <= startMs + 5000 &&
            item.segment.$2 >= startMs - 5000 &&
            _effectiveType(item) != SkipType.disable,
      )) {
        continue;
      }

      final model = SegmentModel(
        uuid: 'danmaku-${elem.id}-${elem.progress}',
        segmentType: SegmentType.sponsor,
        segment: (startMs, endMs),
        skipType: skipType,
        isDanmaku: true,
      );
      _segmentList.add(model);
      segmentProgressList.add(
        Segment(
          start: (startMs / durationMs).clamp(0.0, 1.0),
          end: (endMs / durationMs).clamp(0.0, 1.0),
          color: danmakuSegmentColor,
        ),
      );
      _danmakuSegmentCount++;
      added++;
    }

    if (added > 0 && _blockListener == null && (autoPlay || preInitPlayer)) {
      initSkip();
    }
  }

  Duration? getFirstSegment([int pos = 0]) {
    for (var i in _segmentList..sort()) {
      final (start, end) = i.segment;
      if (start == end) {
        continue;
      } else if (start - pos < 100) {
        if (switch (_effectiveType(i)) {
          .alwaysSkip => true,
          .skipOnce => !i.hasSkipped,
          _ => false,
        }) {
          _skipToast(i);
          i.hasSkipped = true;
          pos = math.max(pos, i.segment.$2);
        }
      } else {
        break;
      }
    }
    if (pos != 0) {
      return Duration(milliseconds: pos);
    }
    return null;
  }

  @override
  void onClose() {
    _stopSkipTimer();
    resetBlock();
    super.onClose();
  }
}
