import SwiftUI
import UIKit

/// Ô gõ. Dọc: bàn phím iOS + thanh mũi tên phía trên. Ngang: bàn phím 65% có Telex.
/// Mỗi thay đổi gửi đi một Delta so với lần trước.
struct Dictated { var token = 0, text = "" }

/// Công tắc trong Cài đặt, mặc định bật khi chưa chỉnh lần nào.
func userFlag(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

struct TypingView: UIViewRepresentable {
    let onDelta: (Delta) -> Void
    let hid: BluetoothHID
    /// Tăng giá trị này để xóa hết chữ trong ô, cả chữ đã gửi sang máy kia.
    let clearAllToken: Int
    /// Phím mũi tên bấm từ SwiftUI (ô gõ ẩn): id đổi thì gửi key một lần.
    let nav: (id: Int, key: String)
    /// Xoay ngang thì tự dùng bàn phím 65%.
    let landscape: Bool
    /// Chế độ Bluetooth gửi mã phím thô: chỉ bàn phím ASCII, tắt Telex trong app (máy kia tự bỏ dấu).
    let bluetooth: Bool
    /// Bật: gửi Enter xong thì xóa ô gõ bên này (chữ đã gửi sang máy kia giữ nguyên).
    let clearOnEnter: Bool
    /// Chữ từ giọng nói; đổi token thì chèn vào ô và gửi đi.
    let dictated: Dictated
    /// Nút mic trên thanh mũi tên: true khi chạm, false khi nhả.
    let onMic: (Bool) -> Void
    /// Bàn phím đang hiện. Ẩn đi thì trackpad chiếm thêm chỗ; chạm vào ô gõ là hiện lại.
    @Binding var keyboardShown: Bool
    /// Đang mở sheet (Cài đặt…): tạm cất bàn phím, không thì nó hiện đè lên sheet.
    let sheetOpen: Bool
    /// Báo ra ngoài đang dùng bàn phím 65% (không có thanh mũi tên).
    @Binding var using65: Bool

    func makeCoordinator() -> Coordinator { Coordinator(onDelta: onDelta) }

    func makeUIView(context: Context) -> BackspaceTextView {
        let v = BackspaceTextView()
        v.font = .preferredFont(forTextStyle: .title2)
        v.adjustsFontForContentSizeCategory = true
        v.backgroundColor = .clear
        let c = context.coordinator
        v.delegate = c
        c.textView = v
        c.hid = hid
        c.onMic = onMic
        c.onKeyboard65 = { [$using65] on in DispatchQueue.main.async { $using65.wrappedValue = on } }
        c.clearAllToken = clearAllToken
        c.navId = nav.id
        c.landscape = landscape
        c.setBluetooth(bluetooth)
        c.clearOnEnter = clearOnEnter
        c.dictatedToken = dictated.token // view dựng lại (.id) không chèn lại chữ cũ
        // Ô trống mà bấm xóa thì UITextView không báo thay đổi: tự gửi 1 lần xóa.
        v.onEmptyBackspace = { [weak c] in c?.emit(Delta(del: 1, ins: "")) }
        c.useKeyboard65(landscape)
        c.onFocus = { [$keyboardShown] in $keyboardShown.wrappedValue = $0 }
        syncKeyboard(v, context.coordinator)
        return v
    }

    func updateUIView(_ v: BackspaceTextView, context: Context) {
        let c = context.coordinator
        if c.navId != nav.id {
            c.navId = nav.id
            c.press(nav.key)
        }
        if c.clearAllToken != clearAllToken {
            c.clearAllToken = clearAllToken
            c.clearAll()
        }
        if c.bluetooth != bluetooth { c.setBluetooth(bluetooth) }
        c.clearOnEnter = clearOnEnter
        if c.dictatedToken != dictated.token {
            c.dictatedToken = dictated.token
            c.insert(dictated.text)
        }
        if c.landscape != landscape {
            c.landscape = landscape
            c.useKeyboard65(landscape)
        }
        syncKeyboard(v, context.coordinator)
    }

    private func syncKeyboard(_ v: BackspaceTextView, _ c: Coordinator) {
        let shown = $keyboardShown, sheetOpen = sheetOpen
        DispatchQueue.main.async { // đọc giá trị lúc chạy, không dùng giá trị cũ đã chụp
            let want = shown.wrappedValue && !sheetOpen
            guard v.window != nil, want != v.isFirstResponder else { return }
            c.quiet = sheetOpen // cất tạm vì sheet: giữ nguyên keyboardShown để đóng sheet thì hiện lại
            _ = want ? v.becomeFirstResponder() : v.resignFirstResponder()
            c.quiet = false
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let onDelta: (Delta) -> Void
        weak var textView: BackspaceTextView?
        /// Chữ máy nhận đã có từ lần reset gần nhất, ngay trước con trỏ.
        var sent = ""
        var clearAllToken = 0
        var navId = 0
        var dictatedToken = 0
        var hid: BluetoothHID?
        var onMic: ((Bool) -> Void)?
        var onKeyboard65: ((Bool) -> Void)?
        var landscape = false
        private(set) var bluetooth = false
        var clearOnEnter = false
        var onFocus: ((Bool) -> Void)?

        /// Bỏ mục AutoFill (Danh bạ, Mật khẩu…): chạm vào ô trống là iOS bật bong bóng đè lên thanh trên.
        func textView(_ tv: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            let kept = suggestedActions.filter { ($0 as? UIMenu)?.identifier != .autoFill }
            return kept.isEmpty ? nil : UIMenu(children: kept)
        }

        func textViewDidBeginEditing(_ tv: UITextView) { onFocus?(true) }
        func textViewDidEndEditing(_ tv: UITextView) { if !quiet { onFocus?(false) } }
        var quiet = false
        private var telex = Telex()
        private lazy var keyboard65: Keyboard65View = {
            let k = Keyboard65View()
            k.onEvent = { [weak self] in self?.handle($0) }
            return k
        }()
        private lazy var mouseBar: UIView = makeMouseBar()

        init(onDelta: @escaping (Delta) -> Void) { self.onDelta = onDelta }

        // MARK: Bàn phím iOS

        func textViewDidChange(_ tv: UITextView) {
            (tv as? BackspaceTextView)?.refreshPlaceholder()
            guard tv.markedTextRange == nil else { return } // đang soạn (IME), chờ chốt
            let d = diff(old: sent, new: tv.text)
            sent = tv.text
            onDelta(d)
            if clearOnEnter, d.ins.hasSuffix("\n") { resetBuffer() }
        }

        // MARK: Gửi

        /// Áp Delta lên ô gõ bên này cho khớp rồi gửi đi.
        func emit(_ d: Delta) {
            guard let tv = textView else { return }
            tv.text = String(tv.text.dropLast(d.del)) + d.ins
            sent = tv.text
            onDelta(d)
        }

        /// Chèn cả đoạn (giọng nói), cách chữ trước một dấu cách.
        func insert(_ text: String) {
            telex.reset()
            let gap = sent.last.map { $0.isWhitespace ? "" : " " } ?? ""
            emit(Delta(del: 0, ins: gap + text))
        }

        /// Xóa hết chữ đã gõ trong ô, máy kia cũng xóa theo.
        func clearAll() {
            telex.reset()
            if !sent.isEmpty { emit(Delta(del: sent.count, ins: "")) }
        }

        /// Con trỏ bên nhận sắp rời chỗ cũ: bắt đầu buffer mới để diff không xóa nhầm chữ ở vị trí mới.
        func resetBuffer() {
            textView?.text = ""
            sent = ""
            telex.reset()
        }

        func press(_ key: String) {
            resetBuffer()
            onDelta(Delta(del: 0, ins: "", key: key))
        }

        // MARK: Đổi bàn phím

        func setBluetooth(_ on: Bool) {
            bluetooth = on
            textView?.placeholder.text = UserDefaults.standard.bool(forKey: "iconOnly") ? "" : tr(on ? "Gõ ở đây" : "Gõ ở đây, chữ hiện bên máy nhận")
            keyboard65.vietnamese = !on
            textView?.keyboardType = on ? .asciiCapable : .default
            textView?.autocorrectionType = on ? .no : .default
            resetBuffer()
            useKeyboard65(textView?.inputView === keyboard65)
        }

        func useKeyboard65(_ on: Bool) {
            guard let tv = textView else { return }
            telex.reset()
            onKeyboard65?(on)
            if on {
                let screen = tv.window?.windowScene?.screen.bounds.size ?? CGSize(width: 393, height: 852)
                // Một chiều cao cho cả Wi-Fi và Bluetooth: iOS không đo lại bàn phím đang mở khi đổi chế độ,
                // nên chiều cao khác nhau làm hàng nút chuột (Bluetooth) đè lên ô gõ.
                // Ô gõ ẩn thì bàn phím cao lên lấp chỗ trống (chỉ đổi trong Cài đặt, lúc bàn phím đã đóng).
                keyboard65.preferredHeight = landscape ? min(screen.width, screen.height) * (userFlag("showField") ? 0.54 : 0.68) : 270
                keyboard65.hid = bluetooth ? hid : nil
                tv.inputView = keyboard65
                tv.inputAccessoryView = bluetooth ? mouseBar : nil
            } else {
                tv.inputView = nil
                tv.inputAccessoryView = makeNavBar() // dựng lại: nút đa nhiệm theo chế độ Bluetooth
            }
            tv.reloadInputViews()
        }

        // MARK: Bàn phím 65%

        private func handle(_ e: Keyboard65View.Event) {
            switch e {
            case .text(let ch):
                if keyboard65.vietnamese, !bluetooth, ch.isASCII, ch.isLetter {
                    let old = telex.text
                    telex.type(ch)
                    emit(diff(old: old, new: telex.text))
                } else {
                    telex.reset()
                    emit(Delta(del: 0, ins: String(ch)))
                }
            case .space: telex.reset(); emit(Delta(del: 0, ins: " "))
            case .enter:
                telex.reset()
                emit(Delta(del: 0, ins: "\n"))
                if clearOnEnter { resetBuffer() }
            case .tab: telex.reset(); emit(Delta(del: 0, ins: "\t"))
            case .backspace:
                let old = telex.text
                emit(telex.backspace() ? diff(old: old, new: telex.text) : Delta(del: 1, ins: ""))
            case .delete: press("delete")
            case .nav(let key): press(key)
            case .langChanged: telex.reset()
            case .dismiss: _ = textView?.resignFirstResponder()
            }
        }

        // MARK: Nút chuột trên bàn phím 65%

        /// Chuột trái | Chuột phải. Nhấn = nhấn nút, nhả = nhả: giữ nút này rồi lướt bàn phím là kéo thả.
        private func makeMouseBar() -> UIView {
            let iconOnly = UserDefaults.standard.bool(forKey: "iconOnly")
            let haptic = UIImpactFeedbackGenerator(style: .light)
            func button(_ label: String, _ symbol: String, _ id: UInt8) -> UIButton {
                let b = UIButton(configuration: .gray())
                b.configuration?.image = UIImage(systemName: symbol)
                b.configuration?.title = iconOnly ? nil : tr(label)
                b.configuration?.imagePadding = 6
                b.accessibilityLabel = tr(label)
                b.addAction(UIAction { [weak self] _ in haptic.impactOccurred(); self?.hid?.setButton(id, true) }, for: .touchDown)
                b.addAction(UIAction { [weak self] _ in self?.hid?.setButton(id, false) },
                            for: [.touchUpInside, .touchUpOutside, .touchCancel])
                return b
            }
            let row = UIStackView(arrangedSubviews: [button("Chuột trái", "cursorarrow.click", 1),
                                                     button("Chuột phải", "contextualmenu.and.cursorarrow", 2)])
            row.distribution = .fillEqually
            row.spacing = 8
            row.translatesAutoresizingMaskIntoConstraints = false
            let bar = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 48), inputViewStyle: .keyboard)
            bar.autoresizingMask = .flexibleWidth
            bar.addSubview(row)
            NSLayoutConstraint.activate([
                row.leadingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.leadingAnchor, constant: 10),
                row.trailingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.trailingAnchor, constant: -10),
                row.topAnchor.constraint(equalTo: bar.topAnchor, constant: 2),
                row.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -8), // khe với bàn phím
            ])
            return bar
        }

        // MARK: Thanh mũi tên trên bàn phím iOS

        /// ← ↑ ↓ → (giữ để lặp), nút đa nhiệm, mic, ẩn bàn phím.
        private func makeNavBar() -> UIView {
            func key(_ symbol: String?, _ title: String?, _ label: String, repeats: Bool = true,
                     _ action: @escaping () -> Void) -> UIButton {
                let b = RepeatButton(configuration: .gray())
                b.repeats = repeats
                b.configuration?.image = symbol.map { UIImage(systemName: $0) } ?? nil
                b.configuration?.attributedTitle = title.map {
                    AttributedString($0, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .medium)]))
                }
                b.configuration?.titleLineBreakMode = .byClipping
                b.configuration?.imagePadding = 4
                b.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
                b.accessibilityLabel = tr(label)
                b.onFire = action
                return b
            }
            let nav: (String) -> () -> Void = { k in { [weak self] in self?.press(k) } }
            func row(_ views: [UIView]) -> UIStackView {
                let s = UIStackView(arrangedSubviews: views)
                s.distribution = .fillEqually
                s.spacing = 6
                return s
            }
            // Bàn phím 65% chỉ dùng khi xoay ngang, không có nút chuyển.
            // Cùng thứ tự hàng nút lúc bàn phím đóng: ← ↑ ↓ →, Quay lại, Home, Đa nhiệm, mic, bàn phím.
            var items: [UIView] = [key("arrow.left", nil, "Trái", nav("left")), key("arrow.up", nil, "Lên", nav("up")),
                                   key("arrow.down", nil, "Xuống", nav("down")), key("arrow.right", nil, "Phải", nav("right"))]
            if bluetooth && UserDefaults.standard.bool(forKey: "multitaskKeys") {
                for (icon, k, label) in [("arrow.uturn.backward", "back", "Quay lại"), ("house", "home", "Màn hình chính"),
                                         ("square.stack", "switcher", "Đa nhiệm")] {
                    items.append(key(icon, nil, label, repeats: false) { [weak self] in self?.hid?.system(k) })
                }
            }
            if userFlag("showMic") {
                let mic = UIButton(configuration: .gray())
                mic.configuration?.image = UIImage(systemName: "mic")
                mic.accessibilityLabel = tr("Giữ để nói")
                mic.addAction(UIAction { [weak self, weak mic] _ in
                    mic?.configuration?.baseBackgroundColor = .systemRed
                    mic?.configuration?.baseForegroundColor = .white
                    self?.onMic?(true)
                }, for: .touchDown)
                mic.addAction(UIAction { [weak self, weak mic] _ in
                    mic?.configuration?.baseBackgroundColor = nil
                    mic?.configuration?.baseForegroundColor = nil
                    self?.onMic?(false)
                }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
                items.append(mic)
            }
            items.append(key("keyboard.chevron.compact.down", nil, "Ẩn bàn phím", repeats: false) { [weak self] in
                _ = self?.textView?.resignFirstResponder()
            })
            let content = row(items)
            content.translatesAutoresizingMaskIntoConstraints = false

            let bar = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 54), inputViewStyle: .keyboard)
            bar.autoresizingMask = .flexibleWidth
            bar.addSubview(content)
            NSLayoutConstraint.activate([
                content.leadingAnchor.constraint(equalTo: bar.layoutMarginsGuide.leadingAnchor),
                content.trailingAnchor.constraint(equalTo: bar.layoutMarginsGuide.trailingAnchor),
                content.topAnchor.constraint(equalTo: bar.topAnchor, constant: 6),
                content.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -6),
            ])
            return bar
        }
    }
}

final class BackspaceTextView: UITextView {
    var onEmptyBackspace: (() -> Void)?
    let placeholder = UILabel()

    override var text: String! { didSet { refreshPlaceholder() } }

    func refreshPlaceholder() {
        if placeholder.superview == nil {
            placeholder.textColor = .placeholderText
            placeholder.numberOfLines = 0
            placeholder.isUserInteractionEnabled = false
            addSubview(placeholder)
        }
        placeholder.font = font
        placeholder.isHidden = !text.isEmpty
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        refreshPlaceholder()
        let x = textContainerInset.left + textContainer.lineFragmentPadding
        placeholder.frame = CGRect(x: x, y: textContainerInset.top, width: bounds.width - 2 * x,
                                   height: placeholder.sizeThatFits(bounds.size).height)
    }

    override func deleteBackward() {
        if text.isEmpty { onEmptyBackspace?() }
        super.deleteBackward()
    }
}

/// Bắn 1 lần khi chạm; nếu `repeats`, giữ quá 0,4 giây thì lặp mỗi 0,07 giây cho tới khi nhả.
final class RepeatButton: UIButton {
    var onFire: (() -> Void)?
    var repeats = true
    /// Bắn khi nhả tay thay vì khi chạm (bàn phím lướt để di chuột: lướt thì bị hủy, không gõ).
    var fireOnRelease = false
    private var fired = false
    private var timer: Timer?

    convenience init(configuration: UIButton.Configuration) {
        self.init(type: .system)
        self.configuration = configuration
        addTarget(self, action: #selector(down), for: .touchDown)
        addTarget(self, action: #selector(lift), for: .touchUpInside)
        addTarget(self, action: #selector(up), for: [.touchUpOutside, .touchCancel])
    }

    @objc private func down() {
        fired = !fireOnRelease
        if fired { onFire?() }
        guard repeats else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            if self?.fired == false { self?.fired = true; self?.onFire?() }
            self?.timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                self?.onFire?()
            }
        }
    }

    @objc private func lift() {
        if !fired { onFire?() }
        up()
    }

    @objc private func up() {
        timer?.invalidate()
        timer = nil
    }
}
