import SwiftUI
import UIKit

/// Ô gõ dùng bàn phím hệ thống. Mỗi lần chữ đã chốt thay đổi thì gửi Delta so với lần trước.
struct TypingView: UIViewRepresentable {
    let onDelta: (Delta) -> Void
    /// Tăng giá trị này để xóa ô (chỉ xóa bên gửi, không xóa chữ đã gửi sang máy nhận).
    let clearToken: Int

    func makeCoordinator() -> Coordinator { Coordinator(onDelta: onDelta) }

    func makeUIView(context: Context) -> BackspaceTextView {
        let v = BackspaceTextView()
        v.font = .preferredFont(forTextStyle: .title2)
        v.adjustsFontForContentSizeCategory = true
        v.delegate = context.coordinator
        // Ô trống mà bấm xóa thì UITextView không báo thay đổi: tự gửi 1 lần xóa.
        v.onEmptyBackspace = { onDelta(Delta(del: 1, ins: "")) }
        v.inputAccessoryView = arrowBar { [weak v, coordinator = context.coordinator] key in
            // Con trỏ bên nhận đã rời chỗ cũ: bắt đầu buffer mới để diff không xóa nhầm chữ ở vị trí mới.
            v?.text = ""
            coordinator.sent = ""
            onDelta(Delta(del: 0, ins: "", key: key))
        }
        DispatchQueue.main.async { v.becomeFirstResponder() }
        return v
    }

    /// Thanh ← ↑ ↓ → nằm trên bàn phím hệ thống. Giữ phím để lặp.
    private func arrowBar(onKey: @escaping (String) -> Void) -> UIView {
        let keys = [("left", "arrow.left", "Trái"), ("up", "arrow.up", "Lên"),
                    ("down", "arrow.down", "Xuống"), ("right", "arrow.right", "Phải")]
        let buttons = keys.map { key, symbol, label in
            let b = RepeatButton(configuration: .gray())
            b.configuration?.image = UIImage(systemName: symbol)
            b.accessibilityLabel = label
            b.onFire = { onKey(key) }
            return b
        }
        let stack = UIStackView(arrangedSubviews: buttons)
        stack.distribution = .fillEqually
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let bar = UIInputView(frame: CGRect(x: 0, y: 0, width: 0, height: 52), inputViewStyle: .keyboard)
        bar.autoresizingMask = .flexibleWidth
        bar.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bar.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: bar.layoutMarginsGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: bar.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -6),
        ])
        return bar
    }

    func updateUIView(_ v: BackspaceTextView, context: Context) {
        let c = context.coordinator
        guard c.clearToken != clearToken else { return }
        c.clearToken = clearToken
        v.text = ""
        c.sent = ""
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let onDelta: (Delta) -> Void
        var sent = ""
        var clearToken = 0

        init(onDelta: @escaping (Delta) -> Void) { self.onDelta = onDelta }

        func textViewDidChange(_ tv: UITextView) {
            guard tv.markedTextRange == nil else { return } // đang soạn (IME), chờ chốt
            let d = diff(old: sent, new: tv.text)
            sent = tv.text
            onDelta(d)
        }
    }
}

final class BackspaceTextView: UITextView {
    var onEmptyBackspace: (() -> Void)?

    override func deleteBackward() {
        if text.isEmpty { onEmptyBackspace?() }
        super.deleteBackward()
    }
}

/// Bắn 1 lần khi chạm; giữ quá 0,4 giây thì lặp mỗi 0,07 giây cho tới khi nhả.
final class RepeatButton: UIButton {
    var onFire: (() -> Void)?
    private var timer: Timer?

    convenience init(configuration: UIButton.Configuration) {
        self.init(type: .system)
        self.configuration = configuration
        addTarget(self, action: #selector(down), for: .touchDown)
        addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    @objc private func down() {
        onFire?()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                self?.onFire?()
            }
        }
    }

    @objc private func up() {
        timer?.invalidate()
        timer = nil
    }
}
