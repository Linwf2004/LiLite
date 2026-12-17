# LiLite iOS 15 巨魔版（ios15 分支）

基于上游公开源码快照（提交 `753d9f7`）的完整适配，部署目标 **iOS 15.0**，
覆盖 iOS 15.2.1 / 15.4 等全部 iOS 15。许可为 PolyForm Noncommercial 1.0.0，
`LICENSE` 与 Required Notice 保留不变，本 fork 为非商业个人使用。

编译成功只代表「可交付真机测试」，不代表已在 iOS 15 真机验证。
安装、启动、播放、后台音频、画中画、DLNA、选图、分享等都需真机确认。

## 打包与权限

- CI 编译未签名 IPA 后打 TrollStore `.tipa`（Payload 结构，ldid 伪签）。
- 签名权限**只有** `com.apple.developer.networking.multicast`（DLNA/SSDP 发现，
  与上游 entitlements 一致）。
- **绝不带** `com.apple.private.skip-library-validation`（已实测 iOS 15 A12+
  带它启动闪退），也不带 get-task-allow / no-sandbox 等私有权限。
  CI 打包后打印签名权限并校验不含 skip-library-validation，
  同时校验 `MinimumOSVersion = 15.0` 与 arm64。
- App 全部静态链接，无内嵌 dylib/framework 需要额外签名。

## Firebase 遥测停用

ios15 分支停用 Firebase Analytics / Crashlytics：C 桥
`Sources/CFirebaseTelemetry/Telemetry.m` 改为空实现（保留调用点与 API），
CI 不再下载 Firebase SDK、不再嵌入 GoogleService-Info 与隐私包。
原因：不把本 fork 用户的使用/崩溃数据发给上游的 Firebase 项目，
同时省 CI 下载与包体积。App 功能不受影响；崩溃/卡顿诊断走已有的
App 内诊断日志（MetricKit + 设置里的「诊断日志」，可查看/复制/清空，
启动时写入一条启动记录：系统版本、build、部署目标，无账号数据）。

## 防注入/防篡改审计

公开源码快照中**未发现**越狱/注入/完整性/签名检查：无 dyld 镜像扫描、
LiveContainer 检测、Frida/ptrace/sysctl/csops、收据或描述文件校验，
也没有因环境问题启动退出的逻辑。巨魔 ldid 伪签不应触发 App 层检查。
注意：上游更新日志提到更新的 IPA 有防注入，公开源码快照可能落后于
最新 IPA，本分支基于公开快照。

## MediaKit 原生依赖

FFmpeg / dav1d / FreeType / FriBidi / HarfBuzz / libass / mpv / libplacebo
构建脚本的目标三元组与 platform_version 全部从 iOS 17.0 改为 **15.0**
（`build-decoder-libs.sh`、`build-dav1d.sh`、`build-subtitles.py`、
`build-mpv.py`），链接的系统框架（OpenGLES、QuartzCore、AVFoundation、
Security、CoreText、MediaToolbox、AudioToolbox、VideoToolbox、CoreVideo、
CoreMedia、CoreFoundation 及 iconv/c++/z/m）在 iOS 15 上均存在。
脚本缓存键包含三元组，改版后自动全量重编，不会误用 iOS 17 的库。

## iOS 15 降级清单（功能保留，表现降级）

兼容层在 `Sources/PiliNative/Settings/IOS15Compat*.swift`：
iOS 16/17+ 走系统原 API，iOS 15 走回退。逐项如下：

- **导航**：iOS 16+ `NavigationStack`；iOS 15 `NavigationView(.stack)`。
  程序化 `navigationDestination(item:/isPresented:)` 在 iOS 15 用隐藏
  `NavigationLink(isActive:)` 实现，弹出时清空绑定。Feed 的值链接
  （`NavigationLink(value:)`）iOS 15 改走经典 destination。
  自定义转场（NavigationMotion 的 swizzle）依赖 SwiftUI 内部实现，
  iOS 15 上行为需真机确认。
- **状态管理**：15 个 `@Observable` 类转 `ObservableObject` + `@Published`，
  持有者改 `@StateObject`/`@ObservedObject`。iOS 15 无逐属性观察，
  任一属性变化都会重绘观察者视图，可能比上游多一些重绘。
- **Sheet**：`presentationDetents` / 拖拽指示条 / 背景色 / 紧凑适配
  iOS 15 无对应 API，sheet 全高显示、系统指示条。
- **工具栏**：背景可见性/配色 iOS 15 无效（系统栏外观）；
  标题模式 `inlineLarge` 映射为 `inline`；底部栏（bottomBar）条目
  移到导航栏 primaryAction，保证可达；tab 栏显隐走 UIKit 探针。
- **滚动**：scrollContentBackground / 键盘收起模式 / 指示条 / 裁剪 /
  回弹行为 iOS 15 用 UIScrollView 探针近似；`defaultScrollAnchor`
  无效（从顶部开始）；`scrollTargetLayout` 无效；分页
  `scrollTargetBehavior(.paging)` 用 `isPagingEnabled` 近似；
  `containerRelativeFrame` 用 max 尺寸/GeometryReader 近似；
  `safeAreaPadding` 用普通 padding 近似；`listSectionSpacing` 无效；
  `menuOrder` 无效。
- **符号动画/过渡**：`symbolEffect`（含 drawOn）在 iOS 15 为静态符号；
  `contentTransition` 符号替换/数字过渡 iOS 15 无动画直接切换；
  `sensoryFeedback` 用 `UISelectionFeedbackGenerator` 近似。
  动画预设 smooth/snappy/bouncy iOS 15 用 spring 近似。
- **ViewThatFits**：iOS 15 固定显示最后一个（最紧凑）备选布局，
  宽松布局永不选用。影响：话题时间线操作区恒为竖排、回复富文本恒显示
  展开入口、回复作者条隐藏版、剧场紧凑工具行、弹幕提示仅图标等。
  功能均可达，只是形态更紧凑。
- **PhotosPicker**：全版本统一走 `PHPickerViewController`（iOS 14+），
  选中图片数据预先载入内存（`loadTransferable(Data)` 同步返回）。
  大图/多选时内存占用高于系统 PhotosPicker 的惰性加载。
- **ShareLink**：全版本统一走 UIKit `UIActivityViewController`，
  subject/message 从 `Text` 尽力提取纯文本；无系统 ShareLink 的
  transferable 预览行为。
- **ContentUnavailableView / LabeledContent**：iOS 15 自绘堆叠/HStack
  回退，视觉接近但非系统组件。
- **ImageRenderer**：iOS 15 用 UIHostingController + 图层渲染快照
  （分享海报、SuperChat 卡片），字体/缩放细节可能与系统渲染略有差异。
- **Layout 协议**（iOS 16+）：界面缩放 iOS 15 用 GeometryReader
  逆缩放 frame + transform 近似，重排不如 Layout 精确；
  WrappingActions 流式布局 iOS 15 用偏好测量 + 偏移实现
  （多一轮布局）；ViewportAspect iOS 15 用 aspectRatio/frame 近似。
  AnyLayout 改为显式 HStack/VStack 分支，行为一致。
- **Foundation**：`Duration` / `ContinuousClock` / `Task.sleep(for:)`
  在模块内影子实现（基于 systemUptime）；Swift Regex 字面量改
  NSRegularExpression；坐标空间 `.named` 改旧拼写，
  `frame(in: .scrollView)` 改全局 frame 差分；多行 TextField
  （axis: .vertical）iOS 15 用 TextEditor + 占位覆盖；
  `lineLimit(范围)` iOS 15 只取上限；`formStyle(.grouped)`
  iOS 15 用 insetGrouped 列表；`contentShape(.rect)` 改 Rectangle。
- **onChange(old,new)**：同名重载垫片，基于 iOS 15 单参 onChange
  + 状态记录实现，initial 语义保留。
- **UnevenRoundedRectangle**：影子 Shape，iOS 15 手写四角圆弧 Path。
- **scrollPosition**：iOS 15 无程序化滚动位置绑定，垫片为 no-op，
  分页吸附靠探针，绑定不随滚动更新（季/集 strip、RetainedDeck、
  创作者空间分页的当前项高亮可能不跟随）。
- **lineLimit(reservesSpace)**：iOS 15 只保留行数上限，不预留高度。
- **捏合缩放**：MagnifyGesture 改 MagnificationGesture，锚点固定中心
  （播放器画面缩放、头像裁剪），全版本一致。
- **硬件键盘**：onKeyPress 为 iOS 17 API，iOS 15 播放器键盘快捷键
  不可用，其余修饰器行为保留。
- **全屏旋转**：requestGeometryUpdate/setNeedsUpdateOfSupported
  InterfaceOrientations iOS 15 改 attemptRotationToDeviceOrientation
  + 方向 mask，无失败回调，旋转手感需真机确认。
- **文本交互**：UITextItem 主动作 iOS 15 改旧 shouldInteractWith
  （链接打开、表情预览保留）；长按菜单（表情菜单、选区打开/搜索/
  加入过滤）iOS 15 无等价物，降级为系统默认菜单。
- **其他**：OSAllocatedUnfairLock 改 NSLock；UIHostingController
  sizingOptions/safeAreaRegions iOS 15 跳过（分页安全区需真机看）；
  UIViewRepresentable.sizeThatFits iOS 15 不被调用，靠 intrinsic
  尺寸；focusEffectDisabled iOS 15 no-op。

## 未验证项

- iOS 15.2.1 / 15.4 真机：巨魔安装、启动、登录、首页/搜索/动态加载。
- mpv/AVPlayer 播放、弹幕、后台音频、锁屏控制、画中画、投屏/DLNA
  （multicast 权限在巨魔伪签下是否生效）。
- 导航栈程序化跳转、sheet 全高形态、tab 栏显隐、自定义转场。
- 选图（PHPicker）、分享面板、下载/离线、界面缩放。
- SwiftProtobuf / ZIPFoundation 等子包依赖在 iOS 15 部署目标下的解析
  以 CI 结果为准。

## CI 第 4 轮补充降级（2026-12-17）

- `AVPlayer.defaultRate`（iOS 16）改走 `piliDefaultRate`：iOS 15 把请求倍速
  存在播放器关联对象上，读写一致；系统播放器倍速菜单（`vc.speeds`，
  iOS 16）iOS 15 不提供，App 内倍速照常。
- 代理：URLSession 流量 iOS 15 用 `connectionProxyDictionary` 照常走
  接口代理；HTTP/1.1 直连通道的 `ProxyConfiguration` 是 iOS 17 API，
  iOS 15 该通道直连（不走系统/接口代理）。
- `fontWeight` / `italic` 修饰符（iOS 16）iOS 15 保持继承字重/正体；
  圆形按钮边框（iOS 17）iOS 15 用胶囊形；菜单按钮样式、持久系统
  覆盖层、列表分隔线前导对齐 iOS 15 用系统默认。
- 带位置的点按手势（iOS 16）iOS 15 用零距离拖拽取位置、双击手动
  计时；与平移手势同时识别，拖动超过 12pt 不算点按。
- 关键帧弹出动画（iOS 17）iOS 15 用缩放 + 弹簧回弹近似。
- 长按菜单预览卡（iOS 16）iOS 15 只出菜单不出预览。
