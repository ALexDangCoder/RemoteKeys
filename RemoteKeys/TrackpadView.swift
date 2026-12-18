import SwiftUI
import UIKit

/// Trackpad chia đôi: chạm nửa trái = click trái, nửa phải = click phải.
/// Kéo 1 ngón ở đâu cũng di chuột; 2 ngón chạm = click phải; 2 ngón kéo = cuộn dọc/ngang;
/// chạm giữ rồi kéo = kéo thả bằng nút của nửa đó.
struct TrackpadView: UIViewRepresentable {
    let hid: BluetoothHID

    func makeCoordinator() -> Coordinator { Coordinator(hid: hid) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        let c = context.coordinator
        let divider = UIView()
        divider.backgroundColor = .separator
        divider.isUserInteractionEnabled = false
        divider.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(divider)
        func label(_ text: String) -> UILabel {
            let l = UILabel()
            l.text = text
            l.font = .preferredFont(forTextStyle: .footnote)
            l.textColor = .tertiaryLabel
            l.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(l)
            return l
        }
        let leftLabel = label("Chuột trái"), rightLabel = label("Chuột phải")
        NSLayoutConstraint.activate([
            divider.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            divider.topAnchor.constraint(equalTo: v.topAnchor, constant: 60), // chừa chỗ dòng hướng dẫn
            divider.bottomAnchor.constraint(equalTo: v.bottomAnchor),
            divider.widthAnchor.constraint(equalToConstant: 2),
            leftLabel.trailingAnchor.constraint(equalTo: divider.leadingAnchor, constant: -16),
            leftLabel.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
            rightLabel.leadingAnchor.constraint(equalTo: divider.trailingAnchor, constant: 16),
            rightLabel.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
        ])
        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move(_:)))
        move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll(_:)))
        scroll.minimumNumberOfTouches = 2
        let click = UITapGestureRecognizer(target: c, action: #selector(Coordinator.click(_:)))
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
        private var wheelRest = CGPoint.zero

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

        /// Cuộn kiểu tự nhiên: kéo xuống/sang phải thì nội dung đi theo ngón tay.
        @objc func scroll(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            g.setTranslation(.zero, in: g.view)
            wheelRest.y += t.y / 12
            wheelRest.x -= t.x / 12
            let w = Int(wheelRest.y), p = Int(wheelRest.x)
            wheelRest.y -= CGFloat(w); wheelRest.x -= CGFloat(p)
            if w != 0 || p != 0 { hid.move(dx: 0, dy: 0, wheel: w, pan: p) }
        }

        /// 1 = trái, 2 = phải, theo nửa trackpad ngón tay chạm.
        private func side(_ g: UIGestureRecognizer) -> UInt8 {
            guard let v = g.view else { return 1 }
            return g.location(in: v).x < v.bounds.midX ? 1 : 2
        }

        @objc func click(_ g: UITapGestureRecognizer) { hid.click(side(g)) }
        @objc func rightClick() { hid.click(2) }

        private var held: UInt8 = 0

        @objc func hold(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began:
                held = side(g)
                hid.setButton(held, true)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .ended, .cancelled, .failed: hid.setButton(held, false)
            default: break
            }
        }

        // Kéo 1 ngón chạy song song với chạm giữ để kéo thả được.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
