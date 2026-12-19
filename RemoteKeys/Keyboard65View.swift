import UIKit

/// Bàn phím 65% vẽ riêng: 5 hàng × 16 đơn vị, cụm mũi tên chữ T ở góc phải dưới,
/// cột Home / PgUp / PgDn / End bên phải. Chỉ báo phím đã bấm; Telex do Coordinator lo.
/// Có `hid` (Bluetooth): lướt trên phím để di chuột (phím gõ khi nhả tay), thanh dọc bên phải để cuộn.
final class Keyboard65View: UIInputView, UIInputViewAudioFeedback {
    enum Event {
        case text(Character), space, enter, tab, backspace, delete, nav(String), langChanged, switchKeyboard
    }

    var onEvent: ((Event) -> Void)?
    var vietnamese = true { didSet { refreshLabels() } }
    /// Chiều cao bàn phím; Coordinator đặt theo hướng màn hình.
    var preferredHeight: CGFloat = 260 {
        didSet { frame.size.height = preferredHeight; invalidateIntrinsicContentSize() }
    }

    weak var hid: BluetoothHID? { didSet { applyMouse() } }

    private var shift = false
    private var caps = false
    private let movePan = UIPanGestureRecognizer()
    private let strip = UIView()
    private var wheelRest: CGFloat = 0
    private let tick = UISelectionFeedbackGenerator()

    private enum Kind {
        case char(Character, Character) // thường, khi Shift
        case space, enter, tab, backspace, delete, shift, caps, lang, mode
        case nav(String, String) // key gửi đi, nhãn
    }

    private struct Spec {
        let kind: Kind
        let width: CGFloat
    }

    private static func chars(_ normal: String, _ shifted: String) -> [Spec] {
        zip(normal, shifted).map { Spec(kind: .char($0, $1), width: 1) }
    }

    /// Mỗi hàng cộng lại đúng 16 đơn vị.
    private static let layout: [[Spec]] = [
        chars("`1234567890-=", "~!@#$%^&*()_+")
            + [Spec(kind: .backspace, width: 2), Spec(kind: .nav("home", "Home"), width: 1)],
        [Spec(kind: .tab, width: 1.5)] + chars("qwertyuiop[]", "QWERTYUIOP{}")
            + [Spec(kind: .char("\\", "|"), width: 1.5), Spec(kind: .nav("pgup", "PgUp"), width: 1)],
        [Spec(kind: .caps, width: 1.75)] + chars("asdfghjkl;'", "ASDFGHJKL:\"")
            + [Spec(kind: .enter, width: 2.25), Spec(kind: .nav("pgdn", "PgDn"), width: 1)],
        [Spec(kind: .shift, width: 2.25)] + chars("zxcvbnm,./", "ZXCVBNM<>?")
            + [Spec(kind: .shift, width: 1.75), Spec(kind: .nav("up", "↑"), width: 1), Spec(kind: .nav("end", "End"), width: 1)],
        [Spec(kind: .mode, width: 1.5), Spec(kind: .lang, width: 1.5), Spec(kind: .space, width: 9),
         Spec(kind: .delete, width: 1), Spec(kind: .nav("left", "←"), width: 1),
         Spec(kind: .nav("down", "↓"), width: 1), Spec(kind: .nav("right", "→"), width: 1)],
    ]

    private static let arrowSymbols = ["left": "arrow.left", "right": "arrow.right", "up": "arrow.up", "down": "arrow.down"]
    /// Biểu tượng thay chữ khi bật "Chỉ hiện biểu tượng".
    private static let navIcons = ["home": "arrow.left.to.line", "end": "arrow.right.to.line",
                                   "pgup": "chevron.up.2", "pgdn": "chevron.down.2"]
    private static let keyColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white }
    private static let modColor = UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(white: 0.26, alpha: 1) : UIColor(red: 0.68, green: 0.70, blue: 0.74, alpha: 1)
    }

    private var keys: [[(Spec, RepeatButton)]] = []

    var enableInputClicksWhenVisible: Bool { true }

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 0, height: 260), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        keys = Self.layout.map { row in row.map { ($0, makeButton($0)) } }
        keys.joined().forEach { addSubview($0.1) }
        refreshLabels()

        movePan.addTarget(self, action: #selector(swipe(_:)))
        movePan.maximumNumberOfTouches = 1
        addGestureRecognizer(movePan)
        strip.backgroundColor = Self.modColor
        strip.layer.cornerRadius = 6
        let icon = UIImageView(image: UIImage(systemName: "arrow.up.and.down"))
        icon.tintColor = .secondaryLabel
        icon.translatesAutoresizingMaskIntoConstraints = false
        strip.addSubview(icon)
        NSLayoutConstraint.activate([icon.centerXAnchor.constraint(equalTo: strip.centerXAnchor),
                                     icon.centerYAnchor.constraint(equalTo: strip.centerYAnchor)])
        strip.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(scroll(_:))))
        strip.isAccessibilityElement = true
        strip.accessibilityLabel = tr("Thanh cuộn")
        addSubview(strip)
        applyMouse()
    }

    private static func flag(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    private func applyMouse() {
        let swipe = hid != nil && Self.flag("keyboardMouse")
        movePan.isEnabled = swipe
        keys.joined().forEach { $0.1.fireOnRelease = swipe } // lướt thì phím không gõ nhầm
        strip.isHidden = hid == nil || !Self.flag("scrollStrip")
        setNeedsLayout()
    }

    @objc private func swipe(_ g: UIPanGestureRecognizer) {
        hid?.pointer(g.translation(in: self), velocity: g.velocity(in: self))
        g.setTranslation(.zero, in: self)
    }

    /// Kéo xuống = nội dung đi xuống (cuộn lên), giống thanh cuộn cạnh trackpad.
    @objc private func scroll(_ g: UIPanGestureRecognizer) {
        strip.backgroundColor = g.state == .began || g.state == .changed ? .tintColor.withAlphaComponent(0.3) : Self.modColor
        wheelRest += g.translation(in: strip).y / 8
        g.setTranslation(.zero, in: strip)
        let w = Int(wheelRest)
        if w != 0 {
            wheelRest -= CGFloat(w)
            hid?.move(dx: 0, dy: 0, wheel: w)
            tick.selectionChanged()
        }
        if g.state == .ended || g.state == .cancelled { wheelRest = 0 }
    }

    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        g !== movePan || strip.isHidden || !strip.frame.insetBy(dx: -4, dy: 0).contains(g.location(in: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: preferredHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap: CGFloat = 5
        let s = safeAreaInsets
        var area = bounds.inset(by: UIEdgeInsets(top: 6, left: max(s.left, 4), bottom: max(s.bottom, 4), right: max(s.right, 4)))
        if !strip.isHidden {
            strip.frame = CGRect(x: area.maxX - 40, y: area.minY, width: 40, height: area.height)
            area.size.width -= 40 + gap
        }
        let rowHeight = (area.height - gap * 4) / 5
        let unit = (area.width + gap) / 16 // mỗi đơn vị gồm cả khe phía sau
        for (r, row) in keys.enumerated() {
            var x = area.minX
            let y = area.minY + CGFloat(r) * (rowHeight + gap)
            for (spec, button) in row {
                button.frame = CGRect(x: x, y: y, width: spec.width * unit - gap, height: rowHeight)
                x += spec.width * unit
            }
        }
    }

    private func makeButton(_ spec: Spec) -> RepeatButton {
        var config = UIButton.Configuration.filled()
        config.baseForegroundColor = .label
        config.background.cornerRadius = 6
        config.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2)
        config.titleLineBreakMode = .byClipping
        switch spec.kind {
        case .char, .space: config.baseBackgroundColor = Self.keyColor
        default: config.baseBackgroundColor = Self.modColor
        }
        let b = RepeatButton(configuration: config)
        switch spec.kind {
        case .backspace, .delete, .nav: b.repeats = true
        default: b.repeats = false
        }
        b.onFire = { [weak self] in self?.tap(spec.kind) }
        return b
    }

    private func refreshLabels() {
        let iconOnly = UserDefaults.standard.bool(forKey: "iconOnly")
        for (spec, b) in keys.joined() {
            var title: String?
            var symbol: String?
            var size: CGFloat = 13
            switch spec.kind {
            case .char(let n, let s):
                title = String(shown(n, s)); size = 20
            case .space:
                title = iconOnly ? nil : vietnamese ? tr("Tiếng Việt · Telex") : "English"
                b.accessibilityLabel = vietnamese ? tr("Tiếng Việt · Telex") : "English"
            case .enter: symbol = "return"; b.accessibilityLabel = tr("Enter")
            case .tab: symbol = "arrow.right.to.line"; b.accessibilityLabel = tr("Tab")
            case .backspace: symbol = "delete.left"; b.accessibilityLabel = tr("Xóa")
            case .delete: symbol = "delete.right"; b.accessibilityLabel = tr("Xóa phía sau")
            case .shift: symbol = shift ? "shift.fill" : "shift"; b.accessibilityLabel = tr("Shift")
            case .caps: symbol = caps ? "capslock.fill" : "capslock"; b.accessibilityLabel = tr("Caps Lock")
            case .lang: title = vietnamese ? "VI" : "EN"; size = 15
            case .mode: symbol = "keyboard.chevron.compact.down"; b.accessibilityLabel = tr("Bàn phím iOS")
            case .nav(let key, let label):
                if let s = Self.arrowSymbols[key] ?? (iconOnly ? Self.navIcons[key] : nil) { symbol = s }
                else { title = label; size = 12 }
                b.accessibilityLabel = label
            }
            b.configuration?.image = symbol.map { UIImage(systemName: $0) } ?? nil
            b.configuration?.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16)
            b.configuration?.attributedTitle = title.map {
                AttributedString($0, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: size)]))
            }
        }
    }

    /// Chữ cái theo Shift XOR Caps; ký hiệu chỉ theo Shift.
    private func shown(_ normal: Character, _ shifted: Character) -> Character {
        let up = normal.isLetter ? shift != caps : shift
        return up ? shifted : normal
    }

    private func tap(_ kind: Kind) {
        UIDevice.current.playInputClick()
        switch kind {
        case .char(let n, let s):
            onEvent?(.text(shown(n, s)))
            if shift { shift = false; refreshLabels() }
        case .space: onEvent?(.space)
        case .enter: onEvent?(.enter)
        case .tab: onEvent?(.tab)
        case .backspace: onEvent?(.backspace)
        case .delete: onEvent?(.delete)
        case .nav(let key, _): onEvent?(.nav(key))
        case .shift: shift.toggle(); refreshLabels()
        case .caps: caps.toggle(); shift = false; refreshLabels()
        case .lang: vietnamese.toggle(); refreshLabels(); onEvent?(.langChanged)
        case .mode: onEvent?(.switchKeyboard)
        }
    }
}
