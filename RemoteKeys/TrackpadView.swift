import SwiftUI
import UIKit

/// Trackpad: 1 ngón kéo = di chuột, chạm = click, 2 ngón chạm = click phải,
/// 2 ngón kéo = cuộn, chạm giữ rồi kéo = kéo thả.
/// Dưới cùng có 2 nút trái/phải như trackpad laptop: giữ nút trái và kéo ngón khác để kéo thả.
struct TrackpadView: UIViewRepresentable {
    let hid: BluetoothHID

    func makeCoordinator() -> Coordinator { Coordinator(hid: hid) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        let c = context.coordinator
        let buttons = UIStackView(arrangedSubviews: [c.mouseButton("Trái", 1), c.mouseButton("Phải", 2)])
        buttons.distribution = .fillEqually
        buttons.spacing = 1
        buttons.backgroundColor = .separator
        buttons.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(buttons)
        NSLayoutConstraint.activate([
            buttons.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: v.bottomAnchor),
            buttons.heightAnchor.constraint(equalToConstant: 64),
        ])
        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move(_:)))
        move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll(_:)))
        scroll.minimumNumberOfTouches = 2
        let click = UITapGestureRecognizer(target: c, action: #selector(Coordinator.click))
        let right = UITapGestureRecognizer(target: c, action: #selector(Coordinator.rightClick))
        right.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.3
        v.layer.cornerRadius = 16
        v.clipsToBounds = true
        for g in [move, scroll, click, right, hold] {
            g.delegate = c
            v.addGestureRecognizer(g)
        }
        return v
    }

    func updateUIView(_ v: UIView, context: Context) {}

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Hệ số tốc độ con trỏ: chỉnh nếu thấy chậm/nhanh trên máy thật.
        static let speed: CGFloat = 1.5
        let hid: BluetoothHID
        private var rest = CGPoint.zero // phần lẻ chưa gửi
        private var wheelRest: CGFloat = 0

        init(hid: BluetoothHID) { self.hid = hid }

        @objc func move(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view), v = g.velocity(in: g.view)
            g.setTranslation(.zero, in: g.view)
            let gain = Self.speed * (1 + min(hypot(v.x, v.y) / 800, 2)) // kéo nhanh thì con trỏ đi xa hơn
            rest.x += t.x * gain; rest.y += t.y * gain
            let dx = Int(rest.x), dy = Int(rest.y)
            rest.x -= CGFloat(dx); rest.y -= CGFloat(dy)
            if dx != 0 || dy != 0 { hid.move(dx: dx, dy: dy) }
        }

        @objc func scroll(_ g: UIPanGestureRecognizer) {
            wheelRest += g.translation(in: g.view).y / 12
            g.setTranslation(.zero, in: g.view)
            let w = Int(wheelRest)
            wheelRest -= CGFloat(w)
            if w != 0 { hid.move(dx: 0, dy: 0, wheel: w) }
        }

        @objc func click() { hid.click(1) }
        @objc func rightClick() { hid.click(2) }

        @objc func hold(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began: hid.setButton(1, true); UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .ended, .cancelled, .failed: hid.setButton(1, false)
            default: break
            }
        }

        /// Nút chuột thật: chạm xuống là nhấn, nhấc lên là nhả.
        func mouseButton(_ title: String, _ button: UInt8) -> UIButton {
            let b = UIButton(configuration: .plain(), primaryAction: nil)
            b.configuration?.title = title
            b.configuration?.baseForegroundColor = .secondaryLabel
            b.backgroundColor = .tertiarySystemFill
            b.tag = Int(button)
            b.accessibilityLabel = "Chuột \(title.lowercased())"
            b.addTarget(self, action: #selector(buttonDown(_:)), for: .touchDown)
            b.addTarget(self, action: #selector(buttonUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            return b
        }

        @objc private func buttonDown(_ b: UIButton) {
            hid.setButton(UInt8(b.tag), true)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        @objc private func buttonUp(_ b: UIButton) { hid.setButton(UInt8(b.tag), false) }

        // Chạm trên 2 nút chuột thuộc về nút, không tính là chạm/kéo trackpad.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool { !(t.view is UIButton) }

        // Kéo 1 ngón chạy song song với chạm giữ để kéo thả được.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
