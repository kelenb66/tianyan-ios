//
//  RadarRenderer.swift
//  天眼 TianYan
//
//  画中画雷达画面渲染器：把归一化目标集合画成 480×270 的 BGRA 帧，
//  再包装成 CMSampleBuffer 交给 AVSampleBufferDisplayLayer。
//
//  画面元素：黑底 + 极弱网格 + 方框 + 角标 + 中心射线 + 目标点 + 状态角标。
//  每帧只读一次 ColorSettings，颜色/开关改动实时生效。
//
//  by可乐
//

import UIKit
import CoreVideo
import CoreMedia

final class RadarRenderer {

    let canvasWidth = 480
    let canvasHeight = 270

    private var pool: CVPixelBufferPool?
    private var formatDescription: CMVideoFormatDescription?

    // MARK: - 缓冲池

    private func ensurePool() {
        guard pool == nil else { return }
        let attrs: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: canvasWidth,
            kCVPixelBufferHeightKey: canvasHeight,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var newPool: CVPixelBufferPool?
        _ = CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &newPool)
        pool = newPool
    }

    private func makePixelBuffer() -> CVPixelBuffer? {
        ensurePool()
        guard let pool = pool else { return nil }
        var pixelBuffer: CVPixelBuffer?
        _ = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
        return pixelBuffer
    }

    // MARK: - 渲染

    func render(
        snapshot: TargetSnapshot,
        rayColor: UIColor,
        boxColor: UIColor,
        showRays: Bool,
        showBoxes: Bool,
        showStatus: Bool,
        modeText: String
    ) -> CVPixelBuffer? {

        guard let pixelBuffer = makePixelBuffer() else { return nil }

        _ = CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { _ = CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer),
              let context = CGContext(
                data: base,
                width: canvasWidth,
                height: canvasHeight,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else { return nil }

        let width = CGFloat(canvasWidth)
        let height = CGFloat(canvasHeight)

        // 背景
        context.setFillColor(UIColor(red: 5 / 255, green: 5 / 255, blue: 5 / 255, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // 转成左上原点坐标系
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)

        drawGrid(context, width: width, height: height)

        let anchor = CGPoint(x: width * 0.5, y: height)

        // 射线
        if showRays {
            drawAnchor(context, anchor: anchor, color: rayColor)
            context.setLineWidth(1.0)
            context.setStrokeColor(rayColor.withAlphaComponent(0.72).cgColor)
            for target in snapshot.targets {
                let center = CGPoint(x: target.midX * width, y: target.midY * height)
                context.move(to: anchor)
                context.addLine(to: center)
                context.strokePath()
            }
        }

        // 方框
        if showBoxes {
            for (index, target) in snapshot.targets.enumerated() {
                let rect = CGRect(
                    x: target.minX * width,
                    y: target.minY * height,
                    width: target.width * width,
                    height: target.height * height
                )
                drawTargetBox(context, rect: rect, color: boxColor)
                drawCenterDot(context, center: CGPoint(x: rect.midX, y: rect.midY), color: boxColor)

                drawText(
                    "\(index + 1)",
                    at: CGPoint(x: rect.midX - 3, y: max(2, rect.minY - 13)),
                    font: .monospacedSystemFont(ofSize: 9, weight: .medium),
                    color: boxColor.withAlphaComponent(0.9),
                    context: context
                )
            }
        }

        // 状态角标
        if showStatus {
            drawText(
                "天眼",
                at: CGPoint(x: 14, y: 12),
                font: .systemFont(ofSize: 13, weight: .semibold),
                color: UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1),
                kerning: 3,
                context: context
            )
            drawText(
                "TIANYAN · EVERY FRAME MATTERS",
                at: CGPoint(x: 14, y: 30),
                font: .monospacedSystemFont(ofSize: 6.5, weight: .regular),
                color: UIColor(white: 0.55, alpha: 1),
                kerning: 1.1,
                context: context
            )

            let countText = "\(snapshot.targets.count)"
            drawText(
                countText,
                at: CGPoint(x: width - 44, y: 12),
                font: .monospacedSystemFont(ofSize: 17, weight: .semibold),
                color: UIColor(red: 0.85, green: 0.83, blue: 0.79, alpha: 1),
                context: context
            )
            drawText(
                "TGT",
                at: CGPoint(x: width - 44, y: 33),
                font: .monospacedSystemFont(ofSize: 6.5, weight: .regular),
                color: UIColor(white: 0.45, alpha: 1),
                kerning: 1.4,
                context: context
            )

            // LIVE 呼吸点
            context.setFillColor(UIColor(red: 0.62, green: 0.05, blue: 0.05, alpha: 0.9).cgColor)
            context.fillEllipse(in: CGRect(x: width - 24, y: 16, width: 4.5, height: 4.5))

            drawText(
                modeText,
                at: CGPoint(x: 14, y: height - 22),
                font: .monospacedSystemFont(ofSize: 7, weight: .regular),
                color: UIColor(white: 0.45, alpha: 1),
                kerning: 1.6,
                context: context
            )
        }

        // 作者署名：任何情况下都在右下角
        drawText(
            "by可乐",
            at: CGPoint(x: width - 44, y: height - 20),
            font: .monospacedSystemFont(ofSize: 8, weight: .regular),
            color: UIColor(white: 0.42, alpha: 1),
            context: context
        )

        return pixelBuffer
    }

    // MARK: - 元素绘制

    private func drawGrid(_ context: CGContext, width: CGFloat, height: CGFloat) {
        context.setLineWidth(0.5)
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.035).cgColor)

        var x: CGFloat = 0
        while x <= width {
            context.move(to: CGPoint(x: x, y: 0))
            context.addLine(to: CGPoint(x: x, y: height))
            x += 40
        }
        var y: CGFloat = 0
        while y <= height {
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: width, y: y))
            y += 40
        }
        context.strokePath()
    }

    private func drawAnchor(_ context: CGContext, anchor: CGPoint, color: UIColor) {
        context.setStrokeColor(color.withAlphaComponent(0.55).cgColor)
        context.setLineWidth(0.9)
        context.move(to: CGPoint(x: anchor.x - 9, y: anchor.y - 9))
        context.addLine(to: CGPoint(x: anchor.x + 9, y: anchor.y - 9))
        context.move(to: CGPoint(x: anchor.x, y: anchor.y - 14))
        context.addLine(to: CGPoint(x: anchor.x, y: anchor.y - 6))
        context.strokePath()

        context.setStrokeColor(color.withAlphaComponent(0.3).cgColor)
        context.strokeEllipse(in: CGRect(x: anchor.x - 11, y: anchor.y - 22, width: 22, height: 22))
    }

    private func drawTargetBox(_ context: CGContext, rect: CGRect, color: UIColor) {
        context.setStrokeColor(color.withAlphaComponent(0.85).cgColor)
        context.setLineWidth(1.2)
        context.stroke(rect)

        // 四角加粗角标
        let length: CGFloat = max(5, min(11, min(rect.width, rect.height) * 0.35))
        context.setLineWidth(2.0)
        context.setStrokeColor(color.cgColor)

        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1)
        ]

        for (point, dx, dy) in corners {
            context.move(to: point)
            context.addLine(to: CGPoint(x: point.x + length * dx, y: point.y))
            context.move(to: point)
            context.addLine(to: CGPoint(x: point.x, y: point.y + length * dy))
        }
        context.strokePath()
    }

    private func drawCenterDot(_ context: CGContext, center: CGPoint, color: UIColor) {
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: CGRect(x: center.x - 1.8, y: center.y - 1.8, width: 3.6, height: 3.6))
        context.setStrokeColor(color.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(0.7)
        context.strokeEllipse(in: CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9))
    }

    private func drawText(
        _ text: String,
        at point: CGPoint,
        font: UIFont,
        color: UIColor,
        kerning: CGFloat = 0,
        context: CGContext
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: kerning
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        UIGraphicsPushContext(context)
        string.draw(at: point)
        UIGraphicsPopContext()
    }

    // MARK: - CMSampleBuffer

    func makeSampleBuffer(from pixelBuffer: CVPixelBuffer, presentationTime: CMTime) -> CMSampleBuffer? {
        if formatDescription == nil {
            _ = CMVideoFormatDescriptionCreateForImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: pixelBuffer,
                formatDescriptionOut: &formatDescription
            )
        }
        guard let format = formatDescription else { return nil }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 60),
            presentationTimeStamp: presentationTime,
            decodeTimeStamp: .invalid
        )

        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: format,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr, let buffer = sampleBuffer else { return nil }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0,
           let rawPointer = CFArrayGetValueAtIndex(attachments, 0) {
            let dictionary = Unmanaged<CFMutableDictionary>.fromOpaque(rawPointer).takeUnretainedValue()
            CFDictionarySetValue(
                dictionary,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }
        return buffer
    }
}
