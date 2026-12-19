//
//  AppDelegate.swift
//  天眼 TianYan
//
//  只负责三件事：屏幕方向锁定、状态栏隐藏、冷启动时给越狱模式预留挂载点。
//  by可乐
//

import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {

    /// 全局方向锁（主界面固定竖屏）
    static var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        #if JAILBREAK_OVERLAY
        // 以 App 形态运行（TrollStore 安装）时，点击“启动天眼 → 越狱悬浮层”会调用
        // OverlayLauncher。若本工程被编译成 dylib 注入到 SpringBoard / 目标 App，
        // 则由 Overlay/OverlayLoader.m 里的 constructor 自动拉起，这里无需重复启动。
        OverlayLauncher.shared.prepareIfNeeded()
        #endif
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        AppDelegate.orientationMask
    }
}
