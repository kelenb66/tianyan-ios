//
//  ContentView.swift
//  天眼 TianYan
//
//  根容器：黑底 + MainView，负责场景切换、PiP 兜底拉起、弹窗与颜色面板。
//  同时提供两个 UIKit 桥接：ReplayKit 广播选择器、画中画承载视图。
//
//  by可乐
//

import SwiftUI
import UIKit
import ReplayKit
import AVKit

struct ContentView: View {

    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            MainView()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .background {
                state.handleDidEnterBackground()
            }
        }
        .sheet(isPresented: $state.showColorSheet) {
            ColorSettingsView()
                .environmentObject(state)
        }
        .alert(
            state.alert?.title ?? "",
            isPresented: Binding(
                get: { state.alert != nil },
                set: { newValue in if !newValue { state.alert = nil } }
            ),
            presenting: state.alert
        ) { _ in
            Button("知道了", role: .cancel) { state.alert = nil }
        } message: { payload in
            Text(payload.message)
        }
    }
}

// MARK: - ReplayKit 广播选择器

/// 系统提供的“开始直播/录屏”选择器，点了才会真的启动 Broadcast 扩展。
struct BroadcastPickerView: UIViewRepresentable {

    var bundleID: String = "com.cola.tianyan.broadcast"

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
        picker.preferredExtension = bundleID
        picker.showsMicrophoneButton = false
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = bundleID
    }
}

// MARK: - 画中画承载视图

/// AVSampleBufferDisplayLayer 必须挂在一个真实可见的视图层级里，
/// PiP 才能从它取流；这里把控制器持有的 previewView 贴进来。
struct RadarHostView: UIViewRepresentable {

    let controller: PIPRadarController

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        container.clipsToBounds = true

        let preview = controller.previewView
        preview.frame = container.bounds
        preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(preview)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
