# 天眼 · TianYan（iOS）

屏幕像素运动识别 + 射线/方框标记 + 悬浮控制。原生 Swift 工程，可在 Xcode 直接编译。
作者：**by可乐**

- Bundle ID：`com.cola.tianyan`
- 扩展 ID：`com.cola.tianyan.broadcast`
- App Group：`group.com.cola.tianyan`
- 最低系统：iOS 16.0
- 技术栈：Swift 5 + UIKit/SwiftUI + CoreGraphics + ReplayKit + AVKit

---

## 一、目录结构

```
天眼iOS/
├── project.yml                     # XcodeGen 工程描述
├── README.md
├── .github/workflows/ios-build.yml # 可选 CI 编译
├── Shared/                         # 主 App 与扩展共用
│   ├── DetectionEngine.swift       # 帧差 + 8×8 块聚类 + 目标矩形
│   ├── SharedFrameStore.swift      # App Group mmap 共享检测结果
│   └── ColorSettings.swift         # 射线/方框颜色、显示开关（跨进程）
├── TianYan/                        # 主 App
│   ├── Info.plist
│   ├── TianYan.entitlements
│   ├── TianYanApp.swift            # @main，开场 → 主界面
│   ├── AppDelegate.swift           # 方向锁 / 状态栏 / 越狱挂载点
│   ├── AppState.swift              # 状态中枢：模式、颜色、轮询、启停
│   ├── ContentView.swift           # 根容器 + 广播选择器 + PiP 承载视图
│   ├── MainView.swift              # 主界面 + 颜色设置面板
│   ├── Theme.swift                 # 纯黑/冷灰视觉常量
│   ├── IntroView.swift             # 开场动画（哥特字 / 竖瞳 / 扫描光刃）
│   ├── RadarRenderer.swift         # 480×270 雷达帧渲染 + CMSampleBuffer
│   ├── PIPRadarController.swift    # AVPictureInPictureController 控制
│   └── Overlay/                    # 越狱 / TrollStore 全屏悬浮层
│       ├── OverlayWindow.swift     # 全屏透明 UIWindow（触摸透传）
│       ├── FloatingBall.swift      # 悬浮球（暗红竖瞳、边缘吸附）
│       ├── ControlPanel.swift      # 控制面板（开关 / 6 预设色 / 自定义 HEX）
│       ├── OverlayCanvasView.swift # 全屏 Canvas 绘制
│       ├── OverlayCoordinator.swift# 总装 + 三种帧源 + OverlayLauncher
│       └── OverlayLoader.m         # dylib 注入 constructor
└── Broadcast/
    ├── Info.plist
    ├── TianYanBroadcast.entitlements
    └── SampleHandler.swift         # RPBroadcastSampleHandler
```

---

## 二、编译

### 1. 生成工程

```bash
brew install xcodegen
cd 天眼iOS
xcodegen generate
open TianYan.xcodeproj
```

### 2. 签名与 App Group

1. Xcode → TianYan target → Signing & Capabilities，选自己的 Team；
2. 加 **App Groups**，勾选或新建 `group.com.cola.tianyan`；
3. **TianYanBroadcast** target 也要加同一个 App Group；
4. 若你的开发者账号没有该 Group，改成自己的（同时改 `Shared/ColorSettings.swift` 里的
   `appGroupID` 和两份 entitlements，三处必须完全一致）。

### 3. 运行

真机运行（模拟器不支持 ReplayKit 广播 + 画中画组合）。

---

## 三、两种运行模式

### A. 免越狱模式（默认，任何签名都能跑）

```
ReplayKit 广播扩展取流 → DetectionEngine 检测 → App Group mmap
        → 主 App 读共享内存 → RadarRenderer 出帧 → PiP 小窗显示
```

1. 主界面点「启动天眼」；
2. 在出现的录屏面板里选「天眼」→ 开始直播；
3. App 退到后台，画中画小窗自动浮现，悬浮在其他 App 之上；
4. 目标数量、方框、射线都在 PiP 窗口内实时刷新。

**能力边界**：PiP 窗口只能显示一块 16:9 画面，标记画在这块画面里，
不能直接覆盖在别的 App 全屏画面上。这是系统限制，不是实现取舍。

### B. 越狱 / TrollStore 模式（需要编译宏 + 注入环境）

```
注入 dylib → 全屏透明 UIWindow（层级 1_000_001）→ 悬浮球 + 控制面板 + 全屏 Canvas
```

开启方式（二选一）：

- **App 形态 + TrollStore 安装**：Build Settings 里给
  `SWIFT_ACTIVE_COMPILATION_CONDITIONS` 追加 `JAILBREAK_OVERLAY`，
  `OTHER_CFLAGS` 追加 `-DJAILBREAK_OVERLAY`（也给 ObjC 用），重新编译后 TrollStore 安装；
- **dylib 注入**：打开 `project.yml` 末尾被注释的 `TianYanOverlay` target，
  生成后把 dylib 注入 SpringBoard 或目标 App（TrollStore / 越狱注入通道）。

注入后 `OverlayLoader.m` 的 constructor 会在进程启动时调 `+[TianYanOverlayLauncher bootstrap]`，
挂出悬浮球；点球展开面板，面板右上角「—」收回。

**触摸透传**：`OverlayWindow.hitTest` 只放行悬浮球与面板，其余点一律返回 `nil`，
所有手势直达下层 App，不会出现"点了没反应"的遮挡。

**线宽克制**：方框 1.1pt + 角标 1.8pt，射线 0.9pt，无发光、无跑马灯。

### 取流通道（越狱层）

| 帧源 | 说明 | 默认 |
|---|---|---|
| `SharedStoreFrameSource` | 读 Broadcast 扩展写进 App Group 的结果，最稳 | ✅ |
| `InProcessCaptureSource` | 注入到目标 App 内部直接 `RPScreenRecorder` 取流 | 可切换 |
| `IOSurfaceCaptureSource` | 游戏屏蔽录屏时从渲染层 IOSurface 抓帧，仅留接口 | 需接入 |

`IOSurfaceCaptureSource.frameProvider` 是接入点：注入后在渲染层拿到 IOSurface，
用 `CVPixelBufferCreateWithIOSurface` 包成 `CVPixelBuffer` 赋值给它即可，
引擎按 60fps 轮询。代码里不含任何私有符号。

切换方式：`OverlayCoordinator.shared.replaceFrameSource(...)`。

---

## 四、检测引擎参数

`Shared/DetectionEngine.swift`：

| 参数 | 默认 | 含义 |
|---|---|---|
| `pixelThreshold` | 28 | 单像素帧差阈值，越大越迟钝 |
| `blockPixelThreshold` | 10 | 8×8 块内变化像素数达到多少算"活跃" |
| `minBlocksPerTarget` | 2 | 目标最小块数，过滤噪点 |
| `maxTargets` | 8 | 输出上限 |
| `mergeGapBlocks` | 1 | 相邻连通域合并的允许空隙 |

处理链路：`CVPixelBuffer → 192×108 灰度（BGRA 直采 / YUV 取 Y 平面 / 其它格式 CoreImage 兜底）
→ 帧差二值化 → 24×14 分块统计 → 8 邻域连通域 → 间隙合并 → 按块数排序`。

输出为归一化坐标（左上原点 0…1），与分辨率无关；
单帧耗时约 2–3ms（A 系芯片），扩展进程内存占用 < 5MB。

---

## 五、颜色与设置

- 射线、方框各 6 个预设色：血红 `#FF2D2D`、冷灰 `#E6E0D4`、荧光 `#39FF14`、
  电蓝 `#00C2FF`、琥珀 `#FFC400`、品红 `#FF3BD4`；
- 自定义输入支持 `#RRGGBB` / `RRGGBB` / `#RGB` / `#AARRGGBB`；
- 颜色、开关全部落在 App Group `UserDefaults`，主 App、扩展、悬浮层三方实时同步。

---

## 六、常见问题

**PiP 起不来**
- 确认 设置 → 通用 → 画中画 → 「自动开启画中画」已打开；
- 确认 App 的 `UIBackgroundModes` 含 `audio`（本工程已配置），且音频会话未被其它 App 独占；
- 系统需要先看到 `AVSampleBufferDisplayLayer` 里有画面，控制器已内置 0.5s × 20 次重试。

**主界面目标数一直是 0**
- 广播没起来：重进主界面，用录屏面板重新选「天眼」；
- App Group 不一致：两份 entitlements + `ColorSettings.appGroupID` 必须三处相同。

**悬浮层不出现**
- 没开 `JAILBREAK_OVERLAY` 宏；
- 注入进程没有 `UIWindowScene`（例如某些守护进程），`OverlayCoordinator` 会直接返回失败并打日志。

**颜色面板输入框点了不弹键盘**
- 悬浮层是透明窗口，`ControlPanel` 会在开始编辑时主动 `makeKey()`；若目标 App 强占键盘，
  点「应用」按钮提交 HEX 同样生效。

---

## 七、使用须知

- 工程只使用公开能力：ReplayKit 广播、画中画、App Group、UIKit 窗口层级；
- 不包含任何 0-day、越权或私有 API 调用；
- 请仅在自己拥有或被授权调试的设备与账号上使用，自行承担所在平台规则与法律风险。

---

by可乐
