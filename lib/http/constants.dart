abstract final class HttpString {
  static const String baseUrl = 'https://www.bilibili.com';
  static const String apiBaseUrl = 'https://api.bilibili.com';
  static const String tUrl = 'https://api.vc.bilibili.com';
  static const String appBaseUrl = 'https://app.bilibili.com';
  static const String liveBaseUrl = 'https://api.live.bilibili.com';
  static const String liveTraceBaseUrl = 'https://live-trace.bilibili.com';
  static const String liveUrl = 'https://live.bilibili.com';
  static const String passBaseUrl = 'https://passport.bilibili.com';
  static const String messageBaseUrl = 'https://message.bilibili.com';
  static const String dynamicShareBaseUrl = 'https://t.bilibili.com';
  static const String opusBaseUrl = 'https://www.bilibili.com/opus';
  static const String spaceBaseUrl = 'https://space.bilibili.com';
  static const String accountBaseUrl = 'https://account.bilibili.com';
  static const String mallBaseUrl = 'https://mall.bilibili.com';

  /// SponsorBlock 空降数据默认节点：Re:BilibiliSponsorBlock 主节点（新加坡）
  ///
  /// 项目沿革：原版 BilibiliSponsorBlock（hanydd，节点 www.bsbsb.top）
  /// 于 2026-12 因合规通知停止维护、API 已下线；现由社区接续项目
  /// Re:BilibiliSponsorBlock（https://github.com/BilibiliSponsorBlock）
  /// 继续提供服务，API 协议与原版兼容。
  static const String sponsorBlockBaseUrl = 'https://bsb.prts.cc';

  /// Re:BilibiliSponsorBlock 备用节点（Cloudflare）
  static const String sponsorBlockBackupUrl = 'https://bsb.mugendaimewtype.com';

  /// 原版遗留节点（已停更，仅作历史参考）
  static const String sponsorBlockLegacyUrl = 'https://www.bsbsb.top';
}
