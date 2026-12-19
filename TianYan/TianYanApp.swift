//
//  TianYanApp.swift
//  天眼 TianYan
//
//  by可乐
//

import SwiftUI

@main
struct TianYanApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState()
    @State private var introFinished = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                Theme.background.ignoresSafeArea()

                if introFinished {
                    ContentView()
                        .environmentObject(state)
                        .transition(.opacity)
                } else {
                    IntroView {
                        withAnimation(.easeInOut(duration: 0.42)) {
                            introFinished = true
                        }
                    }
                    .ignoresSafeArea()
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}
