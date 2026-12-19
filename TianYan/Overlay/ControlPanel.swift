//
//  ControlPanel.swift
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  纯黑半透明圆角面板，细边框。
//  开关：射线 / 方框 / 状态；射线与方框各 6 个预设色 + 自定义 #RRGGBB。
//  可拖动，点右上角“—”收回悬浮球，底部固定 by可乐。
//
//  by可乐
//

#if JAILBREAK_OVERLAY

import UIKit

final class ControlPanel: UIView, UITextFieldDelegate {

    var onMinimize: (() -> Void)?
    var onSettingsChanged: (() -> Void)?

    // 版式常量
    private let panelWidth: CGFloat = 276
    private let inset: CGFloat = 14
    private let headerHeight: CGFloat = 44
    private let switchRowHeight: CGFloat = 42
    private let sectionHeight: CGFloat = 18
    private let swatchHeight: CGFloat = 34
    private let hexRowHeight: CGFloat = 38
    private let footerHeight: CGFloat = 32

    private let headerView = UIView()
    private let titleLabel = UILabel()
    private let minimizeButton = UIButton(type: .system)
    private let gripView = UIView()

    private var toggleRows: [(label: UILabel, toggle: UISwitch)] = []

    private let raySectionLabel = UILabel()
    private let boxSectionLabel = UILabel()

    private var rayButtons: [UIButton] = []
    private var boxButtons: [UIButton] = []

    private let rayField = UITextField()
    private let boxField = UITextField()
    private let rayApply = UIButton(type: .system)
    private let boxApply = UIButton(type: .system)

    private let footerLabel = UILabel()

    private let settings = ColorSettings.shared

    // MARK: 初始化

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 276, height: 442))
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = UIColor(white: 0.025, alpha: 0.9)
        layer.cornerRadius = 11
        layer.borderWidth = 0.8
        layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        layer.masksToBounds = true

        // 顶部
        headerView.backgroundColor = .clear
        addSubview(headerView)

        titleLabel.text = "天眼"
        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1)
        titleLabel.attributedText = NSAttributedString(
            string: "天眼",
            attributes: [
                .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
                .kern: 4,
                .foregroundColor: UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1)
            ]
        )
        headerView.addSubview(titleLabel)

        minimizeButton.setTitle("—", for: .normal)
        minimizeButton.setTitleColor(UIColor(white: 0.75, alpha: 1), for: .normal)
        minimizeButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        minimizeButton.addTarget(self, action: #selector(handleMinimize), for: .touchUpInside)
        headerView.addSubview(minimizeButton)

        gripView.backgroundColor = UIColor(white: 1, alpha: 0.14)
        gripView.layer.cornerRadius = 1
        headerView.addSubview(gripView)

        let headerPan = UIPanGestureRecognizer(target: self, action: #selector(handleHeaderPan(_:)))
        headerView.addGestureRecognizer(headerPan)

        // 开关
        addToggle(title: "射线", action: #selector(toggleRays(_:)))
        addToggle(title: "方框", action: #selector(toggleBoxes(_:)))
        addToggle(title: "状态角标", action: #selector(toggleStatus(_:)))

        // 颜色区
        configureSectionLabel(raySectionLabel, text: "射线颜色")
        addSubview(raySectionLabel)
        configureSectionLabel(boxSectionLabel, text: "方框颜色")
        addSubview(boxSectionLabel)

        rayButtons = buildSwatches(ColorSettings.rayPresets, action: #selector(handleRaySwatch(_:)))
        boxButtons = buildSwatches(ColorSettings.boxPresets, action: #selector(handleBoxSwatch(_:)))

        configureField(rayField)
        configureField(boxField)
        configureApply(rayApply, action: #selector(applyRayHex))
        configureApply(boxApply, action: #selector(applyBoxHex))

        addSubview(footerLabel)
        footerLabel.text = "by可乐"
        footerLabel.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        footerLabel.textColor = UIColor(white: 0.55, alpha: 1)
        footerLabel.textAlignment = .center

        reloadFromSettings()
    }

    private func addToggle(title: String, action: Selector) {
        let label = UILabel()
        label.text = title
        label.font = UIFont.systemFont(ofSize: 12)
        label.textColor = UIColor(red: 0.72, green: 0.71, blue: 0.68, alpha: 1)
        addSubview(label)

        let toggle = UISwitch()
        toggle.onTintColor = UIColor(red: 0.43, green: 0.03, blue: 0.03, alpha: 1)
        toggle.transform = CGAffineTransform(scaleX: 0.82, y: 0.82)
        toggle.addTarget(self, action: action, for: .valueChanged)
        addSubview(toggle)

        toggleRows.append((label, toggle))
    }

    private func configureSectionLabel(_ label: UILabel, text: String) {
        label.text = text
        label.font = UIFont.monospacedSystemFont(ofSize: 9, weight: .regular)
        label.textColor = UIColor(white: 0.45, alpha: 1)
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.monospacedSystemFont(ofSize: 9, weight: .regular),
                .kern: 1.4,
                .foregroundColor: UIColor(white: 0.45, alpha: 1)
            ]
        )
    }

    private func buildSwatches(_ presets: [ColorSettings.Preset], action: Selector) -> [UIButton] {
        var buttons: [UIButton] = []
        for preset in presets {
            let button = UIButton(type: .custom)
            button.backgroundColor = UIColor(hexString: preset.hex) ?? .white
            button.layer.cornerRadius = 2
            button.layer.borderWidth = 0.6
            button.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
            button.accessibilityLabel = preset.name
            button.addTarget(self, action: action, for: .touchUpInside)
            addSubview(button)
            buttons.append(button)
        }
        return buttons
    }

    private func configureField(_ field: UITextField) {
        field.backgroundColor = UIColor(white: 0.07, alpha: 1)
        field.layer.cornerRadius = 2
        field.layer.borderWidth = 0.6
        field.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
        field.textColor = UIColor(red: 0.85, green: 0.83, blue: 0.79, alpha: 1)
        field.font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        field.placeholder = "#RRGGBB"
        field.keyboardType = .asciiCapable
        field.autocapitalizationType = .allCharacters
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.delegate = self
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 1))
        field.leftViewMode = .always
        addSubview(field)
    }

    private func configureApply(_ button: UIButton, action: Selector) {
        button.setTitle("应用", for: .normal)
        button.setTitleColor(UIColor(red: 0.85, green: 0.83, blue: 0.79, alpha: 1), for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 11)
        button.layer.cornerRadius = 2
        button.layer.borderWidth = 0.7
        button.layer.borderColor = UIColor(white: 1, alpha: 0.18).cgColor
        button.addTarget(self, action: action, for: .touchUpInside)
        addSubview(button)
    }

    // MARK: 布局

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = panelWidth
        let innerWidth = width - inset * 2

        headerView.frame = CGRect(x: 0, y: 0, width: width, height: headerHeight)
        titleLabel.frame = CGRect(x: inset, y: 0, width: 140, height: headerHeight)
        minimizeButton.frame = CGRect(x: width - inset - 34, y: 0, width: 34, height: headerHeight)
        gripView.frame = CGRect(x: width / 2 - 13, y: headerHeight - 6, width: 26, height: 2)

        var y = headerHeight + 8
        for row in toggleRows {
            row.label.frame = CGRect(x: inset, y: y, width: 160, height: switchRowHeight)
            let toggleSize = CGSize(width: 51 * 0.82, height: 31 * 0.82)
            row.toggle.frame = CGRect(
                x: width - inset - toggleSize.width,
                y: y + (switchRowHeight - toggleSize.height) / 2,
                width: toggleSize.width,
                height: toggleSize.height
            )
            y += switchRowHeight
        }

        y += 6
        raySectionLabel.frame = CGRect(x: inset, y: y, width: innerWidth, height: sectionHeight)
        y += sectionHeight + 4

        let swatchSpacing: CGFloat = 7
        let swatchWidth = (innerWidth - swatchSpacing * 5) / 6
        for (index, button) in rayButtons.enumerated() {
            button.frame = CGRect(
                x: inset + CGFloat(index) * (swatchWidth + swatchSpacing),
                y: y,
                width: swatchWidth,
                height: swatchHeight
            )
        }
        y += swatchHeight + 8

        layoutHexRow(field: rayField, apply: rayApply, y: y, innerWidth: innerWidth)
        y += hexRowHeight + 10

        boxSectionLabel.frame = CGRect(x: inset, y: y, width: innerWidth, height: sectionHeight)
        y += sectionHeight + 4

        for (index, button) in boxButtons.enumerated() {
            button.frame = CGRect(
                x: inset + CGFloat(index) * (swatchWidth + swatchSpacing),
                y: y,
                width: swatchWidth,
                height: swatchHeight
            )
        }
        y += swatchHeight + 8

        layoutHexRow(field: boxField, apply: boxApply, y: y, innerWidth: innerWidth)
        y += hexRowHeight + 12

        footerLabel.frame = CGRect(x: 0, y: y, width: width, height: footerHeight)
        let totalHeight = y + footerHeight
        if abs(bounds.height - totalHeight) > 0.5 {
            let keepCenter = center
            bounds = CGRect(x: 0, y: 0, width: width, height: totalHeight)
            center = keepCenter
        }
    }

    private func layoutHexRow(field: UITextField, apply: UIButton, y: CGFloat, innerWidth: CGFloat) {
        let applyWidth: CGFloat = 54
        field.frame = CGRect(x: inset, y: y, width: innerWidth - applyWidth - 8, height: hexRowHeight)
        apply.frame = CGRect(x: inset + innerWidth - applyWidth, y: y, width: applyWidth, height: hexRowHeight)
    }

    // MARK: 拖动

    @objc private func handleHeaderPan(_ gesture: UIPanGestureRecognizer) {
        guard let host = superview else { return }
        let translation = gesture.translation(in: host)
        gesture.setTranslation(.zero, in: host)

        var center = CGPoint(x: center.x + translation.x, y: center.y + translation.y)
        let halfW = bounds.width / 2
        let halfH = bounds.height / 2
        center.x = min(max(halfW + 8, center.x), host.bounds.width - halfW - 8)
        center.y = min(max(halfH + 44, center.y), host.bounds.height - halfH - 24)
        self.center = center
    }

    // MARK: 动作

    @objc private func handleMinimize() {
        onMinimize?()
    }

    @objc private func toggleRays(_ sender: UISwitch) {
        settings.showRays = sender.isOn
        onSettingsChanged?()
    }

    @objc private func toggleBoxes(_ sender: UISwitch) {
        settings.showBoxes = sender.isOn
        onSettingsChanged?()
    }

    @objc private func toggleStatus(_ sender: UISwitch) {
        settings.showStatus = sender.isOn
        onSettingsChanged?()
    }

    @objc private func handleRaySwatch(_ sender: UIButton) {
        guard let index = rayButtons.firstIndex(of: sender) else { return }
        let hex = ColorSettings.rayPresets[index].hex
        settings.rayHex = hex
        rayField.text = hex
        updateSwatchSelection()
        onSettingsChanged?()
    }

    @objc private func handleBoxSwatch(_ sender: UIButton) {
        guard let index = boxButtons.firstIndex(of: sender) else { return }
        let hex = ColorSettings.boxPresets[index].hex
        settings.boxHex = hex
        boxField.text = hex
        updateSwatchSelection()
        onSettingsChanged?()
    }

    @objc private func applyRayHex() {
        guard let normalized = UIColor.normalizedHex(rayField.text ?? "") else {
            shake(rayField)
            return
        }
        settings.rayHex = normalized
        rayField.text = normalized
        updateSwatchSelection()
        onSettingsChanged?()
        rayField.resignFirstResponder()
    }

    @objc private func applyBoxHex() {
        guard let normalized = UIColor.normalizedHex(boxField.text ?? "") else {
            shake(boxField)
            return
        }
        settings.boxHex = normalized
        boxField.text = normalized
        updateSwatchSelection()
        onSettingsChanged?()
        boxField.resignFirstResponder()
    }

    private func shake(_ view: UIView) {
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [-5, 5, -3, 3, 0]
        animation.duration = 0.24
        view.layer.add(animation, forKey: "shake")
    }

    // MARK: 同步

    func reloadFromSettings() {
        toggleRows[0].toggle.isOn = settings.showRays
        toggleRows[1].toggle.isOn = settings.showBoxes
        toggleRows[2].toggle.isOn = settings.showStatus
        rayField.text = settings.rayHex
        boxField.text = settings.boxHex
        updateSwatchSelection()
    }

    private func updateSwatchSelection() {
        let ray = settings.rayHex.uppercased()
        for (index, button) in rayButtons.enumerated() where index < ColorSettings.rayPresets.count {
            let selected = ColorSettings.rayPresets[index].hex.uppercased() == ray
            button.layer.borderWidth = selected ? 1.6 : 0.6
            button.layer.borderColor = selected
                ? UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1).cgColor
                : UIColor(white: 1, alpha: 0.14).cgColor
        }

        let box = settings.boxHex.uppercased()
        for (index, button) in boxButtons.enumerated() where index < ColorSettings.boxPresets.count {
            let selected = ColorSettings.boxPresets[index].hex.uppercased() == box
            button.layer.borderWidth = selected ? 1.6 : 0.6
            button.layer.borderColor = selected
                ? UIColor(red: 0.90, green: 0.88, blue: 0.83, alpha: 1).cgColor
                : UIColor(white: 1, alpha: 0.14).cgColor
        }
    }

    // MARK: 显示 / 隐藏

    func show(animated: Bool) {
        isHidden = false
        guard animated else {
            alpha = 1
            transform = .identity
            return
        }
        alpha = 0
        transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
            self.alpha = 1
            self.transform = .identity
        }
    }

    func hide(animated: Bool, completion: (() -> Void)? = nil) {
        guard animated else {
            isHidden = true
            completion?()
            return
        }
        UIView.animate(withDuration: 0.16, animations: {
            self.alpha = 0
            self.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }, completion: { _ in
            self.isHidden = true
            self.alpha = 1
            self.transform = .identity
            completion?()
        })
    }

    // MARK: UITextFieldDelegate

    func textFieldDidBeginEditing(_ textField: UITextField) {
        // 输入需要窗口成为 key window
        window?.makeKey()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === rayField {
            applyRayHex()
        } else if textField === boxField {
            applyBoxHex()
        }
        return true
    }
}

#endif
