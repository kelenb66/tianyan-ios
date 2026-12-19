//
//  IntroView.swift
//  天眼 TianYan
//
//  冷启动开场：哥特字逐字浮现 → 后退压暗 → 暗黑恶魔竖瞳睁眼 → 竖瞳扫视
//  → 瞳孔射出扫描光刃扫过全屏 → 眼睑闭合，黑幕切入主界面。
//
//  全部动画由单一 CADisplayLink 按时间轴驱动，不用 UIView.animate 串场，
//  保证任意机型、任意帧率下节奏一致。
//
//  by可乐
//

import SwiftUI
import UIKit

// MARK: - SwiftUI 桥

struct IntroView: UIViewRepresentable {

    var onFinish: () -> Void

    func makeUIView(context: Context) -> IntroStageView {
        let view = IntroStageView()
        view.onFinish = onFinish
        return view
    }

    func updateUIView(_ uiView: IntroStageView, context: Context) {
        uiView.onFinish = onFinish
    }

    static func dismantleUIView(_ uiView: IntroStageView, coordinator: ()) {
        uiView.stop()
    }
}

// MARK: - 时间轴

private enum IntroTiming {
    static let footerFadeStart: CFTimeInterval = 0.10
    static let footerFadeDuration: CFTimeInterval = 1.40

    static let titleFirstChar: CFTimeInterval = 0.35
    static let charInterval: CFTimeInterval = 0.19
    static let charDuration: CFTimeInterval = 0.75
    static let subtitleDelay: CFTimeInterval = 0.22
    static let subtitleDuration: CFTimeInterval = 0.90

    static let retreatStart: CFTimeInterval = 2.60
    static let retreatDuration: CFTimeInterval = 0.90

    static let eyeOpenStart: CFTimeInterval = 3.00
    static let eyeOpenDuration: CFTimeInterval = 0.55
    static let saccadeStart: CFTimeInterval = 3.55

    static let bladeDelay: CFTimeInterval = 0.45
    static let bladeDuration: CFTimeInterval = 0.85

    static let eyeCloseDuration: CFTimeInterval = 0.28
    static let blackoutDuration: CFTimeInterval = 0.22

    static var bladeStart: CFTimeInterval { eyeOpenStart + eyeOpenDuration + bladeDelay }
    static var eyeCloseStart: CFTimeInterval { bladeStart + bladeDuration }
    static var total: CFTimeInterval { eyeCloseStart + eyeCloseDuration + 0.10 }
}

// MARK: - 缓动

private func clamp01(_ value: CFTimeInterval) -> CFTimeInterval {
    min(1, max(0, value))
}

private func easeOutCubic(_ t: CFTimeInterval) -> CFTimeInterval {
    let p = 1 - t
    return 1 - p * p * p
}

private func easeInCubic(_ t: CFTimeInterval) -> CFTimeInterval {
    t * t * t
}

private func easeInOutCubic(_ t: CFTimeInterval) -> CFTimeInterval {
    t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
}

private func easeOutQuint(_ t: CFTimeInterval) -> CFTimeInterval {
    1 - pow(1 - t, 5)
}

private func easeInOutQuint(_ t: CFTimeInterval) -> CFTimeInterval {
    t < 0.5 ? 16 * pow(t, 5) : 1 - pow(-2 * t + 2, 5) / 2
}

// MARK: - 舞台

final class IntroStageView: UIView {

    var onFinish: (() -> Void)?

    private let chars: [String] = Array("天眼不漏每一帧").map { String($0) }

    private let noiseView = UIImageView()
    private let titleGroup = UIView()
    private let titleRow = UIView()
    private var titleLabels: [UILabel] = []
    private let subtitleLabel = UILabel()
    private let eyeView = DemonEyeView()
    private let bladeView = ScanBladeView()
    private let footerLabel = UILabel()
    private let blackoutView = UIView()

    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private var didFinish = false
    private var didBuildNoise = false

    // MARK: 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 5 / 255, green: 5 / 255, blue: 5 / 255, alpha: 1)
        clipsToBounds = true
        buildSubviews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = UIColor(red: 5 / 255, green: 5 / 255, blue: 5 / 255, alpha: 1)
        clipsToBounds = true
        buildSubviews()
    }

    private func buildSubviews() {
        // 极弱胶片噪点
        noiseView.contentMode = .scaleToFill
        noiseView.alpha = 0.05
        noiseView.isUserInteractionEnabled = false
        addSubview(noiseView)

        // 标题组
        titleGroup.backgroundColor = .clear
        addSubview(titleGroup)
        titleGroup.addSubview(titleRow)
        titleGroup.addSubview(subtitleLabel)

        for _ in chars {
            let label = UILabel()
            label.textAlignment = .center
            label.textColor = UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1) // #e6e0d4
            label.backgroundColor = .clear
            label.clipsToBounds = false
            label.layer.masksToBounds = false
            label.layer.shadowColor = UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1).cgColor
            label.layer.shadowOffset = .zero
            label.layer.shadowRadius = 9
            label.layer.shadowOpacity = 0.95
            label.alpha = 0
            titleRow.addSubview(label)
            titleLabels.append(label)
        }
        for (index, label) in titleLabels.enumerated() {
            label.text = chars[index]
        }

        subtitleLabel.text = "TIANYAN · EVERY FRAME MATTERS"
        subtitleLabel.textColor = UIColor(red: 0.55, green: 0.54, blue: 0.51, alpha: 1)
        subtitleLabel.textAlignment = .center
        subtitleLabel.alpha = 0

        // 眼睛
        eyeView.alpha = 0
        eyeView.transform = CGAffineTransform(scaleX: 1, y: 0.001)
        addSubview(eyeView)

        // 扫描光刃
        bladeView.isHidden = true
        addSubview(bladeView)

        // 底部署名
        footerLabel.text = "by可乐"
        footerLabel.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        footerLabel.textColor = UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 0.55)
        footerLabel.textAlignment = .center
        footerLabel.alpha = 0
        addSubview(footerLabel)

        // 收尾黑幕
        blackoutView.backgroundColor = .black
        blackoutView.alpha = 0
        blackoutView.isUserInteractionEnabled = false
        addSubview(blackoutView)
    }

    // MARK: 生命周期

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            startIfNeeded()
        }
    }

    func startIfNeeded() {
        guard displayLink == nil, !didFinish else { return }
        startTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(onTick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    // MARK: 布局

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = bounds.width
        let height = bounds.height
        guard width > 1, height > 1 else { return }

        noiseView.frame = bounds

        if !didBuildNoise, let image = makeNoiseImage(size: bounds.size) {
            noiseView.image = image
            didBuildNoise = true
        }

        // 标题
        let horizontalInset: CGFloat = 24
        let available = width - horizontalInset * 2
        let charWidth = available / CGFloat(max(1, chars.count))
        let fontSize = min(50, charWidth * 0.94)

        let titleHeight = fontSize * 1.34
        let groupHeight = titleHeight + 40

        titleGroup.bounds = CGRect(x: 0, y: 0, width: available, height: groupHeight)
        titleGroup.center = CGPoint(x: width / 2, y: height * 0.40)

        titleRow.frame = CGRect(x: 0, y: 0, width: available, height: titleHeight)

        for (index, label) in titleLabels.enumerated() {
            label.font = gothicFont(size: fontSize)
            label.bounds = CGRect(x: 0, y: 0, width: charWidth, height: titleHeight)
            label.center = CGPoint(x: charWidth * (CGFloat(index) + 0.5), y: titleHeight / 2)
        }

        subtitleLabel.font = UIFont.monospacedSystemFont(ofSize: max(7, fontSize * 0.20), weight: .regular)
        subtitleLabel.attributedText = NSAttributedString(
            string: "TIANYAN · EVERY FRAME MATTERS",
            attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: max(7, fontSize * 0.20), weight: .regular),
                .kern: max(1.6, fontSize * 0.055),
                .foregroundColor: UIColor(red: 0.55, green: 0.54, blue: 0.51, alpha: 1)
            ]
        )
        subtitleLabel.frame = CGRect(x: 0, y: titleHeight + 16, width: available, height: 18)

        // 眼睛
        let eyeWidth = min(width * 0.88, 430)
        let eyeHeight = eyeWidth * 0.54
        eyeView.bounds = CGRect(x: 0, y: 0, width: eyeWidth, height: eyeHeight)
        eyeView.center = CGPoint(x: width / 2, y: height * 0.50)

        // 光刃
        bladeView.frame = bounds
        bladeView.startY = eyeView.center.y
        bladeView.endY = height + 30

        // 署名
        footerLabel.frame = CGRect(
            x: 0,
            y: height - safeAreaInsets.bottom - 34,
            width: width,
            height: 18
        )

        blackoutView.frame = bounds
    }

    // MARK: 逐帧

    @objc private func onTick(_ link: CADisplayLink) {
        let t = CACurrentMediaTime() - startTime
        updateNoise(t)
        updateFooter(t)
        updateTitle(t)
        updateEye(t)
        updateBlade(t)

        let blackoutStart = IntroTiming.total - IntroTiming.blackoutDuration
        if t >= blackoutStart {
            let p = clamp01((t - blackoutStart) / IntroTiming.blackoutDuration)
            blackoutView.alpha = CGFloat(easeInCubic(p))
        }

        if t >= IntroTiming.total {
            finish()
        }
    }

    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        stop()
        onFinish?()
    }

    private func updateNoise(_ t: CFTimeInterval) {
        let flicker = 0.048 + 0.012 * sin(t * 37.0) * sin(t * 11.3)
        noiseView.alpha = CGFloat(max(0.02, flicker))
    }

    private func updateFooter(_ t: CFTimeInterval) {
        let p = clamp01((t - IntroTiming.footerFadeStart) / IntroTiming.footerFadeDuration)
        footerLabel.alpha = CGFloat(easeOutCubic(p)) * 0.55
    }

    private func updateTitle(_ t: CFTimeInterval) {
        // 逐字
        for (index, label) in titleLabels.enumerated() {
            let start = IntroTiming.titleFirstChar + Double(index) * IntroTiming.charInterval
            let p = clamp01((t - start) / IntroTiming.charDuration)
            let e = CGFloat(easeOutCubic(p))

            label.alpha = e
            let translateY = (1 - e) * 15
            let scale = 0.90 + 0.10 * e
            label.transform = CGAffineTransform(translationX: 0, y: translateY).scaledBy(x: scale, y: scale)

            label.layer.shadowRadius = (1 - e) * 10
            label.layer.shadowOpacity = Float((1 - e) * 0.95)
        }

        // 副标题
        let subtitleStart = IntroTiming.titleFirstChar
            + Double(chars.count) * IntroTiming.charInterval
            + IntroTiming.subtitleDelay
        let sp = clamp01((t - subtitleStart) / IntroTiming.subtitleDuration)
        let se = CGFloat(easeOutCubic(sp))
        subtitleLabel.alpha = se * 0.78
        subtitleLabel.transform = CGAffineTransform(translationX: 0, y: (1 - se) * 7)

        // 整体压暗、轻微模糊、缩小后退
        let rp = clamp01((t - IntroTiming.retreatStart) / IntroTiming.retreatDuration)
        guard rp > 0 else { return }

        let re = CGFloat(easeInOutCubic(rp))
        titleGroup.alpha = 1 - re
        let groupScale = 1 - 0.09 * re
        titleGroup.transform = CGAffineTransform(scaleX: groupScale, y: groupScale)

        for label in titleLabels {
            label.layer.shadowRadius = 10 + 12 * re
            label.layer.shadowOpacity = Float(0.95 * re + (1 - re) * 0.2)
        }
    }

    private func updateEye(_ t: CFTimeInterval) {
        let openP = clamp01((t - IntroTiming.eyeOpenStart) / IntroTiming.eyeOpenDuration)
        guard openP > 0 else { return }

        let openE = CGFloat(easeOutQuint(openP))
        var scaleY = max(0.001, openE)

        // 闭合
        let closeP = clamp01((t - IntroTiming.eyeCloseStart) / IntroTiming.eyeCloseDuration)
        if closeP > 0 {
            scaleY = max(0.001, openE * (1 - CGFloat(easeInCubic(closeP))))
        }

        eyeView.alpha = 1
        eyeView.transform = CGAffineTransform(scaleX: 1, y: scaleY)

        // 竖瞳左右缓慢扫视
        if t >= IntroTiming.saccadeStart && closeP < 1 {
            let local = t - IntroTiming.saccadeStart
            let maxOffset = eyeView.bounds.width * 0.052
            let phase = local * 1.35
            let wave = sin(phase) * 0.86 + sin(phase * 0.41 + 1.1) * 0.14
            eyeView.pupilOffset = CGFloat(wave) * maxOffset
            eyeView.lidTension = CGFloat(0.5 + 0.5 * sin(local * 0.85))
        } else {
            eyeView.pupilOffset = 0
        }
    }

    private func updateBlade(_ t: CFTimeInterval) {
        let p = clamp01((t - IntroTiming.bladeStart) / IntroTiming.bladeDuration)
        guard p > 0 else {
            bladeView.isHidden = true
            bladeView.progress = -1
            return
        }
        bladeView.isHidden = false
        bladeView.progress = CGFloat(easeInOutQuint(p))
    }

    // MARK: 素材

    private func gothicFont(size: CGFloat) -> UIFont {
        let candidates = ["STSongti-SC-Black", "STSongti-SC-Bold", "Songti SC", "STKaiti", "Kaiti SC"]
        for name in candidates {
            if let font = UIFont(name: name, size: size) {
                return font
            }
        }
        let base = UIFont.systemFont(ofSize: size, weight: .semibold)
        if let descriptor = base.fontDescriptor.withDesign(.serif) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }

    private func makeNoiseImage(size: CGSize) -> UIImage? {
        let width = max(1, Int(size.width.rounded()))
        let height = max(1, Int(size.height.rounded()))
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel

        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        var seed: UInt32 = 0x9E3779B9

        func nextRandom() -> UInt32 {
            seed ^= seed << 13
            seed ^= seed >> 17
            seed ^= seed << 5
            return seed
        }

        let tone: UInt32 = 205
        for index in stride(from: 0, to: pixels.count, by: bytesPerPixel) {
            let raw = nextRandom() & 0xFF
            let alpha = UInt32(Double(raw) * 0.10)          // 0…25
            let premultiplied = UInt8(min(255, Int(tone * alpha / 255)))
            pixels[index + 0] = premultiplied                // B
            pixels[index + 1] = premultiplied                // G
            pixels[index + 2] = UInt8(min(255, Int(215 * alpha / 255)))  // R（略暖）
            pixels[index + 3] = UInt8(alpha)                 // A
        }

        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else { return nil }

        return UIImage(cgImage: cgImage)
    }
}

// MARK: - 恶魔竖瞳

final class DemonEyeView: UIView {

    var pupilOffset: CGFloat = 0 {
        didSet {
            if abs(pupilOffset - oldValue) > 0.12 {
                setNeedsDisplay()
            }
        }
    }

    var lidTension: CGFloat = 0.5 {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
        layer.masksToBounds = false
    }

    private func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 2, h > 2 else { return }

        let centerY = h * 0.52
        let left = CGPoint(x: w * 0.012, y: centerY)
        let right = CGPoint(x: w * 0.988, y: centerY)

        let eyePath = UIBezierPath()
        eyePath.move(to: left)
        eyePath.addQuadCurve(to: right, controlPoint: CGPoint(x: w * 0.5, y: h * 0.02))
        eyePath.addQuadCurve(to: left, controlPoint: CGPoint(x: w * 0.5, y: h * 0.99))
        eyePath.close()

        // 眼底
        ctx.saveGState()
        eyePath.addClip()

        if let baseGradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x1B1B1B).cgColor, color(0x101010).cgColor, color(0x080808).cgColor] as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawLinearGradient(
                baseGradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: h),
                options: []
            )
        }

        drawIris(ctx, center: CGPoint(x: w * 0.5 + pupilOffset, y: centerY), radius: h * 0.78)
        drawEyelidFolds(ctx, eyePath: eyePath, width: w, height: h, centerY: centerY)
        drawInnerShadow(ctx, width: w, height: h)
        ctx.restoreGState()

        // 眼形轮廓：极细冷灰反光
        ctx.setLineWidth(0.9)
        ctx.setStrokeColor(color(0xC8C8D2, 0.16).cgColor)
        ctx.addPath(eyePath.cgPath)
        ctx.strokePath()

        // 外侧厚眼睑：在眼形上方压一层暗炭黑弧
        let lid = UIBezierPath()
        lid.move(to: CGPoint(x: w * 0.02, y: centerY - h * 0.06))
        lid.addQuadCurve(
            to: CGPoint(x: w * 0.98, y: centerY - h * 0.06),
            controlPoint: CGPoint(x: w * 0.5, y: -h * 0.46)
        )
        lid.addQuadCurve(
            to: CGPoint(x: w * 0.02, y: centerY - h * 0.06),
            controlPoint: CGPoint(x: w * 0.5, y: h * 0.02)
        )
        lid.close()
        ctx.setFillColor(color(0x0B0B0B, 0.96).cgColor)
        ctx.addPath(lid.cgPath)
        ctx.fillPath()

        let lowerLid = UIBezierPath()
        lowerLid.move(to: CGPoint(x: w * 0.02, y: centerY + h * 0.06))
        lowerLid.addQuadCurve(
            to: CGPoint(x: w * 0.98, y: centerY + h * 0.06),
            controlPoint: CGPoint(x: w * 0.5, y: h * 1.42)
        )
        lowerLid.addQuadCurve(
            to: CGPoint(x: w * 0.02, y: centerY + h * 0.06),
            controlPoint: CGPoint(x: w * 0.5, y: h * 0.99)
        )
        lowerLid.close()
        ctx.setFillColor(color(0x0B0B0B, 0.96).cgColor)
        ctx.addPath(lowerLid.cgPath)
        ctx.fillPath()
    }

    // MARK: 虹膜

    private func drawIris(_ ctx: CGContext, center: CGPoint, radius: CGFloat) {
        guard radius > 2 else { return }
        let irisRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        ctx.saveGState()
        ctx.addEllipse(in: irisRect)
        ctx.clip()

        // 暗血红径向渐变
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x1A0000).cgColor, color(0x2B0101).cgColor, color(0x4A0202).cgColor, color(0x6E0505).cgColor, color(0x330202).cgColor] as CFArray,
            locations: [0, 0.32, 0.6, 0.86, 1.0]
        ) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: radius,
                options: [.drawsAfterEndLocation]
            )
        }

        // 放射纹理
        let streaks = 84
        for i in 0..<streaks {
            let baseAngle = CGFloat(i) / CGFloat(streaks) * .pi * 2
            let jitter = CGFloat((i * 37) % 13) / 13 * 0.035
            let angle = baseAngle + jitter
            let inner = radius * (0.30 + CGFloat((i * 17) % 7) / 7 * 0.06)
            let outer = radius * (0.88 + CGFloat((i * 11) % 5) / 5 * 0.08)
            ctx.setStrokeColor(color(0x000000, i % 3 == 0 ? 0.20 : 0.10).cgColor)
            ctx.setLineWidth(max(0.7, radius * 0.011))
            ctx.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
            ctx.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
            ctx.strokePath()
        }

        // 瞳孔
        drawPupil(ctx, center: center, radius: radius)

        // 边缘暗环（limbal ring）
        if let ring = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x000000, 0).cgColor, color(0x000000, 0.55).cgColor, color(0x000000, 0.85).cgColor] as CFArray,
            locations: [0.0, 0.72, 1.0]
        ) {
            ctx.saveGState()
            ctx.addEllipse(in: irisRect)
            ctx.clip()
            ctx.drawRadialGradient(
                ring,
                startCenter: center,
                startRadius: radius * 0.62,
                endCenter: center,
                endRadius: radius,
                options: []
            )
            ctx.restoreGState()
        }

        // 高光
        let glint = CGRect(
            x: center.x - radius * 0.38,
            y: center.y - radius * 0.46,
            width: radius * 0.28,
            height: radius * 0.16
        )
        ctx.setFillColor(color(0xFFFFFF, 0.07).cgColor)
        ctx.fillEllipse(in: glint)
        ctx.setFillColor(color(0xFFFFFF, 0.12).cgColor)
        ctx.fillEllipse(in: CGRect(x: glint.minX + 1, y: glint.minY + 1, width: glint.width * 0.42, height: glint.height * 0.42))

        ctx.restoreGState()
    }

    private func drawPupil(_ ctx: CGContext, center: CGPoint, radius: CGFloat) {
        let halfWidth = radius * 0.15
        let halfHeight = radius * 0.80

        let pupil = UIBezierPath()
        pupil.move(to: CGPoint(x: center.x, y: center.y - halfHeight))
        pupil.addCurve(
            to: CGPoint(x: center.x, y: center.y + halfHeight),
            controlPoint1: CGPoint(x: center.x + halfWidth, y: center.y - halfHeight * 0.34),
            controlPoint2: CGPoint(x: center.x + halfWidth, y: center.y + halfHeight * 0.34)
        )
        pupil.addCurve(
            to: CGPoint(x: center.x, y: center.y - halfHeight),
            controlPoint1: CGPoint(x: center.x - halfWidth, y: center.y + halfHeight * 0.34),
            controlPoint2: CGPoint(x: center.x - halfWidth, y: center.y - halfHeight * 0.34)
        )
        pupil.close()

        ctx.saveGState()
        ctx.addPath(pupil.cgPath)
        ctx.clip()
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x000000).cgColor, color(0x0A0000).cgColor, color(0x000000).cgColor] as CFArray,
            locations: [0, 0.5, 1]
        ) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: center.x, y: center.y - halfHeight),
                end: CGPoint(x: center.x, y: center.y + halfHeight),
                options: []
            )
        }
        ctx.restoreGState()

        ctx.setStrokeColor(color(0x6E0505, 0.62).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(pupil.cgPath)
        ctx.strokePath()
    }

    // MARK: 眼睑褶皱

    private func drawEyelidFolds(_ ctx: CGContext, eyePath: UIBezierPath, width: CGFloat, height: CGFloat, centerY: CGFloat) {
        ctx.saveGState()
        eyePath.addClip()

        // 上眼睑三道褶
        for i in 0..<3 {
            let t = CGFloat(i)
            let controlY = height * (0.03 + 0.11 * t)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: width * 0.01, y: centerY - height * 0.02))
            path.addQuadCurve(
                to: CGPoint(x: width * 0.99, y: centerY - height * 0.02),
                controlPoint: CGPoint(x: width * 0.5, y: controlY)
            )
            ctx.setStrokeColor(color(0x0A0A0A, 0.50 - 0.12 * t).cgColor)
            ctx.setLineWidth(2.6 - 0.5 * t)
            ctx.addPath(path.cgPath)
            ctx.strokePath()

            // 极细冷灰反光
            path.apply(CGAffineTransform(translationX: 0, y: 1.6))
            ctx.setStrokeColor(color(0xB9BAC4, 0.055 - 0.012 * t).cgColor)
            ctx.setLineWidth(0.7)
            ctx.addPath(path.cgPath)
            ctx.strokePath()
        }

        // 下眼睑两道褶
        for i in 0..<2 {
            let t = CGFloat(i)
            let controlY = height * (0.99 - 0.09 * t)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: width * 0.02, y: centerY + height * 0.03))
            path.addQuadCurve(
                to: CGPoint(x: width * 0.98, y: centerY + height * 0.03),
                controlPoint: CGPoint(x: width * 0.5, y: controlY)
            )
            ctx.setStrokeColor(color(0x0A0A0A, 0.42 - 0.12 * t).cgColor)
            ctx.setLineWidth(2.2 - 0.5 * t)
            ctx.addPath(path.cgPath)
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private func drawInnerShadow(_ ctx: CGContext, width: CGFloat, height: CGFloat) {
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x000000, 0.72).cgColor, color(0x000000, 0.18).cgColor, color(0x000000, 0).cgColor] as CFArray,
            locations: [0, 0.45, 1]
        ) else { return }

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: width, height: height * 0.42))
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: 0, y: height * 0.42),
            options: []
        )
        ctx.restoreGState()
    }
}

// MARK: - 扫描光刃

final class ScanBladeView: UIView {

    /// 0…1 进度；< 0 表示未开始
    var progress: CGFloat = -1 {
        didSet { setNeedsDisplay() }
    }

    var startY: CGFloat = 0
    var endY: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
    }

    private func color(_ hex: UInt32, _ alpha: CGFloat) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    override func draw(_ rect: CGRect) {
        guard progress >= 0, let ctx = UIGraphicsGetCurrentContext() else { return }

        let width = bounds.width
        let height = bounds.height
        guard width > 1, height > 1 else { return }

        let y = startY + (endY - startY) * progress
        let trailLength: CGFloat = 165
        let trailTop = max(0, y - trailLength)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: trailTop, width: width, height: max(0, y - trailTop)))

        if y > trailTop,
           let trail = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x6E0505, 0.0).cgColor, color(0x6E0505, 0.055).cgColor, color(0x8B0B0B, 0.20).cgColor] as CFArray,
            locations: [0, 0.55, 1.0]
           ) {
            ctx.drawLinearGradient(
                trail,
                start: CGPoint(x: 0, y: trailTop),
                end: CGPoint(x: 0, y: y),
                options: []
            )
        }

        // 细密水平扫描切片线
        var lineY = trailTop
        var index = 0
        while lineY < y {
            let distance = (y - lineY) / max(1, trailLength)
            let alpha = 0.03 + 0.13 * CGFloat(pow(Double(distance), 2.2))
            ctx.setStrokeColor(color(0xB32020, alpha).cgColor)
            ctx.setLineWidth(0.55)
            ctx.move(to: CGPoint(x: 0, y: lineY))
            ctx.addLine(to: CGPoint(x: width, y: lineY))
            ctx.strokePath()
            lineY += index % 3 == 0 ? 5 : 4
            index += 1
        }
        ctx.restoreGState()

        // 光刃本体
        let bladeHeight: CGFloat = 2.6
        let bladeRect = CGRect(x: 0, y: y - bladeHeight / 2, width: width, height: bladeHeight)

        ctx.saveGState()
        ctx.setShadow(
            offset: .zero,
            blur: 16,
            color: color(0x9E0A0A, 0.85).cgColor
        )
        if let blade = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                color(0xB32020, 0.0).cgColor,
                color(0x8B0B0B, 0.55).cgColor,
                color(0xFFF4E8, 0.92).cgColor,
                color(0xE8E2D6, 1.0).cgColor,
                color(0x8B0B0B, 0.55).cgColor,
                color(0xB32020, 0.0).cgColor
            ] as CFArray,
            locations: [0, 0.28, 0.46, 0.52, 0.72, 1]
        ) {
            ctx.clip(to: bladeRect)
            ctx.drawLinearGradient(
                blade,
                start: CGPoint(x: 0, y: y),
                end: CGPoint(x: width, y: y),
                options: []
            )
        }
        ctx.restoreGState()

        // 刃口下的冷白余晖
        if let glow = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0xFFF4E8, 0.14).cgColor, color(0xFFF4E8, 0.0).cgColor] as CFArray,
            locations: [0, 1]
        ) {
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: y, width: width, height: 26))
            ctx.drawLinearGradient(
                glow,
                start: CGPoint(x: 0, y: y),
                end: CGPoint(x: 0, y: y + 26),
                options: []
            )
            ctx.restoreGState()
        }
    }
}
