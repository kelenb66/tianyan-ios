//
//  DetectionEngine.swift
//  天眼 TianYan
//
//  像素运动识别引擎（帧差法 + 8×8 块聚类 + 矩形合并）。
//
//  流程：
//  CVPixelBuffer → 降采样 192×108 灰度 → 与上一帧逐像素差 → 阈值二值化
//  → 8×8 分块统计 → 连通域聚类 → 间隙合并 → 按面积/命中量排序 → 最多 8 个归一化矩形
//
//  纯 CPU 实现，不依赖 Metal / 私有接口，可在 App 进程、Broadcast 扩展进程、
//  越狱注入进程里直接跑。后台队列调用即可，引擎自身非线程安全，请固定单队列使用。
//
//  by可乐
//

import Foundation
import CoreVideo
import CoreGraphics
import CoreImage

// MARK: - 输出模型

public struct DetectedTarget: Equatable {
    /// 归一化矩形（左上原点，0…1）
    public var rect: CGRect
    /// 归一化中心点（0…1，左上原点）
    public var center: CGPoint
    /// 命中像素权重，越大越“实”
    public var weight: Int
    /// 排序序号，0 起
    public var index: Int

    public init(rect: CGRect, center: CGPoint, weight: Int, index: Int) {
        self.rect = rect
        self.center = center
        self.weight = weight
        self.index = index
    }
}

// MARK: - 引擎

public final class DetectionEngine {

    // 降采样网格
    public static let gridWidth = 192
    public static let gridHeight = 108

    // 分块
    public static let blockSize = 8
    public static let blocksX = gridWidth / blockSize                       // 24
    public static let blocksY = (gridHeight + blockSize - 1) / blockSize    // 14

    // MARK: 可调参数

    /// 单像素帧差阈值
    public var pixelThreshold: Int = 28
    /// 一个块被判定为“活跃”所需的最少变化像素数（8×8 = 64）
    public var blockPixelThreshold: Int = 10
    /// 一个目标至少包含的块数，用于过滤噪点
    public var minBlocksPerTarget: Int = 2
    /// 最多输出目标数
    public var maxTargets: Int = 8
    /// 合并两个连通域时允许的空隙（块）
    public var mergeGapBlocks: Int = 1

    // MARK: 内部缓存

    private var currentGray = [UInt8](repeating: 0, count: DetectionEngine.gridWidth * DetectionEngine.gridHeight)
    private var previousGray = [UInt8](repeating: 0, count: DetectionEngine.gridWidth * DetectionEngine.gridHeight)
    private var hasPrevious = false

    private var blockHits = [Int](repeating: 0, count: DetectionEngine.blocksX * DetectionEngine.blocksY)
    private var visited = [Bool](repeating: false, count: DetectionEngine.blocksX * DetectionEngine.blocksY)
    private var queue = [Int](repeating: 0, count: DetectionEngine.blocksX * DetectionEngine.blocksY)

    private let ciContext = CIContext(options: [CIContextOption.cacheIntermediates: false])
    private var convertBuffer: CVPixelBuffer?

    private struct Blob {
        var minX: Int
        var minY: Int
        var maxX: Int
        var maxY: Int
        var weight: Int

        var blocks: Int { (maxX - minX + 1) * (maxY - minY + 1) }
    }

    public init() {}

    /// 断流后重置，避免下一帧拿旧帧做差分
    public func reset() {
        hasPrevious = false
    }

    // MARK: - 主入口

    /// 处理一帧，返回当前目标集合（首帧只建立基准，返回空数组）
    public func process(_ pixelBuffer: CVPixelBuffer) -> [DetectedTarget] {
        guard loadGray(from: pixelBuffer) else { return [] }

        if !hasPrevious {
            hasPrevious = true
            swapGrayBuffers()
            return []
        }

        computeBlockHits()
        let targets = buildTargets()
        swapGrayBuffers()
        return targets
    }

    private func swapGrayBuffers() {
        swap(&currentGray, &previousGray)
    }

    // MARK: - 取灰度

    private func loadGray(from pixelBuffer: CVPixelBuffer) -> Bool {
        let format = CVPixelBufferGetPixelFormatType(pixelBuffer)

        switch format {
        case kCVPixelFormatType_32BGRA:
            return loadGrayFromBGRA(pixelBuffer)

        case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
             kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange:
            return loadGrayFromLumaPlane(pixelBuffer)

        default:
            if let converted = convertToBGRA(pixelBuffer) {
                return loadGrayFromBGRA(converted)
            }
            return false
        }
    }

    private func loadGrayFromBGRA(_ pixelBuffer: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return false }

        let srcWidth = CVPixelBufferGetWidth(pixelBuffer)
        let srcHeight = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard srcWidth > 0, srcHeight > 0, bytesPerRow > 0 else { return false }

        let src = base.assumingMemoryBound(to: UInt8.self)
        let dstWidth = DetectionEngine.gridWidth
        let dstHeight = DetectionEngine.gridHeight

        currentGray.withUnsafeMutableBufferPointer { output in
            guard let out = output.baseAddress else { return }
            for y in 0..<dstHeight {
                let srcY = min(srcHeight - 1, y * srcHeight / dstHeight)
                let row = src + srcY * bytesPerRow
                let outRow = out + y * dstWidth
                for x in 0..<dstWidth {
                    let srcX = min(srcWidth - 1, x * srcWidth / dstWidth)
                    let pixel = row + srcX * 4
                    let b = Int(pixel[0])
                    let g = Int(pixel[1])
                    let r = Int(pixel[2])
                    outRow[x] = UInt8((r * 77 + g * 150 + b * 29) >> 8)
                }
            }
        }
        return true
    }

    /// YUV 双平面：直接取 Y 平面（本身就是亮度）
    private func loadGrayFromLumaPlane(_ pixelBuffer: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard CVPixelBufferGetPlaneCount(pixelBuffer) > 0,
              let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return false }

        let srcWidth = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let srcHeight = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        guard srcWidth > 0, srcHeight > 0, bytesPerRow > 0 else { return false }

        let src = base.assumingMemoryBound(to: UInt8.self)
        let dstWidth = DetectionEngine.gridWidth
        let dstHeight = DetectionEngine.gridHeight

        currentGray.withUnsafeMutableBufferPointer { output in
            guard let out = output.baseAddress else { return }
            for y in 0..<dstHeight {
                let srcY = min(srcHeight - 1, y * srcHeight / dstHeight)
                let row = src + srcY * bytesPerRow
                let outRow = out + y * dstWidth
                for x in 0..<dstWidth {
                    let srcX = min(srcWidth - 1, x * srcWidth / dstWidth)
                    outRow[x] = row[srcX]
                }
            }
        }
        return true
    }

    /// 任意像素格式兜底：CoreImage 直接缩放到 192×108 BGRA
    private func convertToBGRA(_ pixelBuffer: CVPixelBuffer) -> CVPixelBuffer? {
        if convertBuffer == nil {
            var buffer: CVPixelBuffer?
            let attrs: [CFString: Any] = [
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ]
            _ = CVPixelBufferCreate(
                kCFAllocatorDefault,
                DetectionEngine.gridWidth,
                DetectionEngine.gridHeight,
                kCVPixelFormatType_32BGRA,
                attrs as CFDictionary,
                &buffer
            )
            convertBuffer = buffer
        }
        guard let buffer = convertBuffer else { return nil }

        let source = CIImage(cvPixelBuffer: pixelBuffer)
        let extent = source.extent
        guard extent.width.isFinite, extent.height.isFinite, extent.width > 1, extent.height > 1 else { return nil }

        let scaleX = CGFloat(DetectionEngine.gridWidth) / extent.width
        let scaleY = CGFloat(DetectionEngine.gridHeight) / extent.height
        let scaled = source.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let rect = CGRect(x: 0, y: 0, width: DetectionEngine.gridWidth, height: DetectionEngine.gridHeight)
        ciContext.render(scaled, to: buffer, bounds: rect, colorSpace: CGColorSpaceCreateDeviceRGB())
        return buffer
    }

    // MARK: - 分块差分

    private func computeBlockHits() {
        let width = DetectionEngine.gridWidth
        let height = DetectionEngine.gridHeight
        let blocksX = DetectionEngine.blocksX
        let blocksY = DetectionEngine.blocksY
        let blockSize = DetectionEngine.blockSize
        let threshold = pixelThreshold

        blockHits.withUnsafeMutableBufferPointer { hits in
            guard let hitBase = hits.baseAddress else { return }
            for i in 0..<hits.count { hitBase[i] = 0 }

            currentGray.withUnsafeBufferPointer { current in
                previousGray.withUnsafeBufferPointer { previous in
                    guard let cur = current.baseAddress, let prev = previous.baseAddress else { return }
                    for y in 0..<height {
                        let by = min(blocksY - 1, y / blockSize)
                        let rowBase = y * width
                        let hitRow = hitBase + by * blocksX
                        for x in 0..<width {
                            let index = rowBase + x
                            let diff = Int(cur[index]) - Int(prev[index])
                            if diff > threshold || diff < -threshold {
                                let bx = min(blocksX - 1, x / blockSize)
                                hitRow[bx] += 1
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 聚类 + 合并

    private func buildTargets() -> [DetectedTarget] {
        let blocksX = DetectionEngine.blocksX
        let blocksY = DetectionEngine.blocksY
        let total = blocksX * blocksY

        for i in 0..<total { visited[i] = false }

        var blobs: [Blob] = []
        blobs.reserveCapacity(16)

        for start in 0..<total where !visited[start] {
            visited[start] = true
            guard blockHits[start] >= blockPixelThreshold else { continue }

            var head = 0
            var tail = 0
            queue[0] = start
            tail = 1

            var blob = Blob(minX: blocksX, minY: blocksY, maxX: 0, maxY: 0, weight: 0)

            while head < tail {
                let current = queue[head]
                head += 1

                let cx = current % blocksX
                let cy = current / blocksX
                blob.minX = min(blob.minX, cx)
                blob.maxX = max(blob.maxX, cx)
                blob.minY = min(blob.minY, cy)
                blob.maxY = max(blob.maxY, cy)
                blob.weight += blockHits[current]

                for dy in -1...1 {
                    for dx in -1...1 {
                        if dx == 0 && dy == 0 { continue }
                        let nx = cx + dx
                        let ny = cy + dy
                        guard nx >= 0, nx < blocksX, ny >= 0, ny < blocksY else { continue }
                        let neighbor = ny * blocksX + nx
                        if visited[neighbor] { continue }
                        visited[neighbor] = true
                        if blockHits[neighbor] >= blockPixelThreshold {
                            queue[tail] = neighbor
                            tail += 1
                        }
                    }
                }
            }

            blobs.append(blob)
        }

        let merged = mergeBlobs(blobs)

        let filtered = merged.filter { $0.blocks >= minBlocksPerTarget }
        let sorted = filtered.sorted { lhs, rhs in
            if lhs.blocks == rhs.blocks { return lhs.weight > rhs.weight }
            return lhs.blocks > rhs.blocks
        }
        let limited = Array(sorted.prefix(maxTargets))

        var targets: [DetectedTarget] = []
        targets.reserveCapacity(limited.count)

        for (index, blob) in limited.enumerated() {
            let x0 = CGFloat(blob.minX * DetectionEngine.blockSize) / CGFloat(DetectionEngine.gridWidth)
            let y0 = CGFloat(blob.minY * DetectionEngine.blockSize) / CGFloat(DetectionEngine.gridHeight)
            let x1 = min(1, CGFloat((blob.maxX + 1) * DetectionEngine.blockSize) / CGFloat(DetectionEngine.gridWidth))
            let y1 = min(1, CGFloat((blob.maxY + 1) * DetectionEngine.blockSize) / CGFloat(DetectionEngine.gridHeight))

            let rect = CGRect(x: x0, y: y0, width: max(0.004, x1 - x0), height: max(0.004, y1 - y0))
            targets.append(
                DetectedTarget(
                    rect: rect,
                    center: CGPoint(x: rect.midX, y: rect.midY),
                    weight: blob.weight,
                    index: index
                )
            )
        }
        return targets
    }

    private func mergeBlobs(_ input: [Blob]) -> [Blob] {
        guard input.count > 1 else { return input }
        var current = input
        var didMerge = true
        var guardCount = 0

        while didMerge && guardCount < 8 {
            didMerge = false
            guardCount += 1
            var result: [Blob] = []
            result.reserveCapacity(current.count)

            for blob in current {
                var merged = false
                for i in 0..<result.count {
                    if overlaps(result[i], blob) {
                        result[i] = union(result[i], blob)
                        merged = true
                        didMerge = true
                        break
                    }
                }
                if !merged { result.append(blob) }
            }
            current = result
        }
        return current
    }

    private func overlaps(_ lhs: Blob, _ rhs: Blob) -> Bool {
        let gap = mergeGapBlocks
        let aMinX = lhs.minX - gap, aMaxX = lhs.maxX + gap
        let aMinY = lhs.minY - gap, aMaxY = lhs.maxY + gap
        let bMinX = rhs.minX - gap, bMaxX = rhs.maxX + gap
        let bMinY = rhs.minY - gap, bMaxY = rhs.maxY + gap
        let separated = aMaxX < bMinX || bMaxX < aMinX || aMaxY < bMinY || bMaxY < aMinY
        return !separated
    }

    private func union(_ lhs: Blob, _ rhs: Blob) -> Blob {
        Blob(
            minX: min(lhs.minX, rhs.minX),
            minY: min(lhs.minY, rhs.minY),
            maxX: max(lhs.maxX, rhs.maxX),
            maxY: max(lhs.maxY, rhs.maxY),
            weight: lhs.weight + rhs.weight
        )
    }
}
