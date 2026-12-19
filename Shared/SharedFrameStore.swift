//
//  SharedFrameStore.swift
//  天眼 TianYan
//
//  App Group 共享内存（mmap）检测结果仓库。
//
//  写端：Broadcast 扩展（或越狱注入进程里的帧源）
//  读端：主 App（PiP 雷达渲染）、越狱悬浮层（全屏 Canvas）
//
//  布局（共 64 + 8×24 = 256 字节，页对齐，全部字段自然对齐）：
//    0   UInt64   sequence  偶数=稳定，奇数=写入中
//    8   Int32    count
//    12  Int32    mode      0=PiP 1=Overlay
//    16  Double   timestamp
//    24  UInt32   magic
//    28  Int32    version
//    32  Int32    flags     预留
//    64  记录区：8 × (x, y, w, h, cx, cy) Float32，归一化坐标
//
//  无锁双阶段写入：读端读到奇数序号时视为脏帧，直接丢弃，避免撕裂。
//
//  by可乐
//

import Foundation
import CoreGraphics
import UIKit

// MARK: - 快照

public struct TargetSnapshot {
    public var targets: [CGRect]
    public var timestamp: TimeInterval
    public var mode: Int32
    /// 共享内存不可用 / 读到脏帧时为 true
    public var isStale: Bool

    public static let empty = TargetSnapshot(targets: [], timestamp: 0, mode: 0, isStale: true)

    public var count: Int { targets.count }

    public init(targets: [CGRect], timestamp: TimeInterval, mode: Int32, isStale: Bool) {
        self.targets = targets
        self.timestamp = timestamp
        self.mode = mode
        self.isStale = isStale
    }
}

public enum SharedRunMode {
    public static let pip: Int32 = 0
    public static let overlay: Int32 = 1
}

// MARK: - 共享仓库

public final class SharedFrameStore {

    public static let shared = SharedFrameStore()

    public static let maxTargets = 8
    private static let headerSize = 64
    private static let recordSize = 24
    private static let totalSize = headerSize + maxTargets * recordSize
    private static let magic: UInt32 = 0x54594E31  // "TYN1"
    private static let version: Int32 = 1
    private static let fileName = "tianyan_frames.bin"

    private var pointer: UnsafeMutableRawPointer?
    private var fileDescriptor: Int32 = -1
    private let ioLock = NSLock()

    /// 共享内存是否就绪（App Group 未配置且临时目录不可写时为 false）
    public private(set) var isAvailable = false

    private init() {
        openStore()
    }

    deinit {
        if let pointer = pointer {
            munmap(pointer, SharedFrameStore.totalSize)
        }
        if fileDescriptor >= 0 {
            close(fileDescriptor)
        }
    }

    // MARK: 建立映射

    private func openStore() {
        guard let url = SharedFrameStore.storeURL() else { return }
        let path = url.path

        let fd = open(path, O_RDWR | O_CREAT, 0o666)
        guard fd >= 0 else { return }

        if ftruncate(fd, off_t(SharedFrameStore.totalSize)) != 0 {
            close(fd)
            return
        }

        guard let mapped = mmap(nil, SharedFrameStore.totalSize, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0),
              mapped != MAP_FAILED else {
            close(fd)
            return
        }

        fileDescriptor = fd
        pointer = mapped

        // 首次创建时写入头部
        let currentMagic = mapped.load(fromByteOffset: 24, as: UInt32.self)
        if currentMagic != SharedFrameStore.magic {
            memset(mapped, 0, SharedFrameStore.totalSize)
            mapped.storeBytes(of: SharedFrameStore.magic, toByteOffset: 24, as: UInt32.self)
            mapped.storeBytes(of: SharedFrameStore.version, toByteOffset: 28, as: Int32.self)
            mapped.storeBytes(of: UInt64(0), toByteOffset: 0, as: UInt64.self)
        }
        isAvailable = true
    }

    private static func storeURL() -> URL? {
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ColorSettings.appGroupID) {
            return container.appendingPathComponent(fileName)
        }
        // 兜底：无 App Group 时落在临时目录，仅同进程可读，供模拟器/调试跑通流程
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        guard FileManager.default.isWritableFile(atPath: tmp.path) else { return nil }
        return tmp.appendingPathComponent(fileName)
    }

    // MARK: 写入

    public func write(targets: [DetectedTarget], mode: Int32, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        let rects = targets.map { $0.rect }
        write(rects: rects, mode: mode, timestamp: timestamp)
    }

    public func write(rects: [CGRect], mode: Int32, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        guard let base = pointer else { return }

        ioLock.lock()
        defer { ioLock.unlock() }

        let sequence = base.load(fromByteOffset: 0, as: UInt64.self)
        // 进入写入态（奇数）
        base.storeBytes(of: sequence &+ 1, toByteOffset: 0, as: UInt64.self)

        let count = min(rects.count, SharedFrameStore.maxTargets)
        base.storeBytes(of: Int32(count), toByteOffset: 8, as: Int32.self)
        base.storeBytes(of: mode, toByteOffset: 12, as: Int32.self)
        base.storeBytes(of: timestamp, toByteOffset: 16, as: Double.self)

        for i in 0..<SharedFrameStore.maxTargets {
            let offset = SharedFrameStore.headerSize + i * SharedFrameStore.recordSize
            if i < count {
                let rect = rects[i]
                base.storeBytes(of: Float(rect.origin.x), toByteOffset: offset + 0, as: Float32.self)
                base.storeBytes(of: Float(rect.origin.y), toByteOffset: offset + 4, as: Float32.self)
                base.storeBytes(of: Float(rect.width), toByteOffset: offset + 8, as: Float32.self)
                base.storeBytes(of: Float(rect.height), toByteOffset: offset + 12, as: Float32.self)
                base.storeBytes(of: Float(rect.midX), toByteOffset: offset + 16, as: Float32.self)
                base.storeBytes(of: Float(rect.midY), toByteOffset: offset + 20, as: Float32.self)
            } else {
                for j in 0..<6 {
                    base.storeBytes(of: Float(0), toByteOffset: offset + j * 4, as: Float32.self)
                }
            }
        }

        // 回到稳定态（偶数）
        base.storeBytes(of: sequence &+ 2, toByteOffset: 0, as: UInt64.self)
    }

    // MARK: 读取

    public func read() -> TargetSnapshot {
        guard let base = pointer else { return .empty }

        ioLock.lock()
        defer { ioLock.unlock() }

        if base.load(fromByteOffset: 24, as: UInt32.self) != SharedFrameStore.magic {
            return .empty
        }

        var sequence = base.load(fromByteOffset: 0, as: UInt64.self)
        if sequence % 2 != 0 {
            // 写入中，放弃这一帧
            return TargetSnapshot(targets: [], timestamp: 0, mode: 0, isStale: true)
        }

        let count = max(0, min(Int(base.load(fromByteOffset: 8, as: Int32.self)), SharedFrameStore.maxTargets))
        let mode = base.load(fromByteOffset: 12, as: Int32.self)
        let timestamp = base.load(fromByteOffset: 16, as: Double.self)

        var rects: [CGRect] = []
        rects.reserveCapacity(count)

        for i in 0..<count {
            let offset = SharedFrameStore.headerSize + i * SharedFrameStore.recordSize
            let x = CGFloat(base.load(fromByteOffset: offset + 0, as: Float32.self))
            let y = CGFloat(base.load(fromByteOffset: offset + 4, as: Float32.self))
            let w = CGFloat(base.load(fromByteOffset: offset + 8, as: Float32.self))
            let h = CGFloat(base.load(fromByteOffset: offset + 12, as: Float32.self))
            if w <= 0 || h <= 0 { continue }
            rects.append(CGRect(x: x, y: y, width: w, height: h))
        }

        // 二次校验，防读到跨越写入窗口的脏帧
        sequence = base.load(fromByteOffset: 0, as: UInt64.self)
        if sequence % 2 != 0 {
            return TargetSnapshot(targets: [], timestamp: 0, mode: 0, isStale: true)
        }

        return TargetSnapshot(targets: rects, timestamp: timestamp, mode: mode, isStale: false)
    }

    /// 读端清空（例如停止天眼时）
    public func clear() {
        write(rects: [], mode: SharedRunMode.pip)
    }
}
