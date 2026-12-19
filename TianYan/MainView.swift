//
//  MainView.swift
//  天眼 TianYan
//
//  主界面：纯黑 #050505，冷灰文字 #d8d4cb，极简。
//  顶部“天眼 / by可乐”，中段状态板与操作按钮，末段权限引导。
//  by可乐
//

import SwiftUI
import UIKit

// MARK: - 主界面

struct MainView: View {

    @EnvironmentObject private var state: AppState

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                header
                statusBoard
                modePicker
                actionButtons

                if state.isRunning && state.mode == .pip {
                    broadcastRow
                        .transition(.opacity)
                }

                radarPreview
                quickColors
                guidance
                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 44)
        }
        .background(Theme.background)
        .animation(.easeInOut(duration: 0.25), value: state.isRunning)
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Text("天眼")
                    .font(Theme.serif(34, weight: .semibold))
                    .kerning(10)
                    .foregroundColor(Theme.bone)

                Text("TIANYAN · EVERY FRAME MATTERS")
                    .font(Theme.mono(8))
                    .kerning(2.8)
                    .foregroundColor(Theme.inkFaint)
            }

            Spacer(minLength: 8)

            Text("by可乐")
                .font(Theme.mono(11))
                .kerning(1.2)
                .foregroundColor(Theme.inkDim)
                .padding(.top, 8)
        }
    }

    // MARK: 状态板

    private var statusBoard: some View {
        VStack(spacing: 0) {
            StatusRow(title: "检测状态") {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 5, height: 5)
                    Text(state.statusLine)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.ink)
                }
            }

            Hairline()

            StatusRow(title: "目标数量") {
                HStack(spacing: 3) {
                    Text("\(state.targetCount)")
                        .font(Theme.mono(13, weight: .medium))
                        .foregroundColor(Theme.bone)
                    Text("/ 8")
                        .font(Theme.mono(9))
                        .foregroundColor(Theme.inkFaint)
                }
            }

            Hairline()

            StatusRow(title: "射线颜色") {
                HStack(spacing: 6) {
                    ColorChip(hex: state.rayHex)
                    Text(state.rayHex)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.ink)
                }
            }

            Hairline()

            StatusRow(title: "方框颜色") {
                HStack(spacing: 6) {
                    ColorChip(hex: state.boxHex)
                    Text(state.boxHex)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.ink)
                }
            }

            Hairline()

            StatusRow(title: "运行模式") {
                HStack(spacing: 6) {
                    Text(state.mode.badge)
                        .font(Theme.mono(9))
                        .kerning(1.4)
                        .foregroundColor(Color(hex: 0xB31818))
                    Text(state.mode.rawValue)
                        .font(Theme.mono(11))
                        .foregroundColor(Theme.ink)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Theme.panel)
        .overlay(
            Rectangle().stroke(Theme.hairline, lineWidth: 0.6)
        )
    }

    private var statusColor: Color {
        guard state.isRunning else { return Theme.inkFaint }
        return state.targetCount > 0 ? Color(hex: 0x39FF14) : Color(hex: 0xFFC400)
    }

    // MARK: 模式切换

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            MicroLabel(text: "RUN MODE")

            HStack(spacing: 8) {
                ForEach(AppState.RunMode.allCases) { item in
                    Button {
                        state.mode = item
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.badge)
                                .font(Theme.mono(10, weight: .medium))
                                .kerning(1.6)
                                .foregroundColor(state.mode == item ? Theme.bone : Theme.inkFaint)
                            Text(item.rawValue)
                                .font(Theme.mono(10))
                                .foregroundColor(state.mode == item ? Theme.ink : Theme.inkFaint)
                            Text(item.detail)
                                .font(Theme.mono(8))
                                .foregroundColor(Theme.inkFaint)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .background(state.mode == item ? Theme.panelRaised : Theme.panel.opacity(0.5))
                        .overlay(
                            Rectangle().stroke(
                                state.mode == item ? Color(hex: 0x6E0505).opacity(0.9) : Theme.hairline,
                                lineWidth: 0.8
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 操作按钮

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button("启动天眼") {
                state.startTianYan()
            }
            .buttonStyle(PrimaryButtonStyle())

            HStack(spacing: 10) {
                Button("停止天眼") {
                    state.stopTianYan()
                }
                .buttonStyle(GhostButtonStyle(accent: Theme.inkDim))
                .disabled(!state.isRunning)
                .opacity(state.isRunning ? 1 : 0.45)

                Button("颜色设置") {
                    state.showColorSheet = true
                }
                .buttonStyle(GhostButtonStyle(accent: Theme.ink))
            }
        }
    }

    // MARK: 录屏入口

    private var broadcastRow: some View {
        HStack(alignment: .center, spacing: 14) {
            BroadcastPickerView()
                .frame(width: 56, height: 56)
                .background(Theme.panel)
                .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 0.6))

            VStack(alignment: .leading, spacing: 5) {
                Text("启动系统录屏")
                    .font(Theme.mono(12, weight: .medium))
                    .foregroundColor(Theme.ink)
                Text("点左侧录屏按钮 → 选择「天眼」→ 开始直播。扩展开始跑检测后，上面的目标数量会跳动。")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Theme.panel.opacity(0.6))
        .overlay(Rectangle().stroke(Theme.hairlineSoft, lineWidth: 0.6))
    }

    // MARK: 雷达预览

    private var radarPreview: some View {
        VStack(alignment: .leading, spacing: 9) {
            MicroLabel(text: "PICTURE IN PICTURE PREVIEW")

            RadarHostView(controller: state.pip)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 0.6))

            Text("画中画内容与这里完全一致。切到别的 App 后，PiP 小窗会悬浮在屏幕一角持续显示方框与射线。")
                .font(Theme.mono(9))
                .foregroundColor(Theme.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 快捷配色

    private var quickColors: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                MicroLabel(text: "MARK COLORS")
                Spacer()
                Button {
                    state.showColorSheet = true
                } label: {
                    Text("全部设置 ›")
                        .font(Theme.mono(10))
                        .foregroundColor(Theme.inkDim)
                }
                .buttonStyle(.plain)
            }

            quickColorLine(
                title: "射线",
                hex: state.rayHex,
                presets: ColorSettings.rayPresets,
                onSelect: { state.setRay(hex: $0) }
            )

            quickColorLine(
                title: "方框",
                hex: state.boxHex,
                presets: ColorSettings.boxPresets,
                onSelect: { state.setBox(hex: $0) }
            )

            if state.targets.isEmpty == false {
                Text("当前 \(state.targets.count) 个目标正在被标记")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.inkFaint)
            }
        }
    }

    private func quickColorLine(
        title: String,
        hex: String,
        presets: [ColorSettings.Preset],
        onSelect: @escaping (String) -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(Theme.mono(10))
                .foregroundColor(Theme.inkDim)
                .frame(width: 30, alignment: .leading)

            HStack(spacing: 9) {
                ForEach(presets, id: \.hex) { preset in
                    Button {
                        onSelect(preset.hex)
                    } label: {
                        Circle()
                            .fill(Color(uiColor: UIColor(hexString: preset.hex) ?? .white))
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle().stroke(
                                    hex.uppercased() == preset.hex.uppercased()
                                        ? Theme.bone
                                        : Color.white.opacity(0.16),
                                    lineWidth: hex.uppercased() == preset.hex.uppercased() ? 1.2 : 0.5
                                )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: 权限引导

    private var guidance: some View {
        VStack(alignment: .leading, spacing: 11) {
            MicroLabel(text: "GUIDE")

            guideLine("01", "点「启动天眼」，在录屏面板里选择「天眼」并开始直播；首次会请求系统录屏授权。")
            guideLine("02", "画中画：设置 → 通用 → 画中画 → 打开「自动开启画中画」，并允许天眼使用画中画。")
            guideLine("03", "App Group：主 App 与 Broadcast 扩展必须共用 \(ColorSettings.appGroupID)，检测结果才能传出来。")
            guideLine("04", "越狱 / TrollStore：编译时加 -DJAILBREAK_OVERLAY，注入后才有悬浮球、控制面板与全屏 Canvas。")
        }
        .padding(14)
        .background(Theme.panel.opacity(0.55))
        .overlay(Rectangle().stroke(Theme.hairlineSoft, lineWidth: 0.6))
    }

    private func guideLine(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(index)
                .font(Theme.mono(9, weight: .medium))
                .foregroundColor(Color(hex: 0x8B1A1A))
                .frame(width: 18, alignment: .leading)
            Text(text)
                .font(Theme.mono(10))
                .foregroundColor(Theme.inkDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 页脚

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle()
                .fill(Theme.hairlineSoft)
                .frame(height: 0.6)

            HStack {
                Text("天眼 · TIANYAN")
                    .font(Theme.mono(8))
                    .kerning(2)
                Spacer()
                Text("by可乐")
                    .font(Theme.mono(10))
                    .kerning(1)
            }
            .foregroundColor(Theme.inkFaint)
        }
        .padding(.top, 6)
    }
}

// MARK: - 按钮样式

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.mono(14, weight: .medium))
            .kerning(2.4)
            .foregroundColor(Theme.bone)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Color(hex: 0x160303).opacity(configuration.isPressed ? 0.75 : 1))
            .overlay(
                Rectangle().stroke(Color(hex: 0x6E0505).opacity(0.95), lineWidth: 0.9)
            )
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 颜色设置面板

struct ColorSettingsView: View {

    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var rayInput = ""
    @State private var boxInput = ""

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    raySection
                    boxSection
                    switchSection
                    resetButton
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            rayInput = state.rayHex
            boxInput = state.boxHex
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("颜色设置")
                    .font(Theme.serif(24, weight: .semibold))
                    .kerning(4)
                    .foregroundColor(Theme.bone)
                Text("COLOR · MARK LAYER")
                    .font(Theme.mono(8))
                    .kerning(2.4)
                    .foregroundColor(Theme.inkFaint)
            }
            Spacer()
            Button("完成") { dismiss() }
                .font(Theme.mono(12))
                .foregroundColor(Theme.ink)
        }
    }

    private var raySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MicroLabel(text: "RAY · 射线")
            presetGrid(presets: ColorSettings.rayPresets, selected: state.rayHex) { hex in
                state.setRay(hex: hex)
                rayInput = hex
            }
            hexField(text: $rayInput) {
                state.setRay(hex: rayInput)
                rayInput = state.rayHex
            }
        }
    }

    private var boxSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            MicroLabel(text: "BOX · 方框")
            presetGrid(presets: ColorSettings.boxPresets, selected: state.boxHex) { hex in
                state.setBox(hex: hex)
                boxInput = hex
            }
            hexField(text: $boxInput) {
                state.setBox(hex: boxInput)
                boxInput = state.boxHex
            }
        }
    }

    private var switchSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            MicroLabel(text: "DISPLAY · 显示")

            toggleRow(title: "射线", isOn: Binding(
                get: { state.showRays },
                set: { state.showRays = $0; state.applyDisplayOptions() }
            ))
            toggleRow(title: "方框", isOn: Binding(
                get: { state.showBoxes },
                set: { state.showBoxes = $0; state.applyDisplayOptions() }
            ))
            toggleRow(title: "状态角标", isOn: Binding(
                get: { state.showStatus },
                set: { state.showStatus = $0; state.applyDisplayOptions() }
            ))
        }
    }

    private var resetButton: some View {
        Button("恢复默认配色") {
            state.resetColors()
            rayInput = state.rayHex
            boxInput = state.boxHex
        }
        .buttonStyle(GhostButtonStyle(accent: Theme.inkDim))
    }

    private var footer: some View {
        HStack {
            Text("天眼 · TIANYAN")
                .font(Theme.mono(8))
                .kerning(2)
            Spacer()
            Text("by可乐")
                .font(Theme.mono(10))
                .kerning(1)
        }
        .foregroundColor(Theme.inkFaint)
    }

    // MARK: 组件

    private func presetGrid(
        presets: [ColorSettings.Preset],
        selected: String,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
            ForEach(presets, id: \.hex) { preset in
                Button {
                    onSelect(preset.hex)
                } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(uiColor: UIColor(hexString: preset.hex) ?? .white))
                            .frame(height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 2)
                                    .stroke(
                                        selected.uppercased() == preset.hex.uppercased()
                                            ? Theme.bone
                                            : Color.white.opacity(0.14),
                                        lineWidth: selected.uppercased() == preset.hex.uppercased() ? 1.2 : 0.5
                                    )
                            )
                        Text(preset.name)
                            .font(Theme.mono(8))
                            .foregroundColor(Theme.inkFaint)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func hexField(text: Binding<String>, onApply: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            TextField("#RRGGBB", text: text)
                .font(Theme.mono(13))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .foregroundColor(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(Theme.panelRaised)
                .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 0.6))
                .onSubmit(onApply)

            Button("应用", action: onApply)
                .buttonStyle(GhostButtonStyle(accent: Theme.ink))
                .frame(width: 74)
        }
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(Theme.mono(11))
                .foregroundColor(Theme.ink)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: Color(hex: 0x6E0505)))
        }
        .padding(.vertical, 10)
    }
}
