import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show NativePlayer;

class PlayerDiagnostics {
  const PlayerDiagnostics({
    required this.hwdec,
    required this.vo,
    required this.decoderDrops,
    required this.outputDrops,
    this.fps,
  });

  factory PlayerDiagnostics.read(String Function(String) read) {
    final hwdec = read('hwdec-current');
    return PlayerDiagnostics(
      hwdec: hwdec,
      vo: read('current-vo'),
      fps: double.tryParse(read('container-fps')),
      decoderDrops: int.tryParse(read('decoder-frame-drop-count')),
      outputDrops: int.tryParse(read('frame-drop-count')),
    );
  }

  final String hwdec;
  final String vo;
  final int? decoderDrops;
  final int? outputDrops;

  final double? fps;
  String get frameRate => fps != null && fps!.isFinite && fps! > 0
      ? '${fps!.toStringAsFixed(2)} fps'
      : '—';
  bool get hardware => hwdec.isNotEmpty && hwdec != 'no';
  String get decodeLabel => hwdec.isEmpty
      ? '解码未知'
      : hardware
      ? '硬件解码'
      : '软件解码';
  int get drops => (decoderDrops ?? 0) + (outputDrops ?? 0);
  bool get dropping => drops > 0;
  String get dropLabel => decoderDrops == null || outputDrops == null
      ? (dropping ? '≥$drops' : '—')
      : '$drops';
}

String _value(String raw) => raw.isEmpty ? '—' : raw;

class PlayerInfo {
  const PlayerInfo({
    required this.diagnostics,
    required this.resolution,
    required this.advanced,
  });

  factory PlayerInfo.fromNative(NativePlayer player) {
    final diagnostics = PlayerDiagnostics.read(player.getProperty);
    final state = player.state;
    final resolution = state.width > 0 && state.height > 0
        ? '${state.width} × ${state.height}'
        : '—';
    return PlayerInfo(
      diagnostics: diagnostics,
      resolution: resolution,
      advanced: [
        ('解码丢帧', diagnostics.decoderDrops?.toString() ?? '—'),
        ('输出丢帧', diagnostics.outputDrops?.toString() ?? '—'),
        ('视频输出', _value(diagnostics.vo)),
        ('VideoParams', state.videoParams.toString()),
        ('AudioParams', state.audioParams.toString()),
        ('AudioTrack', state.track.audio.toString()),
        ('VideoTrack', state.track.video.toString()),
        ('播放速度', state.rate.toString()),
        ('音量', _value(player.getProperty('volume'))),
      ],
    );
  }

  final PlayerDiagnostics diagnostics;
  final String resolution;
  final List<(String, String)> advanced;

  String summary(PowerStatus power, String display) => [
    '解码 ${diagnostics.decodeLabel} ${_value(diagnostics.hwdec)}',
    '分辨率 $resolution',
    '视频帧率 ${diagnostics.frameRate}',
    '屏幕刷新率 $display',
    '系统省电 ${power.saverLabel}',
    '系统热状态 ${power.thermalLabel}',
    '图片策略 ${power.policyLabel} · 预览 ${power.previewLimit} 张',
    for (final (label, value) in advanced) '$label $value',
  ].join('\n');
}

void showPlayerInfoDialog(BuildContext context, {required PlayerInfo info}) {
  final diagnostics = info.diagnostics;
  final refreshRate = View.of(context).display.refreshRate;
  final display = refreshRate.isFinite && refreshRate > 0
      ? '${refreshRate.round()} Hz'
      : '—';
  final advanced = info.advanced;

  showDialog<void>(
    context: context,
    builder: (context) {
      final colorScheme = ColorScheme.of(context);
      return AlertDialog(
        title: const Text('播放信息'),
        contentPadding: const EdgeInsets.only(top: 12),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: ValueListenableBuilder(
              valueListenable: AndroidImageCachePolicy.power,
              builder: (context, power, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Chip(
                          label: diagnostics.decodeLabel,
                          value: _value(diagnostics.hwdec),
                          tone: diagnostics.hardware
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                        _Chip(
                          label: '丢帧',
                          value: diagnostics.dropLabel,
                          tone: diagnostics.dropping
                              ? colorScheme.error
                              : colorScheme.onSurfaceVariant,
                        ),
                        _Chip(
                          label: '屏幕',
                          value: display,
                          tone: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  for (final (label, value) in [
                    ('视频规格', '${info.resolution} · ${diagnostics.frameRate}'),
                    ('系统省电', power.saverLabel),
                    ('系统热状态', power.thermalLabel),
                    (
                      '图片策略',
                      '${power.policyLabel} · 预览 ${power.previewLimit} 张',
                    ),
                  ])
                    ListTile(
                      dense: true,
                      title: Text(label),
                      subtitle: Text(
                        value,
                        style: label == '系统热状态' && power.hot
                            ? TextStyle(color: colorScheme.error)
                            : null,
                      ),
                      onTap: () => Utils.copyText('$label\n$value'),
                    ),
                  ExpansionTile(
                    title: const Text('技术参数'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 24),
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (label, value) in advanced)
                        ListTile(
                          dense: true,
                          title: Text(label),
                          subtitle: Text(value),
                          onTap: () => Utils.copyText('$label\n$value'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Utils.copyText(
              info.summary(AndroidImageCachePolicy.power.value, display),
            ),
            child: const Text('复制诊断'),
          ),
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: Text(
              '确定',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      );
    },
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.value, required this.tone});

  final String label;
  final String value;
  final Color tone;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: tone.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: TextStyle(color: tone),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        style: Theme.of(context).textTheme.labelMedium,
      ),
    ),
  );
}
