//
//  SampleHandler.swift
//  天眼Broadcast
//
//  ReplayKit 广播上传扩展：接收系统录屏的 CMSampleBuffer，跑检测引擎，
//  把归一化目标矩形写进 App Group 共享内存，供主 App 的画中画雷达读取。
//
//  说明：扩展进程有 ~50MB 内存上限，这里不做任何图像缓存，只保留
//  192×108 的两帧灰度缓冲（约 40KB）。
//
//  by可乐
//

import ReplayKit
import CoreMedia
import QuartzCore

final class SampleHandler: RPBroadcastSampleHandler {

    private let engine = DetectionEngine()
    private let store = SharedFrameStore.shared
    private let detectQueue = DispatchQueue(label: "com.cola.tianyan.broadcast.detect", qos: .userInitiated)

    private let stateLock = NSLock()
    private var isProcessing = false
    private var lastAcceptedTime: CFTimeInterval = 0

    // MARK: - 生命周期

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        engine.reset()
        store.write(rects: [], mode: SharedRunMode.pip)
    }

    override func broadcastPaused() {
        // 暂停时清空，避免悬浮框冻在屏幕上
        store.write(rects: [], mode: SharedRunMode.pip)
    }

    override func broadcastResumed() {
        engine.reset()
    }

    override func broadcastFinished() {
        engine.reset()
        store.clear()
    }

    // MARK: - 取流

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CACurrentMediaTime()
        guard now - lastAcceptedTime >= 1.0 / 70.0 else { return }
        lastAcceptedTime = now

        guard CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }

        stateLock.lock()
        if isProcessing {
            stateLock.unlock()
            return  // 上一帧还没算完，直接丢这帧，永不堆积
        }
        isProcessing = true
        stateLock.unlock()

        detectQueue.async { [weak self] in
            guard let self = self else { return }

            var result: [DetectedTarget] = []
            if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                result = self.engine.process(pixelBuffer)
            }
            self.store.write(targets: result, mode: SharedRunMode.pip)

            self.stateLock.lock()
            self.isProcessing = false
            self.stateLock.unlock()
        }
    }
}
