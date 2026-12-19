//
//  PIPRadarController.swift
//  天眼 TianYan
//
//  免越狱模式的展示层：AVPictureInPictureController + AVSampleBufferDisplayLayer。
//  系统把 PiP 小窗悬浮在任何 App 之上，因此不需要注入、不需要越狱，
//  代价是标记只能画在 PiP 窗口里（不能覆盖全屏）。
//
//  流程：
//  CADisplayLink(60fps) → 读 SharedFrameStore → RadarRenderer 出帧
//  → CMSampleBuffer → 入队 displayLayer → PiP 小窗播放
//
//  by可乐
//

import UIKit
import AVKit
import AVFoundation
import CoreMedia

// MARK: - 承载层

final class RadarPreviewView: UIView {

    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }

    var displayLayer: AVSampleBufferDisplayLayer {
        // layerClass 已固定，强转安全
        layer as! AVSampleBufferDisplayLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isUserInteractionEnabled = false
        displayLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .black
        isUserInteractionEnabled = false
        displayLayer.videoGravity = .resizeAspect
    }
}

// MARK: - 控制器

final class PIPRadarController: NSObject {

    let previewView = RadarPreviewView(frame: CGRect(x: 0, y: 0, width: 480, height: 270))

    /// 状态文案回调（主线程）
    var onStatus: ((String) -> Void)?
    /// 错误回调（主线程）
    var onError: ((String) -> Void)?

    private let renderer = RadarRenderer()
    private var pipController: AVPictureInPictureController?
    private var displayLink: CADisplayLink?
    private var retryWorkItem: DispatchWorkItem?
    private var retryCount = 0
    private var timebase: CMTimebase?
    private var isAudioSessionActive = false

    private(set) var isRunning = false

    var isPictureInPictureActive: Bool {
        pipController?.isPictureInPictureActive ?? false
    }

    // MARK: 生命周期

    func start() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            onError?("当前设备或系统版本不支持画中画，无法使用免越狱模式。")
            return
        }

        activateAudioSession()
        setupTimebase()
        setupPiPControllerIfNeeded()

        isRunning = true
        startDisplayLink()
        renderOnce()

        retryCount = 0
        schedulePiPStart()
        onStatus?("录屏与雷达已就绪")
    }

    func stop() {
        isRunning = false
        retryWorkItem?.cancel()
        retryWorkItem = nil

        displayLink?.invalidate()
        displayLink = nil

        pipController?.stopPictureInPicture()
        previewView.displayLayer.flushAndRemoveImage()

        deactivateAudioSession()
        onStatus?("已停止")
    }

    /// 从后台回到前台 / 或 PiP 被用户收起后再次尝试拉起
    func resumePictureInPictureIfNeeded() {
        guard isRunning, pipController?.isPictureInPictureActive == false else { return }
        retryCount = 0
        schedulePiPStart()
    }

    // MARK: 音频会话（PiP 必需）

    private func activateAudioSession() {
        guard !isAudioSessionActive else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // 混音，避免抢掉用户正在听的声音
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
            isAudioSessionActive = true
        } catch {
            // 音频会话失败不阻断流程，但 PiP 可能起不来
            onStatus?("音频会话未激活，画中画可能无法常驻")
        }
    }

    private func deactivateAudioSession() {
        guard isAudioSessionActive else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        isAudioSessionActive = false
    }

    // MARK: 时间基

    private func setupTimebase() {
        guard timebase == nil else { return }
        var newTimebase: CMTimebase?
        _ = CMTimebaseCreateWithSourceClock(
            allocator: kCFAllocatorDefault,
            sourceClock: CMClockGetHostTimeClock(),
            timebaseOut: &newTimebase
        )
        guard let tb = newTimebase else { return }
        _ = CMTimebaseSetTime(tb, time: CMClockGetTime(CMClockGetHostTimeClock()))
        _ = CMTimebaseSetRate(tb, rate: 1.0)
        previewView.displayLayer.controlTimebase = tb
        timebase = tb
    }

    // MARK: PiP

    private func setupPiPControllerIfNeeded() {
        guard pipController == nil else { return }

        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: previewView.displayLayer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.requiresLinearPlayback = false
        pipController = controller
    }

    private func schedulePiPStart() {
        retryWorkItem?.cancel()
        guard isRunning else { return }
        guard let controller = pipController else { return }

        if controller.isPictureInPictureActive {
            onStatus?("画中画雷达已启动")
            return
        }

        // 系统需要先看到 displayLayer 里有“在播放”的画面，才允许拉起 PiP，
        // 所以这里每 0.5s 试一次，最多 20 次（约 10s 窗口）。
        if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        }

        retryCount += 1
        guard retryCount <= 20 else {
            onStatus?("画中画未能自动启动，可从控制中心或桌面继续操作")
            return
        }

        let item = DispatchWorkItem { [weak self] in
            guard let self = self, self.isRunning else { return }
            if let controller = self.pipController, controller.isPictureInPictureActive { return }
            self.schedulePiPStart()
        }
        retryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    // MARK: 出帧

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(onTick))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        } else {
            link.preferredFramesPerSecond = 60
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func onTick() {
        renderOnce()
    }

    private func renderOnce() {
        let settings = ColorSettings.shared
        let snapshot = SharedFrameStore.shared.read()

        guard let pixelBuffer = renderer.render(
            snapshot: snapshot,
            rayColor: settings.rayColor,
            boxColor: settings.boxColor,
            showRays: settings.showRays,
            showBoxes: settings.showBoxes,
            showStatus: settings.showStatus,
            modeText: "PIP RADAR · TIANYAN"
        ) else { return }

        let layer = previewView.displayLayer
        if layer.status == .failed || layer.requiresFlushToResumeDecoding {
            layer.flush()
        }

        let now = CMClockGetTime(CMClockGetHostTimeClock())
        if let sampleBuffer = renderer.makeSampleBuffer(from: pixelBuffer, presentationTime: now) {
            layer.enqueue(sampleBuffer)
        }
    }
}

// MARK: - PiP 代理

extension PIPRadarController: AVPictureInPictureControllerDelegate {

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        onStatus?("画中画雷达已启动，可切到其他 App")
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: Error
    ) {
        onError?("画中画启动失败：\(error.localizedDescription)")
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        onStatus?("画中画已收起，雷达仍在后台运行")
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(true)
    }
}

// MARK: - 采样缓冲播放代理

extension PIPRadarController: AVPictureInPictureSampleBufferPlaybackDelegate {

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        // 实时画面，忽略播放/暂停
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        didTransitionToRenderSize newRenderSize: CMVideoDimensions
    ) {
        // 尺寸变化无需额外处理，图层自适应
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        skipByInterval skipInterval: CMTime,
        completion completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}
