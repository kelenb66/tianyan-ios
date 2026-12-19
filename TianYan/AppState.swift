//
//  AppState.swift
//  天眼 TianYan
//
//  主 App 的状态中枢：运行模式、颜色、开关、目标快照轮询、启动/停止编排。
//  by可乐
//

import SwiftUI
import AVKit
import UIKit

struct AlertPayload: Identifiable {
    let id = UUID()
    var title: String
    var message: String
}

final class AppState: ObservableObject {

    // MARK: 运行模式

    enum RunMode: String, CaseIterable, Identifiable {
        case pip = "免越狱 PiP"
        case overlay = "越狱悬浮层"

        var id: String { rawValue }

        var badge: String {
            switch self {
            case .pip: return "PIP"
            case .overlay: return "OVERLAY"
            }
        }

        var detail: String {
            switch self {
            case .pip: return "ReplayKit 广播取流 + 画中画小窗显示标记，全系统可用"
            case .overlay: return "注入式全屏透明层，真正跨 App 悬浮球 / 控制面板 / 全屏 Canvas"
            }
        }
    }

    // MARK: 发布状态

    @Published var isRunning = false
    @Published var mode: RunMode = .pip
    @Published var statusLine = "未启动"

    @Published var rayHex: String
    @Published var boxHex: String
    @Published var showRays: Bool
    @Published var showBoxes: Bool
    @Published var showStatus: Bool

    @Published var targetCount = 0
    @Published var targets: [CGRect] = []

    @Published var alert: AlertPayload?
    @Published var showColorSheet = false

    // MARK: 依赖

    let pip = PIPRadarController()
    private let store = SharedFrameStore.shared
    private var pollTimer: Timer?
    private var lastSnapshotTime: TimeInterval = 0

    // MARK: 初始化

    init() {
        let settings = ColorSettings.shared
        rayHex = settings.rayHex
        boxHex = settings.boxHex
        showRays = settings.showRays
        showBoxes = settings.showBoxes
        showStatus = settings.showStatus

        #if JAILBREAK_OVERLAY
        mode = .overlay
        #endif

        // PIPRadarController 的所有回调都在主线程发出
        pip.onStatus = { [weak self] text in
            self?.statusLine = text
        }
        pip.onError = { [weak self] text in
            self?.alert = AlertPayload(title: "画中画异常", message: text)
        }

        startPolling()
    }

    // MARK: - 启动 / 停止

    func startTianYan() {
        switch mode {
        case .pip:
            guard AVPictureInPictureController.isPictureInPictureSupported() else {
                alert = AlertPayload(
                    title: "无法启动",
                    message: "当前设备或系统版本不支持画中画（PiP）。\n请升级到 iOS 16 以上，或改用越狱 / TrollStore 模式。"
                )
                return
            }
            guard SharedFrameStore.shared.isAvailable else {
                alert = AlertPayload(
                    title: "共享内存不可用",
                    message: "未能建立 App Group 共享文件。请检查主 App 与 Broadcast 扩展的 entitlements 是否都勾选了 \(ColorSettings.appGroupID)。"
                )
                return
            }
            isRunning = true
            statusLine = "正在启动雷达…"
            pip.start()

        case .overlay:
            #if JAILBREAK_OVERLAY
            OverlayLauncher.shared.start()
            isRunning = true
            statusLine = "悬浮层已启动"
            #else
            alert = AlertPayload(
                title: "当前构建未启用越狱层",
                message: """
                越狱 / TrollStore 模式需要在编译时打开宏：

                Build Settings → Swift Compiler - Custom Flags →
                Other Swift Flags 添加 -DJAILBREAK_OVERLAY

                同时把 Other C Flags 也添加 -DJAILBREAK_OVERLAY（供 OverlayLoader.m 使用），
                然后用 TrollStore 安装，或把 Overlay 目录编译成 dylib 注入 SpringBoard / 目标 App。
                """
            )
            #endif
        }
    }

    func stopTianYan() {
        isRunning = false
        pip.stop()
        #if JAILBREAK_OVERLAY
        OverlayLauncher.shared.stop()
        #endif
        SharedFrameStore.shared.clear()
        targetCount = 0
        targets = []
        statusLine = "已停止"
    }

    // MARK: - 颜色 / 开关

    func setRay(hex: String) {
        guard let normalized = UIColor.normalizedHex(hex) else {
            alert = AlertPayload(title: "颜色格式不正确", message: "请输入 #RRGGBB 形式的颜色，例如 #FF2D2D。")
            return
        }
        rayHex = normalized
        ColorSettings.shared.rayHex = normalized
    }

    func setBox(hex: String) {
        guard let normalized = UIColor.normalizedHex(hex) else {
            alert = AlertPayload(title: "颜色格式不正确", message: "请输入 #RRGGBB 形式的颜色，例如 #E6E0D4。")
            return
        }
        boxHex = normalized
        ColorSettings.shared.boxHex = normalized
    }

    func applyDisplayOptions() {
        let settings = ColorSettings.shared
        settings.showRays = showRays
        settings.showBoxes = showBoxes
        settings.showStatus = showStatus
    }

    func resetColors() {
        ColorSettings.shared.reset()
        let settings = ColorSettings.shared
        rayHex = settings.rayHex
        boxHex = settings.boxHex
        showRays = settings.showRays
        showBoxes = settings.showBoxes
        showStatus = settings.showStatus
    }

    /// 切到后台时再补一次 PiP 启动
    func handleDidEnterBackground() {
        guard isRunning, mode == .pip else { return }
        pip.resumePictureInPictureIfNeeded()
    }

    // MARK: - 轮询共享快照

    private func startPolling() {
        pollTimer?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.pollSnapshot()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func pollSnapshot() {
        let snapshot = store.read()
        guard !snapshot.isStale else { return }

        // 数据超过 1.2s 没更新视为断流
        let now = Date().timeIntervalSince1970
        if snapshot.timestamp > 0 {
            lastSnapshotTime = snapshot.timestamp
        }
        let age = lastSnapshotTime > 0 ? now - lastSnapshotTime : .infinity

        if age > 1.2 {
            if targetCount != 0 { targetCount = 0 }
            if !targets.isEmpty { targets = [] }
            if isRunning, mode == .pip, statusLine == "录屏与雷达已就绪" {
                statusLine = "录屏广播未连接"
            }
        } else {
            if targetCount != snapshot.count { targetCount = snapshot.count }
            if targets != snapshot.targets { targets = snapshot.targets }
            if isRunning, mode == .pip, statusLine == "录屏广播未连接" {
                statusLine = "正在识别"
            }
        }
    }
}
