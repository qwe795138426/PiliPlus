# 5681 视觉组件测试

使用项目锁定的 Flutter 3.50.3 / Dart 3.14.3 和既有缓存。无设备、模拟器、应用测试入口或网络服务。工作区操作示例：

```sh
source tmp/conductor-5681/env.sh
flutter test --no-pub --reporter expanded test/visual_5681/foundation_test.dart test/plugin/motion_test.dart
```

`registerVisualFixtures()` 每个测试文件调用一次：初始化内存 Hive（GStorage 所有盒子、Accounts、适配器），在用例之间清空、恢复测试字体偏好并重置 GetX；不要再次初始化 `late final` 盒子。`mockVisualChannel(channel, handler)` 注册仅在该用例生效的平台替身；系统剪贴板是内存字符串。媒体后端/登录/业务控制器请按各体验注入本地数据，不访问真实服务。

```dart
await pumpVisual(tester, home: myProductionWidget,
  size: const Size(320, 680), brightness: Brightness.dark,
  pureBlack: true, textScale: 1.8, reducedMotion: true);
// 测试交互，例如点击重试、打开真实弹层、改变选中项。
await saveVisual(tester, 'my-flow-oled');
```

`home` 是实际生产组件，而非复制页面绘制的海报。`pumpVisual` 使用与 Release 相同的 ThemeUtils、中文本地化、ColorScheme 和字体接口；可以提供 `seed`、`getPages`、`observers`、`builder`。系统辅助功能与窗口通过测试 binding 指定；指定字阶作用在路由层（包括弹层）。素材见 `../fixtures/README.md`。

`expectVisualLayout` 检查常规 Flutter 框架异常（RenderFlex 溢出也会失败），不屏蔽错误。`saveVisual` 等待待解码图像，固定推进 250ms 后以 1x 逻辑分辨率截取含 overlay 的整窗并写到 `tmp/visual-5681/<name>.png`。持续播放/加载场景先 pump 业务约定的确定帧，不要用无限制 `pumpAndSettle()` 等视频/进度动画。截图是可复查证据，不是用同次输出自动更新的像素基准；测试还需检查具体回调/内容/布局，不能用“有 PNG”代替回归断言。
