import SwiftUI
import UIKit

/// Trackpad: 1 ngón kéo = di chuột, chạm = click, 2 ngón chạm = click phải,
/// 2 ngón kéo = cuộn, chạm giữ rồi kéo = kéo thả.
struct TrackpadView: UIViewRepresentable {
    let hid: BluetoothHID

    func makeCoordinator() -> Coordinator { Coordinator(hid: hid) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        let c = context.coordinator
        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move(_:)))
        move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll(_:)))
        scroll.minimumNumberOfTouches = 2
        let click = UITapGestureRecognizer(target: c, action: #selector(Coordinator.click))
        let right = UITapGestureRecognizer(target: c, action: #selector(Coordinator.rightClick))
        right.numberOfTouchesRequired = 2
        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.3
        hold.delegate = c
        move.delegate = c
        [move, scroll, click, right, hold].forEach(v.addGestureRecognizer)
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
            case .began: hid.hold(true); UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .ended, .cancelled, .failed: hid.hold(false)
            default: break
            }
        }

        // Kéo 1 ngón chạy song song với chạm giữ để kéo thả được.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
