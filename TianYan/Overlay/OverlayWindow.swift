//
//  OverlayWindow.swift
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  全屏透明 UIWindow，层级高于游戏；只有悬浮球与控制面板吃触摸，
//  其余区域一律返回 nil，事件穿透给下面的 App。
//
//  by可乐
//

#if JAILBREAK_OVERLAY

import UIKit

final class OverlayWindow: UIWindow {

    /// 只有这些视图（及其子视图）接收触摸，其它全部透传
    var interactiveViews: [UIView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        configure()
    }

    required init?(coder: NSCoder) {
        fatalError("OverlayWindow 不支持从 xib 加载")
    }

    private func configure() {
        backgroundColor = .clear
        windowLevel = UIWindow.Level(rawValue: 1_000_001)
        isOpaque = false
        rootViewController = OverlayRootViewController()
        isHidden = false
    }

    override var canBecomeKey: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        for host in interactiveViews where hit.isDescendant(of: host) {
            return hit
        }
        return nil
    }
}

final class OverlayRootViewController: UIViewController {

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func loadView() {
        let container = UIView()
        container.backgroundColor = .clear
        container.isOpaque = false
        view = container
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }
}

#endif
