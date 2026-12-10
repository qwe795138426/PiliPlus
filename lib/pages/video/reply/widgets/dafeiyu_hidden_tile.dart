// 被大肥鱼识别隐藏的评论占位行：显示评分与主因，点击可临时展开原评论。

import 'package:flutter/material.dart';

class DafeiyuHiddenTile extends StatefulWidget {
  final Widget realChild;
  final double? score;
  final String? reason;

  /// 'fish'（默认，大肥鱼）或 'promo'（推广关键词）
  final String kind;
  const DafeiyuHiddenTile({
    super.key,
    required this.realChild,
    this.score,
    this.reason,
    this.kind = 'fish',
  });

  @override
  State<DafeiyuHiddenTile> createState() => _DafeiyuHiddenTileState();
}

class _DafeiyuHiddenTileState extends State<DafeiyuHiddenTile> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    if (_revealed) {
      return widget.realChild;
    }
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => setState(() => _revealed = true),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(
              widget.kind == 'promo'
                  ? Icons.campaign_outlined
                  : Icons.smart_toy_outlined,
              size: 16,
              color: colorScheme.outline,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.kind == 'promo'
                    ? '已隐藏疑似推广评论'
                          '${widget.reason != null ? '（${widget.reason}）' : ''}，点击显示'
                    : '已隐藏疑似 AI 机器人评论（大肥鱼 ${widget.score?.round() ?? '-'} 分'
                          '${widget.reason != null ? ' · ${widget.reason}' : ''}），点击显示',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.outline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
