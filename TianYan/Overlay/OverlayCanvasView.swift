//
//  OverlayCanvasView.swift
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  全屏 Canvas 层：实时绘制方框 + 射线 + 目标点。
//  本身完全穿透触摸，不拦截任何事件；颜色每次重绘都从 ColorSettings 现读，
//  面板里改色后下一帧即生效。
//
//  by可乐
//

#if JAILBREAK_OVERLAY

import UIKit

final class OverlayCanvasView: UIView {

    /// 归一化目标矩形（左上原点 0…1）
    var targets: [CGRect] = [] {
        didSet {
            if targets != oldValue { setNeedsDisplay() }
        }
    }

    var showRays: Bool = true { didSet { setNeedsDisplay() } }
    var showBoxes: Bool = true { didSet { setNeedsDisplay() } }
    var showStatus: Bool = true { didSet { setNeedsDisplay() } }

    var rayColor: UIColor = .red { didSet { setNeedsDisplay() } }
    var boxColor: UIColor = .white { didSet { setNeedsDisplay() } }

    /// 射线起点（归一化坐标），越狱层默认屏幕下沿中点
    var rayOrigin = CGPoint(x: 0.5, y: 1.0)
    var statusText: String = ""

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
        isUserInteractionEnabled = true
        contentMode = .redraw
        clipsToBounds = true
    }

    // 全穿透
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    // MARK: 绘制

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let width = bounds.width
        let height = bounds.height
        guard width > 1, height > 1 else { return }

        let origin = CGPoint(x: rayOrigin.x * width, y: rayOrigin.y * height)

        if showRays && !targets.isEmpty {
            ctx.setLineWidth(0.9)
            ctx.setStrokeColor(rayColor.withAlphaComponent(0.72).cgColor)
            for target in targets {
                let center = CGPoint(x: target.midX * width, y: target.midY * height)
                ctx.move(to: origin)
                ctx.addLine(to: center)
            }
            ctx.strokePath()

            // 起点标记：极小的十字
            ctx.setStrokeColor(rayColor.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(0.8)
            ctx.move(to: CGPoint(x: origin.x - 7, y: origin.y - 6))
            ctx.addLine(to: CGPoint(x: origin.x + 7, y: origin.y - 6))
            ctx.move(to: CGPoint(x: origin.x, y: origin.y - 10))
            ctx.addLine(to: CGPoint(x: origin.x, y: origin.y - 2))
            ctx.strokePath()
        }

        if showBoxes {
            for (index, target) in targets.enumerated() {
                let boxRect = CGRect(
                    x: target.minX * width,
                    y: target.minY * height,
                    width: target.width * width,
                    height: target.height * height
                )
                drawBox(ctx, rect: boxRect, color: boxColor)
                drawCenter(ctx, point: CGPoint(x: boxRect.midX, y: boxRect.midY), color: boxColor)

                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: 8, weight: .medium),
                    .foregroundColor: boxColor.withAlphaComponent(0.85)
                ]
                let label = NSAttributedString(string: "\(index + 1)", attributes: attributes)
                label.draw(at: CGPoint(x: boxRect.midX - 2.5, y: max(2, boxRect.minY - 11)))
            }
        }

        if showStatus {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 9, weight: .regular),
                .kern: 1.2,
                .foregroundColor: UIColor(red: 0.85, green: 0.83, blue: 0.79, alpha: 0.55)
            ]
            let head = statusText.isEmpty ? "天眼 · TIANYAN" : statusText
            NSAttributedString(string: head, attributes: attributes)
                .draw(at: CGPoint(x: 16, y: 18))

            NSAttributedString(
                string: "by可乐",
                attributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: 8, weight: .regular),
                    .foregroundColor: UIColor(white: 0.6, alpha: 0.4)
                ]
            ).draw(at: CGPoint(x: width - 52, y: 18))
        }
    }

    private func drawBox(_ ctx: CGContext, rect: CGRect, color: UIColor) {
        ctx.setStrokeColor(color.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1.1)
        ctx.stroke(rect)

        let length: CGFloat = max(5, min(10, min(rect.width, rect.height) * 0.32))
        ctx.setLineWidth(1.8)
        ctx.setStrokeColor(color.cgColor)

        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1)
        ]
        for (point, dx, dy) in corners {
            ctx.move(to: point)
            ctx.addLine(to: CGPoint(x: point.x + length * dx, y: point.y))
            ctx.move(to: point)
            ctx.addLine(to: CGPoint(x: point.x, y: point.y + length * dy))
        }
        ctx.strokePath()
    }

    private func drawCenter(_ ctx: CGContext, point: CGPoint, color: UIColor) {
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: point.x - 1.6, y: point.y - 1.6, width: 3.2, height: 3.2))
        ctx.setStrokeColor(color.withAlphaComponent(0.32).cgColor)
        ctx.setLineWidth(0.7)
        ctx.strokeEllipse(in: CGRect(x: point.x - 4.2, y: point.y - 4.2, width: 8.4, height: 8.4))
    }
}

#endif
