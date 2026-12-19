//
//  Theme.swift
//  天眼 TianYan
//
//  纯黑 + 冷灰的极简视觉常量。作者 by可乐
//

import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex & 0xFF0000) >> 16) / 255.0
        let g = Double((hex & 0x00FF00) >> 8) / 255.0
        let b = Double(hex & 0x0000FF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum Theme {

    // MARK: 色板

    static let background = Color(hex: 0x050505)
    static let panel = Color(hex: 0x0B0B0B)
    static let panelRaised = Color(hex: 0x101010)

    /// 冷灰正文 #d8d4cb
    static let ink = Color(hex: 0xD8D4CB)
    /// 骨白标题 #e6e0d4
    static let bone = Color(hex: 0xE6E0D4)
    /// 次级说明
    static let inkDim = Color(hex: 0x8A877F)
    /// 更弱
    static let inkFaint = Color(hex: 0x5A574F)

    /// 暗血红
    static let blood = Color(hex: 0x6E0505)
    static let bloodDeep = Color(hex: 0x2A0101)

    static let hairline = Color.white.opacity(0.12)
    static let hairlineSoft = Color.white.opacity(0.06)

    // MARK: 字体

    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - 通用小控件

/// 极细分隔线
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairlineSoft)
            .frame(height: 0.6)
    }
}

/// 小标签：字距拉大 + 冷灰
struct MicroLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.mono(9))
            .kerning(2.0)
            .foregroundColor(Theme.inkFaint)
    }
}

/// 描边按钮
struct GhostButtonStyle: ButtonStyle {
    var accent: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(13))
            .kerning(1.2)
            .foregroundColor(accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(configuration.isPressed ? Color.white.opacity(0.06) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .stroke(accent.opacity(configuration.isPressed ? 0.35 : 0.55), lineWidth: 0.8)
            )
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 状态行：左标题，右侧值（右侧可带色块）
struct StatusRow<Value: View>: View {
    let title: String
    @ViewBuilder var value: () -> Value

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(Theme.mono(11))
                .kerning(1.4)
                .foregroundColor(Theme.inkDim)
            Spacer(minLength: 8)
            value()
        }
        .padding(.vertical, 7)
    }
}

/// 色块
struct ColorChip: View {
    let hex: String
    var size: CGFloat = 10

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(Color(uiColor: UIColor(hexString: hex) ?? .white))
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 1)
                    .stroke(Color.white.opacity(0.25), lineWidth: 0.5)
            )
    }
}
