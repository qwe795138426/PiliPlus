// 大肥鱼识别设置页：评论 AI 机器人过滤的开关、阈值、白名单管理。
// 识别引擎移植自 liyupi/dafeiyu-cleaner（MIT License）。

import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';

class DafeiyuFilterPage extends StatefulWidget {
  const DafeiyuFilterPage({super.key});

  @override
  State<DafeiyuFilterPage> createState() => _DafeiyuFilterPageState();
}

class _DafeiyuFilterPageState extends State<DafeiyuFilterPage> {
  final Box setting = GStorage.setting;
  late bool _enabled = Pref.dafeiyuEnabled;
  late bool _showAvatar = Pref.dafeiyuShowAvatar;
  late bool _showPlaceholder = Pref.dafeiyuShowPlaceholder;
  late double _threshold = Pref.dafeiyuThreshold;
  late bool _promoEnabled = Pref.dafeiyuPromoEnabled;
  late int _promoMinMatches = Pref.dafeiyuPromoMinMatches;
  late List<String> _whitelist = dafeiyuWhitelist();
  final _uidController = TextEditingController();

  @override
  void dispose() {
    _uidController.dispose();
    super.dispose();
  }

  Widget _switchTile({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => ListTile(
    dense: true,
    onTap: () => onChanged(!value),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: Transform.scale(
      alignment: Alignment.centerRight,
      scale: 0.8,
      child: Switch(
        value: value,
        onChanged: onChanged,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final titleStyle = Theme.of(context).textTheme.titleSmall!;
    return Scaffold(
      appBar: AppBar(title: const Text('大肥鱼识别')),
      body: ListView(
        children: [
          const SizedBox(height: 8),
          _switchTile(
            title: '启用识别',
            subtitle: '离线规则 + 打分，命中阈值后隐藏该评论（可点击展开）',
            value: _enabled,
            onChanged: (v) {
              setState(() => _enabled = v);
              Pref.dafeiyuEnabled = v;
            },
          ),
          _switchTile(
            title: '显示已隐藏占位行',
            subtitle: '关闭后隐藏的评论完全不可见',
            value: _showPlaceholder,
            onChanged: (v) {
              setState(() => _showPlaceholder = v);
              Pref.dafeiyuShowPlaceholder = v;
            },
          ),
          _switchTile(
            title: '头像蓝色辅助判定',
            subtitle: '对临界样本额外拉取头像分析「鲸鱼蓝」占比（联网，默认关闭）',
            value: _showAvatar,
            onChanged: (v) {
              setState(() => _showAvatar = v);
              Pref.dafeiyuShowAvatar = v;
            },
          ),
          ListTile(
            dense: true,
            title: Text('判定阈值：${_threshold.round()} 分'),
            subtitle: Slider(
              value: _threshold,
              min: 40,
              max: 80,
              divisions: 8,
              label: '${_threshold.round()}',
              onChanged: (v) {
                setState(() => _threshold = v);
                Pref.dafeiyuThreshold = v;
              },
            ),
          ),
          const Divider(),
          _switchTile(
            title: '推广评论识别',
            subtitle:
                '来自 BilibiliSponsorBlock 插件的本地正则规则'
                '（购物节日、恰饭暗示、优惠券等 10 类），默认关闭',
            value: _promoEnabled,
            onChanged: (v) {
              setState(() => _promoEnabled = v);
              Pref.dafeiyuPromoEnabled = v;
            },
          ),
          if (_promoEnabled)
            ListTile(
              dense: true,
              title: Text('推广判定阈值：命中 $_promoMinMatches 个关键词'),
              subtitle: Slider(
                value: _promoMinMatches.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                label: '$_promoMinMatches',
                onChanged: (v) {
                  setState(() => _promoMinMatches = v.round());
                  Pref.dafeiyuPromoMinMatches = v.round();
                },
              ),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('白名单（UID）', style: titleStyle),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _uidController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '输入被误判用户的 UID',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final uid = _uidController.text.trim();
                    if ((int.tryParse(uid) ?? 0) <= 0) return;
                    await dafeiyuWhitelistAdd(int.parse(uid).toString());
                    if (!mounted) return;
                    _uidController.clear();
                    setState(() => _whitelist = dafeiyuWhitelist());
                  },
                  child: const Text('添加'),
                ),
              ],
            ),
          ),
          if (_whitelist.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _whitelist
                    .map(
                      (uid) => InputChip(
                        label: Text(uid),
                        onDeleted: () async {
                          await dafeiyuWhitelistRemove(uid);
                          if (!mounted) return;
                          setState(() => _whitelist = dafeiyuWhitelist());
                        },
                      ),
                    )
                    .toList(),
              ),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '说明\n\n'
              '· 识别引擎移植自 liyupi/dafeiyu-cleaner（MIT License）的离线规则：'
              '昵称、正文、等级、认证、大会员等特征打分，输出概率而非结论；\n'
              '· 全部判定在本机完成，隐藏仅影响本地展示，不会举报或拉黑任何账号；\n'
              '· UP 主与白名单用户豁免；对同账号在其他视频的判定会累计「前科」加权（会话内）；\n'
              '· 「推广评论识别」正则规则移植自 BilibiliSponsorBlock/plugin（GPL-3.0）的 '
              'sponsorRegex 规则集，仅本地匹配、不请求任何外部服务；\n'
              '· 楼中楼独立页暂不参与识别；评论接口不含签名，签名类规则暂不生效。',
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
