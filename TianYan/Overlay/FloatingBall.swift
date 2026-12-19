//
//  FloatingBall.swift
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  小圆形暗黑球，中心一枚暗红竖瞳。可全屏拖动，松手吸附到左右边缘；
//  轻点展开 / 收起控制面板。
//
//  by可乐
//

#if JAILBREAK_OVERLAY

import UIKit

final class FloatingBall: UIView {

    var onTap: (() -> Void)?
    /// 拖动结束回调（带吸附后的中心点）
    var onSnap: ((CGPoint) -> Void)?

    private let glowLayer = CAShapeLayer()
    private var isDragging = false

    private let ballSize: CGFloat = 56

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        layer.masksToBounds = false

        glowLayer.fillColor = UIColor.clear.cgColor
        glowLayer.strokeColor = UIColor(red: 0.43, green: 0.03, blue: 0.03, alpha: 0.55).cgColor
        glowLayer.lineWidth = 1
        glowLayer.shadowColor = UIColor(red: 0.55, green: 0.04, blue: 0.04, alpha: 1).cgColor
        glowLayer.shadowRadius = 8
        glowLayer.shadowOpacity = 0.8
        glowLayer.shadowOffset = .zero
        layer.addSublayer(glowLayer)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != CGSize(width: ballSize, height: ballSize) {
            bounds = CGRect(x: 0, y: 0, width: ballSize, height: ballSize)
        }
        layer.cornerRadius = bounds.width / 2
        glowLayer.path = UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).cgPath
        glowLayer.frame = bounds
        setNeedsDisplay()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 0.35
        pulse.toValue = 0.85
        pulse.duration = 2.6
        pulse.autoreverses = true
        pulse.repeatCount = .greatestFiniteMagnitude
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glowLayer.add(pulse, forKey: "pulse")
    }

    // MARK: 绘制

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
        let size = bounds.size
        guard size.width > 4 else { return }

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - 1
        let discRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        // 暗黑底盘
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x1E1E1E).cgColor, color(0x0B0B0B).cgColor, color(0x020202).cgColor] as CFArray,
            locations: [0, 0.62, 1]
        ) {
            ctx.saveGState()
            ctx.addEllipse(in: discRect)
            ctx.clip()
            ctx.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: center.x - radius * 0.32, y: center.y - radius * 0.36),
                startRadius: 0,
                endCenter: center,
                endRadius: radius * 1.3,
                options: [.drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }

        // 外圈冷灰细边
        ctx.setStrokeColor(color(0xE6E0D4, 0.18).cgColor)
        ctx.setLineWidth(0.8)
        ctx.strokeEllipse(in: discRect)

        // 眼形
        let eyeWidth = radius * 1.30
        let eyeHeight = radius * 0.86
        let eyeRect = CGRect(x: center.x - eyeWidth / 2, y: center.y - eyeHeight / 2, width: eyeWidth, height: eyeHeight)
        let eye = UIBezierPath()
        eye.move(to: CGPoint(x: eyeRect.minX, y: eyeRect.midY))
        eye.addQuadCurve(to: CGPoint(x: eyeRect.maxX, y: eyeRect.midY), controlPoint: CGPoint(x: eyeRect.midX, y: eyeRect.minY))
        eye.addQuadCurve(to: CGPoint(x: eyeRect.minX, y: eyeRect.midY), controlPoint: CGPoint(x: eyeRect.midX, y: eyeRect.maxY))
        eye.close()

        ctx.saveGState()
        eye.addClip()

        // 虹膜
        let irisRadius = eyeHeight * 0.62
        let irisCenter = CGPoint(x: center.x, y: center.y)
        if let iris = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [color(0x1A0000).cgColor, color(0x4A0202).cgColor, color(0x7A0606).cgColor, color(0x2A0101).cgColor] as CFArray,
            locations: [0, 0.5, 0.85, 1]
        ) {
            ctx.drawRadialGradient(
                iris,
                startCenter: irisCenter,
                startRadius: 0,
                endCenter: irisCenter,
                endRadius: irisRadius,
                options: []
            )
        }

        // 竖瞳
        let halfW = irisRadius * 0.19
        let halfH = irisRadius * 0.95
        let pupil = UIBezierPath()
        pupil.move(to: CGPoint(x: irisCenter.x, y: irisCenter.y - halfH))
        pupil.addCurve(
            to: CGPoint(x: irisCenter.x, y: irisCenter.y + halfH),
            controlPoint1: CGPoint(x: irisCenter.x + halfW, y: irisCenter.y - halfH * 0.3),
            controlPoint2: CGPoint(x: irisCenter.x + halfW, y: irisCenter.y + halfH * 0.3)
        )
        pupil.addCurve(
            to: CGPoint(x: irisCenter.x, y: irisCenter.y - halfH),
            controlPoint1: CGPoint(x: irisCenter.x - halfW, y: irisCenter.y + halfH * 0.3),
            controlPoint2: CGPoint(x: irisCenter.x - halfW, y: irisCenter.y - halfH * 0.3)
        )
        pupil.close()
        ctx.setFillColor(UIColor.black.cgColor)
        ctx.addPath(pupil.cgPath)
        ctx.fillPath()

        ctx.restoreGState()

        // 眼形描边
        ctx.setStrokeColor(color(0xC9CBD4, 0.22).cgColor)
        ctx.setLineWidth(0.7)
        ctx.addPath(eye.cgPath)
        ctx.strokePath()
    }

    // MARK: 手势

    @objc private func handleTap() {
        guard !isDragging else { return }
        onTap?()
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let host = superview else { return }

        switch gesture.state {
        case .began:
            isDragging = false
            host.bringSubviewToFront(self)

        case .changed:
            let translation = gesture.translation(in: host)
            if abs(translation.x) > 2 || abs(translation.y) > 2 { isDragging = true }
            var center = CGPoint(x: center.x + translation.x, y: center.y + translation.y)
            gesture.setTranslation(.zero, in: host)

            let half = bounds.width / 2
            let minX = half + 6
            let maxX = host.bounds.width - half - 6
            let minY = half + 48
            let maxY = host.bounds.height - half - 30
            center.x = min(max(minX, center.x), max(minX, maxX))
            center.y = min(max(minY, center.y), max(minY, maxY))
            self.center = center

        case .ended, .cancelled, .failed:
            snapToEdge()
            isDragging = false

        default:
            break
        }
    }

    private func snapToEdge() {
        guard let host = superview else { return }
        let half = bounds.width / 2
        let leftX = half + 6
        let rightX = host.bounds.width - half - 6
        let targetX = center.x < host.bounds.width / 2 ? leftX : rightX

        UIView.animate(
            withDuration: 0.34,
            delay: 0,
            usingSpringWithDamping: 0.78,
            initialSpringVelocity: 0.5,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            self.center.x = targetX
        } completion: { _ in
            self.onSnap?(self.center)
        }
    }
}

#endif
