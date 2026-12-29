# 视觉测试的本地素材（不进入应用）

`support/visual_host.dart` 通过 `File` 加载这里的字形和图像，不走 Release 的资源清单、设备字体、系统相册或网络。常规测试只需要仓库中的成品；以下生成工具并非测试/构建依赖。

## 中文字体

- `SC-Fixture-Regular.otf`、`SC-Fixture-Bold.otf` 为 **Noto Sans CJK SC 2.004** 的简体中文子集，Copyright © 2014–2021 Adobe，SIL Open Font License 1.1。许可原文见本目录 `OFL-1.1.txt`（`6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2`）。测试注册别名 `PiliVisualSC`，并走生产字体偏好与主题构造；不使用 Ahem、系统苹方或网络字体。
- 来源：本机发行版 `noto-fonts-cjk 20240730-1`，`/usr/share/fonts/noto-cjk/NotoSansCJK-{Regular,Bold}.ttc`。均取 **face 2 (SC)**，不是默认的 JP face 0。本轮源字体摘要、face 名称、版权和许可元数据另记在本地验收证据 `tmp/conductor-5681/preflight/fonts/provenance.json`。
- 原始 TTC SHA-256：Regular `b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a`；Bold `faa5f3656a78b2e2d450d27fe8382c778bc2b6bb5ea29c986664a6a435056ceb`。
- 成品 OTF SHA-256：Regular `44213c4637d9c1206ba6c0dd73673bba26bdbd122061136a1f5acf941d60903d`；Bold `bac68d18f3dd1f90c49418e2bf7eef4a730ff95c5a782309552efe909b1ab03f`。
- `make_font_subset.py` 只读上述两份固定摘要 TTC，用本机 HarfBuzz 子集化，保留 GB2312、拉丁字母、常见标点的映射以及版权/许可。测试所用简体字可见，不宣称覆盖所有生僻字、扩展区、繁体或 Emoji。自定义图标与 Material 图标从**项目自己的**字体清单加载。要核对请用 `sha256sum`，无需重新生成字体。

## 本地封面与时间

四张 384×240 插画是为测试从零绘制的色块与线稿（山湖、拱廊、观测站、工坊），不是视频平台缩略图或用户头像。成品 `cover-0.png` … `cover-3.png`，可选 `make_covers.py` 记录绘图步骤。`visualImage(index)` 给生产 NetworkImgLayer 一个 `fixture.invalid` 地址；仅将实际缓存的文件来源替换成本地插画，保留尺寸解码、裁切、淡入与占位行为。未登记的 URL 导致测试失败。网络协议、真实账号和平台解码性能不在这些截图的保证范围内。

`visualTimestamp` / `visualDate` 指定 2020-05-12 12:00 UTC。构造模型请用固定秒数、固定统计与标题；不要用 `DateTime.now()` 生成“刚刚/昨天”之类截图断言。宿主不篡改业务层的系统时钟。
