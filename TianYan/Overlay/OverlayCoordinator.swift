//
//  OverlayCoordinator.swift
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  悬浮层总装：建窗口、放 Canvas、放悬浮球、按需拉起控制面板、驱动帧源。
//
//  帧源三种，按可用性从高到低：
//  1. SharedStoreFrameSource —— 读 Broadcast 扩展写进 App Group 的检测结果（最稳，推荐）
//  2. InProcessCaptureSource —— 注入到目标 App 内在进程里直接跑 ReplayKit 取流
//  3. IOSurfaceCaptureSource —— 游戏屏蔽录屏时，从渲染层 IOSurface 抓帧（留接入点）
//
//  by可乐
//

#if JAILBREAK_OVERLAY

import UIKit
import ReplayKit
import CoreVideo

// MARK: - 帧源协议

protocol OverlayFrameSource: AnyObject {
    var name: String { get }
    func start(onUpdate: @escaping (TargetSnapshot) -> Void)
    func stop()
}

// MARK: 1. 共享内存帧源

final class SharedStoreFrameSource: OverlayFrameSource {

    let name = "APP GROUP SHARED MEMORY"

    private var timer: Timer?
    private var lastSequenceTime: TimeInterval = 0

    func start(onUpdate: @escaping (TargetSnapshot) -> Void) {
        stop()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let snapshot = SharedFrameStore.shared.read()
            guard !snapshot.isStale else { return }
            if snapshot.timestamp != self.lastSequenceTime {
                self.lastSequenceTime = snapshot.timestamp
                onUpdate(snapshot)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: 2. 进程内 ReplayKit 帧源

/// 注入到目标 App 进程时，可以在进程内部直接开录屏取流。
/// 注意：需要目标 App 具备屏幕录制授权；被系统或游戏拦截时会静默失败。
final class InProcessCaptureSource: OverlayFrameSource {

    let name = "IN-PROCESS REPLAYKIT"

    private let engine = DetectionEngine()
    private let queue = DispatchQueue(label: "com.cola.tianyan.overlay.capture", qos: .userInitiated)
    private var isRunning = false
    private var isBusy = false

    func start(onUpdate: @escaping (TargetSnapshot) -> Void) {
        guard !isRunning else { return }
        isRunning = true

        let recorder = RPScreenRecorder.shared()
        recorder.isMicrophoneEnabled = false

        recorder.startCapture { [weak self] sampleBuffer, type, error in
            guard let self = self, error == nil, type == .video else { return }
            guard CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            guard !self.isBusy else { return }
            self.isBusy = true

            self.queue.async {
                var targets: [DetectedTarget] = []
                if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                    targets = self.engine.process(pixelBuffer)
                }
                let snapshot = TargetSnapshot(
                    targets: targets.map { $0.rect },
                    timestamp: Date().timeIntervalSince1970,
                    mode: SharedRunMode.overlay,
                    isStale: false
                )
                SharedFrameStore.shared.write(targets: targets, mode: SharedRunMode.overlay)
                DispatchQueue.main.async { onUpdate(snapshot) }
                self.isBusy = false
            }
        } completionHandler: { error in
            if let error = error {
                NSLog("[天眼] 进程内录屏启动失败：%@", error.localizedDescription)
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        RPScreenRecorder.shared().stopCapture { _ in }
        engine.reset()
    }
}

// MARK: 3. IOSurface 帧缓冲帧源（接入点）

/// 游戏屏蔽 ReplayKit 时的兜底通道。
///
/// 接入位置说明（本类只留接口，不含任何私有符号）：
/// - 注入目标进程后，在它的渲染层（CAMetalLayer / EAGLContext 的 drawable，
///   或 UIWindow 的 layer 快照）拿到 IOSurface；
/// - 把 IOSurface 包成 CVPixelBuffer（CVPixelBufferCreateWithIOSurface），
///   赋给下面的 `frameProvider`；
/// - 引擎会以 60fps 轮询 `frameProvider`，拿到帧后照常跑差分。
///
/// 未接入时 `frameProvider` 为 nil，本类不产生任何输出。
final class IOSurfaceCaptureSource: OverlayFrameSource {

    let name = "IOSURFACE CAPTURE"

    /// 交给外部注入点填充：返回一帧 CVPixelBuffer（BGRA 最佳）
    var frameProvider: (() -> CVPixelBuffer?)?

    private let engine = DetectionEngine()
    private var link: CADisplayLink?

    func start(onUpdate: @escaping (TargetSnapshot) -> Void) {
        guard frameProvider != nil else {
            NSLog("[天眼] IOSurface 帧源未接入，frameProvider 为空")
            return
        }
        stop()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        self.onUpdate = onUpdate
    }

    private var onUpdate: ((TargetSnapshot) -> Void)?

    @objc private func tick(_ link: CADisplayLink) {
        guard let provider = frameProvider, let pixelBuffer = provider() else { return }
        let targets = engine.process(pixelBuffer)
        SharedFrameStore.shared.write(targets: targets, mode: SharedRunMode.overlay)
        onUpdate?(
            TargetSnapshot(
                targets: targets.map { $0.rect },
                timestamp: Date().timeIntervalSince1970,
                mode: SharedRunMode.overlay,
                isStale: false
            )
        )
    }

    func stop() {
        link?.invalidate()
        link = nil
        engine.reset()
    }
}

// MARK: - 总装

final class OverlayCoordinator {

    static let shared = OverlayCoordinator()

    private var window: OverlayWindow?
    private var canvas: OverlayCanvasView?
    private var ball: FloatingBall?
    private var panel: ControlPanel?

    private var source: OverlayFrameSource = SharedStoreFrameSource()
    private var ticker: CADisplayLink?
    private var panelVisible = false

    private let settings = ColorSettings.shared
    private(set) var isRunning = false

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOrientationChange),
            name: UIDevice.orientationDidChangeNotification,
            object: nil
        )
    }

    // MARK: 启动 / 停止

    func start() {
        if isRunning {
            window?.isHidden = false
            return
        }
        guard buildWindow() else {
            NSLog("[天眼] 悬浮层启动失败：找不到可用 windowScene")
            return
        }

        isRunning = true
        startFrameSource()
        startTicker()
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    }

    func stop() {
        isRunning = false
        ticker?.invalidate()
        ticker = nil
        source.stop()
        panel?.removeFromSuperview()
        ball?.removeFromSuperview()
        canvas?.removeFromSuperview()
        panel = nil
        ball = nil
        canvas = nil
        window?.isHidden = true
        window = nil
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
    }

    // MARK: 建层

    private func buildWindow() -> Bool {
        guard let scene = activeScene() else { return false }

        let win = OverlayWindow(windowScene: scene)
        win.frame = scene.coordinateSpace.bounds
        window = win

        guard let root = win.rootViewController?.view else { return false }
        root.frame = win.bounds
        root.backgroundColor = .clear

        let canvas = OverlayCanvasView(frame: root.bounds)
        canvas.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        canvas.rayColor = settings.rayColor
        canvas.boxColor = settings.boxColor
        canvas.showRays = settings.showRays
        canvas.showBoxes = settings.showBoxes
        canvas.showStatus = settings.showStatus
        root.addSubview(canvas)
        self.canvas = canvas

        let ball = FloatingBall()
        ball.center = CGPoint(x: win.bounds.width - 40, y: win.bounds.height * 0.42)
        ball.onTap = { [weak self] in self?.togglePanel() }
        root.addSubview(ball)
        self.ball = ball

        win.interactiveViews = [ball]
        win.isHidden = false
        return true
    }

    private func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }) {
            return active
        }
        return scenes.first
    }

    // MARK: 面板

    func togglePanel() {
        guard let root = window?.rootViewController?.view else { return }

        if panel == nil {
            let panel = ControlPanel()
            panel.onMinimize = { [weak self] in self?.hidePanel() }
            panel.onSettingsChanged = { [weak self] in self?.applySettingsToCanvas() }
            let width = panel.bounds.width
            panel.center = CGPoint(
                x: min(root.bounds.width - width / 2 - 10, max(width / 2 + 10, ball?.center.x ?? root.bounds.width / 2)),
                y: min(root.bounds.height - panel.bounds.height / 2 - 20, max(panel.bounds.height / 2 + 46, (ball?.center.y ?? 200)))
            )
            root.addSubview(panel)
            self.panel = panel

            var hosts: [UIView] = []
            if let ball = ball { hosts.append(ball) }
            hosts.append(panel)
            window?.interactiveViews = hosts
        }

        if panelVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let panel = panel else { return }
        panel.reloadFromSettings()
        panel.show(animated: true)
        panelVisible = true
    }

    private func hidePanel() {
        guard let panel = panel else { return }
        panel.hide(animated: true)
        panelVisible = false
    }

    private func applySettingsToCanvas() {
        guard let canvas = canvas else { return }
        canvas.rayColor = settings.rayColor
        canvas.boxColor = settings.boxColor
        canvas.showRays = settings.showRays
        canvas.showBoxes = settings.showBoxes
        canvas.showStatus = settings.showStatus
    }

    // MARK: 帧源

    private func startFrameSource() {
        source.stop()
        source = SharedStoreFrameSource()
        source.start { [weak self] snapshot in
            self?.handle(snapshot)
        }
    }

    /// 需要换帧源时（例如接入 IOSurface 抓帧）在注入点调用
    func replaceFrameSource(_ newSource: OverlayFrameSource) {
        source.stop()
        source = newSource
        guard isRunning else { return }
        newSource.start { [weak self] snapshot in
            self?.handle(snapshot)
        }
    }

    private func handle(_ snapshot: TargetSnapshot) {
        guard let canvas = canvas else { return }
        canvas.targets = snapshot.targets
        if canvas.showRays != settings.showRays { canvas.showRays = settings.showRays }
        if canvas.showBoxes != settings.showBoxes { canvas.showBoxes = settings.showBoxes }
        if canvas.showStatus != settings.showStatus { canvas.showStatus = settings.showStatus }

        let ray = settings.rayColor
        if canvas.rayColor != ray { canvas.rayColor = ray }
        let box = settings.boxColor
        if canvas.boxColor != box { canvas.boxColor = box }
    }

    private func startTicker() {
        ticker?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(onTick))
        link.add(to: .main, forMode: .common)
        ticker = link
    }

    @objc private func onTick() {
        // 颜色与开关的热更新（面板改动后无需等待下一帧快照）
        guard let canvas = canvas else { return }
        if canvas.showRays != settings.showRays { canvas.showRays = settings.showRays }
        if canvas.showBoxes != settings.showBoxes { canvas.showBoxes = settings.showBoxes }
        if canvas.showStatus != settings.showStatus { canvas.showStatus = settings.showStatus }
    }

    // MARK: 旋转

    @objc private func handleOrientationChange() {
        guard let win = window, let root = win.rootViewController?.view else { return }
        let scene = win.windowScene
        win.frame = scene?.coordinateSpace.bounds ?? UIScreen.main.bounds
        root.frame = win.bounds
        canvas?.frame = root.bounds
        if let ball = ball, let superview = ball.superview {
            ball.center.x = min(max(ball.bounds.width / 2 + 6, ball.center.x), superview.bounds.width - ball.bounds.width / 2 - 6)
            ball.center.y = min(max(ball.bounds.height / 2 + 48, ball.center.y), superview.bounds.height - ball.bounds.height / 2 - 30)
        }
    }
}

// MARK: - 启动入口

/// ObjC 侧（OverlayLoader.m）通过 NSClassFromString(@"TianYanOverlayLauncher") 找到本类，
/// 调 +bootstrap 拉起悬浮层。App 形态运行时由 AppState 直接调用。
@objc(TianYanOverlayLauncher)
final class OverlayLauncher: NSObject {

    static let shared = OverlayLauncher()

    private override init() {
        super.init()
    }

    /// 供 ObjC constructor 调用（+bootstrap），比 performSelector 取 shared 更稳
    @objc class func bootstrap() {
        OverlayLauncher.shared.start()
    }

    /// 冷启动预热，不做实际挂载
    @objc func prepareIfNeeded() {
        _ = ColorSettings.shared.appGroupID
    }

    @objc func start() {
        DispatchQueue.main.async {
            OverlayCoordinator.shared.start()
        }
    }

    @objc func stop() {
        DispatchQueue.main.async {
            OverlayCoordinator.shared.stop()
        }
    }
}

#endif
