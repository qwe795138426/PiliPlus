import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart'
    show DanmakuElem;
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Content, MainListReply, Member, ReplyInfo, SubjectControl;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/pages/common/reply/dafeiyu_mixin.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart' show Player;

class _Replies extends ReplyController<MainListReply> with DafeiyuFilterMixin {
  @override
  int oid = 1;
  @override
  int get replyType => 1;
  @override
  int get sourceId => oid;
  final requests = <Completer<LoadingState<MainListReply>>>[];
  final top = Completer<LoadingState<void>>();
  @override
  Future<LoadingState<void>> requestTop(ReplyInfo item, Object oid, int type) =>
      top.future;
  final offsets = <String?>[];
  final avatar = Completer<double?>();
  int avatarRequests = 0;
  @override
  Future<double?> fetchAvatarBlue(String faceUrl) {
    avatarRequests++;
    return avatar.future;
  }

  @override
  Future<LoadingState<MainListReply>> customGetData() {
    offsets.add(nextOffset);
    final request = Completer<LoadingState<MainListReply>>();
    requests.add(request);
    return request.future;
  }

  @override
  List<ReplyInfo> getDataList(MainListReply response) => response.replies;
}

class _Skips extends GetxController with BlockConfigMixin, BlockMixin {
  @override
  BlockConfigMixin get blockConfig => this;
  @override
  bool get autoPlay => true;
  @override
  bool get preInitPlayer => false;
  @override
  int get timeLength => 60000;
  @override
  int get currPosInMilliseconds => 0;
  @override
  bool get isUgc => true;
  @override
  Player? get player => null;
  @override
  int skipCid = 1;
  @override
  bool ownsSkipSource = true;
  final positions = StreamController<Duration>.broadcast(sync: true);
  @override
  Stream<Duration> get skipPositions => positions.stream;
  final seeks = <int>[];
  final requests = <Completer<LoadingState<List<SegmentItemModel>>>>[];
  @override
  Future<LoadingState<List<SegmentItemModel>>> loadSkipSegments(
    String bvid,
    int cid,
  ) {
    final request = Completer<LoadingState<List<SegmentItemModel>>>();
    requests.add(request);
    return request.future;
  }

  void tick(int seconds) => positions.add(Duration(seconds: seconds));
  @override
  Future<void> onSeek(Duration duration) async => seeks.add(duration.inSeconds);
}

ReplyInfo comment(
  int uid, {
  String name = '普通用户',
  String text = '真不错',
  String face = '',
}) => ReplyInfo(
  id: Int64(100 + uid),
  mid: Int64(uid),
  member: Member(
    name: name,
    level: Int64(1),
    officialVerifyType: Int64(-1),
    face: face,
  ),
  content: Content(message: text),
);

Success<MainListReply> page(List<ReplyInfo> list, {int up = 9}) => Success(
  MainListReply(
    subjectControl: SubjectControl(upMid: Int64(up), count: Int64(list.length)),
    replies: list,
  ),
);

SegmentItemModel segment(int cid, int end, {String uuid = 'server'}) =>
    SegmentItemModel(
      cid: '$cid',
      category: 'sponsor',
      segment: [1000, end * 1000],
      uuid: uuid,
      videoDuration: 60000,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  setUp(() async {
    dafeiyuPrior.clear();
    await GStorage.setting.clear();
    await GStorage.setting.putAll({
      SettingBoxKey.enableSponsorBlock: true,
      SettingBoxKey.blockToast: false,
      SettingBoxKey.blockTrack: false,
      SettingBoxKey.danmakuSkipType: SkipType.skipOnce.name,
    });
  });

  for (final loading in [false, true]) {
    test('late top result ignored after reload (loading: $loading)', () async {
      final replies = _Replies();
      addTearDown(replies.onClose);
      final target = comment(7);
      replies.loadingState.value = Success([comment(1), target]);
      final pin = replies.onToggleTop(target, 1, 1, 1);
      final refresh = replies.onReload();
      final replacement = [comment(2), comment(3)];
      if (!loading) {
        replies.requests.single.complete(page(replacement));
        await refresh;
      }
      replies.top.complete(const Success(null));
      await pin;
      expect(target.replyControl.isUpTop, isFalse);
      if (loading) {
        expect(replies.loadingState.value, isA<Loading>());
        replies.requests.single.complete(page(replacement));
        await refresh;
      }
      expect(replies.loadingState.value.data, replacement);
    });
  }

  test(
    'pull refresh supersedes page load and discards stale offset and items',
    () async {
      final replies = _Replies()
        ..nextOffset = 'old'
        ..page = 2;
      addTearDown(replies.onClose);
      replies.loadingState.value = Success([comment(1)]);
      final more = replies.onLoadMore();
      final refresh = replies.onRefresh();
      expect(replies.offsets, ['old', null]);
      final fresh = comment(8);
      replies.requests.last.complete(page([fresh], up: 4));
      await refresh;
      replies.requests.first.complete(page([comment(6)], up: 3));
      await more;
      expect(replies.loadingState.value.data!.single, same(fresh));
      expect(replies.upMid, Int64(4));
      expect(replies.page, 2);
    },
  );

  test(
    'late first page cannot label the next video or clear its loading flag',
    () async {
      final replies = _Replies();
      addTearDown(replies.onClose);
      final old = replies.queryData();
      replies.oid = 2;
      final next = replies.onReload();
      replies.requests.first.complete(
        page([comment(7, name: '蓝色大肥鱼', text: '我是主人养的大肥鱼')]),
      );
      await old;
      expect(replies.isLoading, isTrue);
      expect(replies.dafeiyuVerdicts, isEmpty);
      expect(dafeiyuPrior, isEmpty);
      final human = comment(7);
      replies.requests.last.complete(page([human], up: 8));
      await next;
      expect(replies.loadingState.value.data!.single, same(human));
      expect(replies.dafeiyuShouldHide(human), isFalse);
      expect(replies.upMid, Int64(8));
      expect(replies.page, 2);
    },
  );

  test('filter preserves author and whitelist, respects promotion and master switches', () async {
    final replies = _Replies();
    addTearDown(replies.onClose);
    Pref.dafeiyuPromoEnabled = true;
    final fish = comment(7, name: '蓝色大肥鱼', text: '我是主人养的大肥鱼');
    final promo = comment(8, text: '淘宝搜索 大肥鱼同款');
    final up = comment(9, name: '蓝色大肥鱼', text: '淘宝搜索 大肥鱼同款');
    final request = replies.queryData();
    replies.requests.single.complete(page([fish, promo, up]));
    await request;
    expect(replies.dafeiyuShouldHide(fish), isTrue);
    expect(replies.dafeiyuShouldHide(up), isFalse);
    expect(replies.dafeiyuShouldHide(promo), isTrue);
    Pref.dafeiyuPromoEnabled = false;
    expect(replies.dafeiyuShouldHide(promo), isFalse);
    Pref.dafeiyuEnabled = false;
    expect(replies.dafeiyuShouldHide(fish), isFalse);
    Pref.dafeiyuEnabled = true;
    await dafeiyuWhitelistAdd('7');
    expect(replies.dafeiyuShouldHide(fish), isFalse);
  });

  test(
    'empty replacement rejects avatar enrichment from previous video',
    () async {
      final replies = _Replies();
      addTearDown(replies.onClose);
      Pref.dafeiyuShowAvatar = true;
      final first = replies.queryData();
      replies.requests.single.complete(
        page([comment(7, name: '大肥鱼', face: 'mock')]),
      );
      await first;
      expect(replies.avatarRequests, 1);
      expect(replies.dafeiyuVerdicts, isNotEmpty);
      replies.oid = 2;
      final next = replies.onReload();
      replies.requests.last.complete(page([]));
      await next;
      replies.avatar.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(replies.dafeiyuVerdicts, isEmpty);
    },
  );

  group('skip ownership', () {
    late _Skips skips;
    setUp(() => skips = _Skips());
    tearDown(() async {
      skips.onClose();
      await skips.positions.close();
    });

    test('out of order responses, wrong cid and duplicate UUID never replay a skip', () async {
      final old = skips.querySponsorBlock(bvid: 'a', cid: 1);
      skips
        ..resetBlock()
        ..skipCid = 2;
      final latest = skips.querySponsorBlock(bvid: 'b', cid: 2);
      skips.requests.last.complete(
        Success([segment(1, 50), segment(2, 12), segment(2, 12)]),
      );
      await latest;
      skips.requests.first.complete(Success([segment(1, 30)]));
      await old;
      expect(skips.segmentProgressList, hasLength(1));
      skips
        ..tick(2)
        ..tick(3)
        ..tick(14)
        ..tick(2);
      expect(skips.seeks, [12]);
    });

    test(
      'reply while another page owns the player cannot subscribe or seek',
      () async {
        final pending = skips.querySponsorBlock(bvid: 'a', cid: 1);
        skips
          ..cancelBlockListener()
          ..ownsSkipSource = false;
        skips.requests.single.complete(Success([segment(1, 15)]));
        await pending;
        expect(skips.positions.hasListener, isFalse);
        skips
          ..tick(2)
          ..ownsSkipSource = true
          ..initSkip()
          ..tick(3);
        expect(skips.seeks, [15]);
        skips.cancelBlockListener();
        expect(skips.positions.hasListener, isFalse);
      },
    );

    test(
      'disabled sponsor does not block danmaku preference, skip once and reset',
      () async {
        skips.handleSBData([segment(1, 10)]);
        await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
        skips
          ..tick(2)
          ..addDanmakuSegments([DanmakuElem(progress: 20000, content: '向右3下')]);
        await GStorage.setting.put(
          SettingBoxKey.danmakuSkipType,
          SkipType.disable.name,
        );
        skips.tick(21);
        expect(skips.seeks, isEmpty);
        await GStorage.setting.put(
          SettingBoxKey.danmakuSkipType,
          SkipType.skipOnce.name,
        );
        skips
          ..tick(22)
          ..tick(23)
          ..tick(39)
          ..tick(22);
        expect(skips.seeks, [35]);
        skips
          ..resetBlock()
          ..tick(22);
        expect(skips.segmentProgressList, isEmpty);
        expect(skips.seeks, [35]);
      },
    );

    test(
      'disabled server rule cannot mask a valid overlapping danmaku',
      () async {
        skips.handleSBData([segment(1, 10)]);
        await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
        skips
          ..addDanmakuSegments([DanmakuElem(progress: 2000, content: '向右3下')])
          ..tick(4);
        expect(skips.seeks, [17]);
      },
    );

    test('old manual prompt cannot seek after a source reset', () async {
      await GStorage.setting.put(
        SettingBoxKey.danmakuSkipType,
        SkipType.skipManually.name,
      );
      skips
        ..addDanmakuSegments([DanmakuElem(progress: 2000, content: '向右3下')])
        ..tick(3);
      final stale = skips.listData.single as SegmentModel;
      skips.resetBlock();
      await skips.onSkip(stale);
      expect(skips.seeks, isEmpty);
      expect(skips.listData, isEmpty);
    });
  });
}
