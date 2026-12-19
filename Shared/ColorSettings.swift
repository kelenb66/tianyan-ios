//
//  ColorSettings.swift
//  天眼 TianYan
//
//  射线 / 方框颜色与显示开关的统一存取层。
//  App 主进程、ReplayKit Broadcast 扩展、越狱悬浮层（SpringBoard / 目标进程）
//  三方共享同一个 App Group 的 UserDefaults，改动任意一侧，其余进程下一次读取即刻生效。
//
//  by可乐
//

import Foundation
import UIKit

// MARK: - Hex 颜色工具

public extension UIColor {

    /// 支持 "#RRGGBB" / "RRGGBB" / "#RGB" / "#AARRGGBB"
    convenience init?(hexString: String) {
        var text = hexString.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if text.hasPrefix("#") { text.removeFirst() }
        if text.hasPrefix("0X") { text.removeFirst(2) }

        var value: UInt64 = 0
        guard Scanner(string: text).scanHexInt64(&value) else { return nil }

        switch text.count {
        case 3: // RGB
            let r = CGFloat((value & 0xF00) >> 8) / 15.0
            let g = CGFloat((value & 0x0F0) >> 4) / 15.0
            let b = CGFloat(value & 0x00F) / 15.0
            self.init(red: r, green: g, blue: b, alpha: 1)
        case 6: // RRGGBB
            self.init(
                red: CGFloat((value & 0xFF0000) >> 16) / 255.0,
                green: CGFloat((value & 0x00FF00) >> 8) / 255.0,
                blue: CGFloat(value & 0x0000FF) / 255.0,
                alpha: 1
            )
        case 8: // AARRGGBB
            self.init(
                red: CGFloat((value & 0x00FF0000) >> 16) / 255.0,
                green: CGFloat((value & 0x0000FF00) >> 8) / 255.0,
                blue: CGFloat(value & 0x000000FF) / 255.0,
                alpha: CGFloat((value & 0xFF000000) >> 24) / 255.0
            )
        default:
            return nil
        }
    }

    /// 输出 "#RRGGBB"
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return "#FFFFFF" }
        let ri = Int(round(max(0, min(1, r)) * 255))
        let gi = Int(round(max(0, min(1, g)) * 255))
        let bi = Int(round(max(0, min(1, b)) * 255))
        return String(format: "#%02X%02X%02X", ri, gi, bi)
    }

    /// 规范化用户输入，非法返回 nil
    static func normalizedHex(_ raw: String) -> String? {
        guard let color = UIColor(hexString: raw) else { return nil }
        return color.hexString
    }
}

// MARK: - 颜色设置

public final class ColorSettings {

    /// 必须与工程 entitlements 中的 App Group 完全一致
    public static let appGroupID = "group.com.cola.tianyan"

    public static let shared = ColorSettings()

    public enum Key {
        public static let ray = "ty.rayColor"
        public static let box = "ty.boxColor"
        public static let showRay = "ty.showRay"
        public static let showBox = "ty.showBox"
        public static let showStatus = "ty.showStatus"
        public static let rayLineWidth = "ty.rayWidth"
        public static let boxLineWidth = "ty.boxWidth"
    }

    public struct Preset {
        public let hex: String
        public let name: String
        public init(_ hex: String, _ name: String) {
            self.hex = hex
            self.name = name
        }
    }

    /// 射线：6 个预设色
    public static let rayPresets: [Preset] = [
        Preset("#FF2D2D", "血红"),
        Preset("#E6E0D4", "冷灰"),
        Preset("#39FF14", "荧光"),
        Preset("#00C2FF", "电蓝"),
        Preset("#FFC400", "琥珀"),
        Preset("#FF3BD4", "品红")
    ]

    /// 方框：6 个预设色
    public static let boxPresets: [Preset] = [
        Preset("#E6E0D4", "冷灰"),
        Preset("#FF2D2D", "血红"),
        Preset("#39FF14", "荧光"),
        Preset("#00C2FF", "电蓝"),
        Preset("#FFC400", "琥珀"),
        Preset("#FF3BD4", "品红")
    ]

    private let defaults: UserDefaults

    private init() {
        if let shared = UserDefaults(suiteName: ColorSettings.appGroupID) {
            defaults = shared
        } else {
            // App Group 未配置时退化为本地存储：App 与扩展将无法互通，
            // 但主 App 内的颜色面板依然可用。
            defaults = .standard
        }
        bootstrapDefaultsIfNeeded()
    }

    private func bootstrapDefaultsIfNeeded() {
        if defaults.object(forKey: Key.ray) == nil { defaults.set("#FF2D2D", forKey: Key.ray) }
        if defaults.object(forKey: Key.box) == nil { defaults.set("#E6E0D4", forKey: Key.box) }
        if defaults.object(forKey: Key.showRay) == nil { defaults.set(true, forKey: Key.showRay) }
        if defaults.object(forKey: Key.showBox) == nil { defaults.set(true, forKey: Key.showBox) }
        if defaults.object(forKey: Key.showStatus) == nil { defaults.set(true, forKey: Key.showStatus) }
        if defaults.object(forKey: Key.rayLineWidth) == nil { defaults.set(1.2, forKey: Key.rayLineWidth) }
        if defaults.object(forKey: Key.boxLineWidth) == nil { defaults.set(1.4, forKey: Key.boxLineWidth) }
    }

    // MARK: 射线

    public var rayHex: String {
        get { (defaults.string(forKey: Key.ray) ?? "#FF2D2D").uppercased() }
        set {
            guard let normalized = UIColor.normalizedHex(newValue) else { return }
            defaults.set(normalized, forKey: Key.ray)
        }
    }

    public var rayColor: UIColor {
        UIColor(hexString: rayHex) ?? .red
    }

    // MARK: 方框

    public var boxHex: String {
        get { (defaults.string(forKey: Key.box) ?? "#E6E0D4").uppercased() }
        set {
            guard let normalized = UIColor.normalizedHex(newValue) else { return }
            defaults.set(normalized, forKey: Key.box)
        }
    }

    public var boxColor: UIColor {
        UIColor(hexString: boxHex) ?? .white
    }

    // MARK: 开关

    public var showRays: Bool {
        get { defaults.object(forKey: Key.showRay) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.showRay) }
    }

    public var showBoxes: Bool {
        get { defaults.object(forKey: Key.showBox) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.showBox) }
    }

    public var showStatus: Bool {
        get { defaults.object(forKey: Key.showStatus) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.showStatus) }
    }

    // MARK: 线宽

    public var rayLineWidth: CGFloat {
        get { CGFloat(defaults.double(forKey: Key.rayLineWidth)) }
        set { defaults.set(Double(max(0.5, min(4, newValue))), forKey: Key.rayLineWidth) }
    }

    public var boxLineWidth: CGFloat {
        get { CGFloat(defaults.double(forKey: Key.boxLineWidth)) }
        set { defaults.set(Double(max(0.5, min(4, newValue))), forKey: Key.boxLineWidth) }
    }

    /// 恢复出厂
    public func reset() {
        rayHex = "#FF2D2D"
        boxHex = "#E6E0D4"
        showRays = true
        showBoxes = true
        showStatus = true
        rayLineWidth = 1.2
        boxLineWidth = 1.4
    }
}
