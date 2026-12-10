/// 弹幕时间点解析。
///
/// 移植自 Re:BilibiliSponsorBlock（BiliFlashDrop）插件的
/// `src/utils/danmakusUtils.ts`（GPL-3.0），逐行为对齐：
/// - 先将中文数字（一/两/十二…）替换为阿拉伯数字；
/// - 解析绝对时间（`1:23`、`1小时2分3秒`、`45秒`、`3分整`、`12:` 等）；
/// - 否则解析相对偏移（`向右2下`、`👉3` 等 = 当前时间 + x*5 秒）。
///
/// 与原版一致：`百/千/万` 参与中文数字匹配但无换算规则，含这些字
/// （如「一百」）的串会整体解析失败返回空串。
library;

/// 插件默认的偏移正则（config.ts: danmakuOffsetMatchingRegexPattern）
const String kDanmakuOffsetMatchingRegexPattern =
    r'(?:^|(右|右滑|按|右下|右向|右方向|→|⇒|⇢|⇨|⮕|🡆|🠺|🠾|🢒|👉))(\d+)(下|次)?';

final RegExp _chineseNumberRegex = RegExp(
  r'[零一二三四五六七八九两壹贰叁肆伍陆柒捌玖十百千万]+',
);

/// 快速预筛：不含阿拉伯数字且不含中文数字的文本不可能解析出时间
/// （时间正则至少需要一个数字位；偏移正则需要 `\d+`），直接返回 null。
final RegExp _timeTokenRegex = RegExp(
  r'[0-9零一二三四五六七八九两壹贰叁肆伍陆柒捌玖十百千万]',
);

/// 时间正则（对齐插件 parseTime；提升到顶层避免每次调用重新编译）
final RegExp _danmakuTimeMatchingRegex = RegExp(
  r'(?:(\d{1,2})\s*(?:(小时|h|H)|(:|：|；|;|\.|-|—))\s*)?'
  r'(?:(\d{1,2})\s*(分钟|分|:|：|；|;|\.|-|—|m|M)\s*)?'
  r'(?:(\d{1,2}|整)\s*(秒|s|S)?)',
);

/// 偏移正则（对齐插件 parseOffsetTime）
final RegExp _danmakuOffsetRegex = RegExp(kDanmakuOffsetMatchingRegexPattern);

/// 解析弹幕文本中的目标时间（秒）。
///
/// [currentTimeSec] 为弹幕出现的时间（秒），仅用于相对偏移。
/// 无法解析时返回 null。
num? parseTargetTimeFromDanmaku(String text, num currentTimeSec) {
  if (!_timeTokenRegex.hasMatch(text)) return null;

  text = text.replaceAllMapped(
    _chineseNumberRegex,
    (match) => parseChineseNumber(match[0]!),
  );

  final directParsedTime = parseTime(text);
  if (directParsedTime != null) {
    return directParsedTime;
  } else {
    final offsetParsedTime = parseOffsetTime(text);
    // 对齐 JS truthy 语义：0 为 falsy（「向右0下」偏移为零，无跳转意义）
    if (offsetParsedTime != null && offsetParsedTime > 0) {
      return offsetParsedTime + currentTimeSec;
    }
  }
  return null;
}

/// 解析时间字符串为总秒数，无效返回 null。
///
/// 仅当「秒」位存在，且带后缀（秒/s/S）或分钟/小时位存在时才有效；
/// 「整」须跟在分钟/小时之后（如「3分整」）。
int? parseTime(String text) {
  for (final match in _danmakuTimeMatchingRegex.allMatches(text)) {
    final hours = match.group(1);
    final hourSpecificSuffix = match.group(2);
    final minutes = match.group(4);
    final minuteSuffix = match.group(5);
    final seconds = match.group(6);
    final secondSuffix = match.group(7);

    if (seconds != null &&
        (secondSuffix != null || minutes != null || hours != null)) {
      int hoursNum = hours != null ? int.parse(hours) : 0;
      int minutesNum = minutes != null ? int.parse(minutes) : 0;
      final secondsNum = seconds == '整' ? 0 : int.parse(seconds);

      // 「12:」这类只有小时位与分隔符的：按分钟理解
      if (hours != null &&
          hourSpecificSuffix == null &&
          minutes == null &&
          minuteSuffix == null) {
        minutesNum = hoursNum;
        hoursNum = 0;
      }

      return hoursNum * 3600 + minutesNum * 60 + secondsNum;
    }
  }

  return null;
}

/// 解析弹幕文本中的相对偏移（秒）。
///
/// 「向右x下」等价于 x*5 秒。
int? parseOffsetTime(String text) {
  for (final match in _danmakuOffsetRegex.allMatches(text)) {
    final direction = match.group(1);
    final offset = match.group(2);
    final suffix = match.group(3);

    if (offset != null &&
        offset.isNotEmpty &&
        (direction != null || suffix != null)) {
      final count = int.tryParse(offset);
      if (count == null || count < 0 || count > 0x7FFFFFFFFFFFFFFF ~/ 5) {
        return null;
      }
      return count * 5;
    }
  }

  return null;
}

/// 将中文数字字符串转换为阿拉伯数字字符串。
///
/// ```text
/// parseChineseNumber("一")     // "1"
/// parseChineseNumber("十二")   // "12"
/// parseChineseNumber("二十")   // "20"
/// parseChineseNumber("二十一") // "21"
/// parseChineseNumber("一百")   // ""（无百位规则，与原版一致）
/// ```
String parseChineseNumber(String inputText) {
  const Map<String, int> cnChrMap = {
    '零': 0,
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '两': 2,
    '壹': 1,
    '贰': 2,
    '叁': 3,
    '肆': 4,
    '伍': 5,
    '陆': 6,
    '柒': 7,
    '捌': 8,
    '玖': 9,
  };

  const Map<String, int> cnUnitMap = {
    '十': 10,
    '拾': 10,
  };

  int num = 0;
  int unit = 1;
  for (final chr in inputText.split('')) {
    if (cnChrMap.containsKey(chr)) {
      num += cnChrMap[chr]! * unit;
    } else if (cnUnitMap.containsKey(chr)) {
      unit = cnUnitMap[chr]!;
      if (num == 0 && unit == 10) {
        num = 1;
      }
      num = num * unit;
      unit = 1;
    } else {
      return '';
    }
  }

  return num.toString();
}
