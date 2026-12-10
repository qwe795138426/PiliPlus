import 'package:PiliPlus/utils/danmaku_time_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseTime（绝对时间，对齐插件 danmakusUtils.ts）', () {
    test('分:秒', () {
      expect(parseTime('前方高能 03:24 注意躲避'), 204);
      expect(parseTime('03:24'), 204);
      expect(parseTime('3:24'), 204);
    });

    test('时:分:秒', () {
      expect(parseTime('1:23:45'), 5025);
      expect(parseTime('1小时2分3秒'), 3723);
      expect(parseTime('1h2m3s'), 3723);
    });

    test('纯秒', () {
      expect(parseTime('45秒'), 45);
      expect(parseTime('45s'), 45);
    });

    test('「整」须跟在分钟/小时后', () {
      expect(parseTime('3分整'), 180);
      expect(parseTime('整'), isNull);
    });

    test('「12:」无秒位时无效（对齐原版），「12:0」按分钟理解', () {
      expect(parseTime('12:'), isNull);
      expect(parseTime('12:0'), 720);
    });

    test('无时间', () {
      expect(parseTime('前方高能预警'), isNull);
      expect(parseTime('三连了'), isNull);
      expect(parseTime(''), isNull);
    });
  });

  group('parseChineseNumber（与原版一致，无百位规则）', () {
    test('样例', () {
      expect(parseChineseNumber('一'), '1');
      expect(parseChineseNumber('十二'), '12');
      expect(parseChineseNumber('二十'), '20');
      expect(parseChineseNumber('二十一'), '21');
      expect(parseChineseNumber('一百'), '');
    });

    test('「两」', () {
      expect(parseChineseNumber('两'), '2');
    });
  });

  group('parseTargetTimeFromDanmaku', () {
    test('中文数字时间', () {
      expect(parseTargetTimeFromDanmaku('前方高能十二分三十四秒', 0), 754);
      expect(parseTargetTimeFromDanmaku('高能两分整', 0), 120);
      expect(parseTargetTimeFromDanmaku('三分钟整', 0), 180);
    });

    test('偏移量（「向右x下」= 当前时间 + x*5 秒）', () {
      expect(parseTargetTimeFromDanmaku('向右2下', 100), 110);
      expect(parseTargetTimeFromDanmaku('右滑4次', 60), 80);
      expect(parseTargetTimeFromDanmaku('👉3', 200), 215);
      expect(parseTargetTimeFromDanmaku('3下', 100), 115);
      // JS truthy 语义：偏移 0 为 falsy，视为解析失败（对拍原版确认）
      expect(parseTargetTimeFromDanmaku('向右0下', 100), isNull);
      expect(parseTargetTimeFromDanmaku('👉0', 100), isNull);
      expect(parseTargetTimeFromDanmaku('右0', 100), isNull);
    });

    test('与原版 JS 引擎对拍样例（60 例中的其余代表性边界）', () {
      // 以下期望值均由原版 danmakusUtils.ts 在 node 下实测得出
      expect(parseTargetTimeFromDanmaku('6；30', 100), 390);
      expect(parseTargetTimeFromDanmaku('11：60', 100), 720);
      expect(parseTargetTimeFromDanmaku('120秒', 100), 0);
      expect(parseTargetTimeFromDanmaku('99:59', 100), 5999);
      expect(parseTargetTimeFromDanmaku('跳到2:15:30', 100), 8130);
      expect(parseTargetTimeFromDanmaku('两小时十三分五十六秒', 100), 8036);
      expect(parseTargetTimeFromDanmaku('拾贰', 100), isNull);
      expect(parseTargetTimeFromDanmaku('零分零秒', 100), 0);
      expect(parseTargetTimeFromDanmaku('88:88:88', 100), 322168);
      expect(parseTargetTimeFromDanmaku('时间2:15:30.5', 100), 8130);
    });

    test('过大的偏移量不会抛异常或发生整数溢出', () {
      expect(parseOffsetTime('右999999999999999999999下'), isNull);
      expect(parseOffsetTime('右9223372036854775807下'), isNull);
    });

    test('无法解析', () {
      expect(parseTargetTimeFromDanmaku('哈哈哈哈', 10), isNull);
      expect(parseTargetTimeFromDanmaku('一百二十秒', 0), isNull);
    });
  });
}
