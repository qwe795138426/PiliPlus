/// Uses only the IDs sent to the server; unchanged folders are never listed.
String favoriteFolderFeedback(
  Map<int, String> titles, {
  List<int> added = const [],
  List<int> removed = const [],
}) {
  final titleCounts = <String, int>{};
  for (final raw in titles.values) {
    final title = raw.trim();
    if (title.isEmpty) continue;
    titleCounts.update(title, (count) => count + 1, ifAbsent: () => 1);
  }

  String listNames(List<int> ids) {
    final names = ids
        .take(2)
        .map((id) {
          final title = titles[id]?.trim();
          if (title == null || title.isEmpty) return '收藏夹 #$id';
          return titleCounts[title]! > 1 ? '「$title」 #$id' : '「$title」';
        })
        .join('、');
    return ids.length > 2 ? '$names等 ${ids.length} 个收藏夹' : names;
  }

  final parts = [
    if (added.isNotEmpty) '已收藏到${listNames(added)}',
    if (removed.isNotEmpty) '已从${listNames(removed)}移除',
  ];
  return parts.isEmpty ? '收藏夹未变更' : parts.join('；');
}
