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
        DispatchQueue.main.async { v.becomeFirstResponder() }
        return v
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
