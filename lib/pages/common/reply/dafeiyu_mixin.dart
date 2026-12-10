// 评论「大肥鱼」识别混入：在评论分页加载后离线打分，命中则由视图层隐藏。
// 规则引擎移植自 liyupi/dafeiyu-cleaner（MIT License）。
// 输出为概率分数而非结论；白名单与「显示」操作完全本地，不触碰任何互动接口。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/services/dafeiyu/detector.dart';
import 'package:PiliPlus/services/dafeiyu/sponsor_regex.dart';
import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

mixin DafeiyuFilterMixin<R> on ReplyController<R> {
  /// mid -> 判定结果（本会话内跨页缓存）
  final RxMap<int, DafeiyuJudgeResult> dafeiyuVerdicts = RxMap();

  /// 人工点开「显示」的 mid（会话内）
  final Set<int> _dafeiyuRevealed = {};

  /// 推广关键词（BSB 插件 sponsorRegex 规则）命中：mid -> 明细
  final RxMap<int, List<SponsorRegexMatch>> dafeiyuPromo = RxMap();

  bool get dafeiyuEnabled => Pref.dafeiyuEnabled;

  @override
  void handleListResponse(List<ReplyInfo> dataList) {
    super.handleListResponse(dataList);
    _dafeiyuAnalyse(dataList);
  }

  void _dafeiyuAnalyse(List<ReplyInfo> list) {
    if (!Pref.dafeiyuEnabled) return;
    final isRefresh = page == 1;
    if (isRefresh) {
      dafeiyuVerdicts.clear();
      dafeiyuPromo.clear();
      _dafeiyuRevealed.clear();
    }
    // 收集本页全部条目（含内联楼中楼）用于点名分析
    final all = <DafeiyuCommentItem>[];
    final tops = <ReplyInfo>[];
    void collect(ReplyInfo r, bool isReply) {
      all.add(
        DafeiyuCommentItem(
          mid: r.mid.toInt(),
          uname: r.member.name,
          rpid: r.id.toInt(),
          root: r.root.toInt(),
          text: r.content.message,
          isReply: isReply,
        ),
      );
      for (final sub in r.replies) {
        collect(sub, true);
      }
    }

    for (final r in list) {
      tops.add(r);
      collect(r, false);
    }
    final calloutMap = callouts(all);

    // 按账号聚合本页评论
    final perMid = <int, List<DafeiyuCommentItem>>{};
    for (final it in all) {
      (perMid[it.mid] ??= []).add(it);
    }

    final threshold = Pref.dafeiyuThreshold;
    // 推广关键词层（独立开关）
    if (Pref.dafeiyuPromoEnabled) {
      for (final r in tops) {
        final mid = r.mid.toInt();
        final hits = matchSponsorRules(
          r.content.message,
          minMatches: Pref.dafeiyuPromoMinMatches,
        );
        if (hits.isNotEmpty) {
          dafeiyuPromo[mid] = hits;
        }
      }
    }
    String? oidKey;
    try {
      oidKey = oid.toString();
    } catch (_) {
      oidKey = null;
    }
    final upId = upMid?.toInt();

    // 顶层评论数预聚合（避免循环内全表扫描）
    final topCounts = <int, int>{};
    for (final r in tops) {
      final mid = r.mid.toInt();
      topCounts[mid] = (topCounts[mid] ?? 0) + 1;
    }

    final pending = <int, _JudgeInput>{};
    for (final top in tops) {
      final mid = top.mid.toInt();
      if (dafeiyuVerdicts.containsKey(mid)) continue;
      final input = _JudgeInput(
        account: DafeiyuAccount(
          mid: mid,
          uname: top.member.name,
          level: top.member.level.toInt(),
          officialVerifyType: top.member.officialVerifyType.toInt(),
          vipStatus: top.member.vipStatus.toInt(),
          face: top.member.face.isEmpty ? null : top.member.face,
        ),
        texts: perMid[mid] ?? const [],
        topCount: topCounts[mid] ?? 1,
        calledOut: calloutMap[mid],
        prior: priorPagesFor(mid, upId, currentOid: oidKey),
        upMid: upId,
      );
      pending[mid] = input;
      dafeiyuVerdicts[mid] = input.run();
      // 记录前科（原始分达标即记账，避免自我强化）
      if (oidKey != null && upId != mid) {
        if (dafeiyuVerdicts[mid]!.raw >= threshold) {
          dafeiyuPrior.putIfAbsent(mid, () => <String>{}).add(oidKey);
        }
      }
    }
    // 头像蓝色辅助判定（可选，默认关闭）：只对临界样本做网络分析
    if (Pref.dafeiyuShowAvatar) {
      final borderline = pending.values
          .where(
            (e) =>
                e.account.avatarBlue == null &&
                e.account.face != null &&
                e.account.face!.isNotEmpty &&
                e.result.score >= threshold - 30 &&
                e.result.score <= threshold + 8,
          )
          .toList();
      if (borderline.isNotEmpty) {
        unawaited(_enrichWithAvatars(borderline, threshold));
      }
    }
  }

  Future<void> _enrichWithAvatars(
    Iterable<_JudgeInput> inputs,
    double threshold,
  ) async {
    String? oidKey;
    try {
      oidKey = oid.toString();
    } catch (_) {
      oidKey = null;
    }
    final upId = upMid?.toInt();
    for (final input in inputs) {
      final blue = await _fetchAvatarBlue(input.account.face!);
      if (blue == null) continue;
      input.account = DafeiyuAccount(
        mid: input.account.mid,
        uname: input.account.uname,
        level: input.account.level,
        officialVerifyType: input.account.officialVerifyType,
        vipStatus: input.account.vipStatus,
        sign: input.account.sign,
        face: input.account.face,
        avatarBlue: blue,
      );
      dafeiyuVerdicts[input.account.mid] = input.run();
      // 头像加分后达标同样记前科（与首次打分路径一致）
      if (oidKey != null && upId != input.account.mid) {
        if (input.result.raw >= threshold) {
          dafeiyuPrior
              .putIfAbsent(input.account.mid, () => <String>{})
              .add(oidKey);
        }
      }
    }
  }

  /// 「前科」：在其它页面被判定为大肥鱼的次数（排除当前页）
  int priorPagesFor(int mid, int? upId, {String? currentOid}) {
    if (mid == upId) return 0;
    final seen = dafeiyuPrior[mid];
    if (seen == null || seen.isEmpty) return 0;
    if (currentOid != null) seen.remove(currentOid);
    return seen.length;
  }

  /// 是否隐藏该条评论（视图层在 itemBuilder 中调用）
  bool dafeiyuShouldHide(ReplyInfo item) {
    if (!Pref.dafeiyuEnabled) return false;
    final mid = item.mid.toInt();
    if (_dafeiyuRevealed.contains(mid)) return false;
    if (dafeiyuWhitelist().contains(mid.toString())) return false;
    if (upMid != null && mid == upMid!.toInt()) return false;
    final verdict = dafeiyuVerdicts[mid];
    final isFish =
        verdict != null && levelOf(verdict.score, Pref.dafeiyuThreshold) == DafeiyuLevel.fish;
    if (isFish) return true;
    if (Pref.dafeiyuPromoEnabled && dafeiyuPromo.containsKey(mid)) return true;
    return false;
  }

  bool get dafeiyuShowPlaceholder => Pref.dafeiyuShowPlaceholder;

  /// 隐藏原因种类：'fish'（机器人评分）或 'promo'（推广关键词）
  String dafeiyuHideKind(int mid) =>
      Pref.dafeiyuPromoEnabled &&
              dafeiyuPromo.containsKey(mid) &&
              !dafeiyuVerdicts.containsKey(mid)
          ? 'promo'
          : 'fish';

  void dafeiyuReveal(int mid) => _dafeiyuRevealed.add(mid);

  Future<double?> _fetchAvatarBlue(String faceUrl) async {
    HttpClient? client;
    try {
      final src = faceUrl.split('@').first;
      final uri = Uri.parse(
        src.startsWith('//') ? 'https:$src' : src.replaceFirst('http:', 'https:'),
      );
      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return await decodeAvatarBlue(builder.takeBytes());
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }
}

/// 解码头像为 32x32 RGBA 并计算鲸鱼蓝占比
Future<double?> decodeAvatarBlue(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 32,
      targetHeight: 32,
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    if (data == null) return null;
    return blueRatioFromRgba(data.buffer.asUint8List());
  } catch (e) {
    if (kDebugMode) debugPrint('dafeiyu decodeAvatarBlue: $e');
    return null;
  }
}

class _JudgeInput {
  DafeiyuAccount account;
  final List<DafeiyuCommentItem> texts;
  final int topCount;
  final int? calledOut;
  final int prior;
  final int? upMid;
  DafeiyuJudgeResult result;

  _JudgeInput({
    required this.account,
    required this.texts,
    required this.topCount,
    required this.calledOut,
    required this.prior,
    required this.upMid,
  }) : result = const DafeiyuJudgeResult(0, 0, []);

  DafeiyuJudgeResult run() {
    result = judge(
      account,
      texts,
      topCount: topCount,
      calledOut: calledOut,
      priorPages: prior,
      upMid: upMid,
    );
    return result;
  }
}
