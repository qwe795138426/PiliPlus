import 'package:PiliPlus/pages/common/favorite_folder_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const folders = {1: '默认', 2: '音乐', 3: '课件', 4: ' '};
  final cases = [
    (<int>[], <int>[], '收藏夹未变更'),
    ([1], <int>[], '已收藏到「默认」'),
    ([2, 1], <int>[], '已收藏到「音乐」、「默认」'),
    (<int>[], [2], '已从「音乐」移除'),
    ([3], [1], '已收藏到「课件」；已从「默认」移除'),
    ([1, 2, 3], <int>[], '已收藏到「默认」、「音乐」等 3 个收藏夹'),
    ([4], <int>[], '已收藏到收藏夹 #4'),
    (<int>[], [9], '已从收藏夹 #9移除'),
  ];
  for (final (added, removed, expected) in cases) {
    test(expected, () {
      expect(
        favoriteFolderFeedback(folders, added: added, removed: removed),
        expected,
      );
    });
  }
  test('duplicate display titles across add/remove use stable IDs', () {
    expect(
      favoriteFolderFeedback({11: '同名', 81: '同名 '}, added: [81], removed: [11]),
      '已收藏到「同名」 #81；已从「同名」 #11移除',
    );
  });
  test('duplicate with unchanged folder is still distinguished', () {
    expect(
      favoriteFolderFeedback({11: '同名', 81: '同名'}, added: [81]),
      '已收藏到「同名」 #81',
    );
  });
  test('no name list (cached folder ID)', () {
    expect(favoriteFolderFeedback({}, added: [7]), '已收藏到收藏夹 #7');
  });
}
