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
        // Lớp sáng cho từng nửa, hiện lên khi chạm/giữ nửa đó.
        for (i, h) in c.highlights.enumerated() {
            h.backgroundColor = .tintColor.withAlphaComponent(0.18)
            h.alpha = 0
            h.isUserInteractionEnabled = false
            h.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(h)
            NSLayoutConstraint.activate([
                h.topAnchor.constraint(equalTo: v.topAnchor),
                h.bottomAnchor.constraint(equalTo: v.bottomAnchor),
                h.widthAnchor.constraint(equalTo: v.widthAnchor, multiplier: 0.5),
                i == 0 ? h.leadingAnchor.constraint(equalTo: v.leadingAnchor)
                       : h.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            ])
        }
        let divider = UIView()
        divider.backgroundColor = .separator
        divider.isUserInteractionEnabled = false
        divider.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(divider)
        func label(_ text: String) -> UILabel {
            let l = UILabel()
            l.text = tr(text)
            l.isHidden = UserDefaults.standard.bool(forKey: "iconOnly")
            l.font = .preferredFont(forTextStyle: .footnote)
            l.textColor = .tertiaryLabel
            l.translatesAutoresizingMaskIntoConstraints = false
            v.addSubview(l)
            return l
        }
        let leftLabel = label("Chuột trái"), rightLabel = label("Chuột phải")
        NSLayoutConstraint.activate([
            divider.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            divider.topAnchor.constraint(equalTo: v.topAnchor, constant: 12),
            divider.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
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
        /// Độ nhạy con trỏ, chỉnh trong Cài đặt (mặc định 1,5).
        static var speed: CGFloat {
            let v = UserDefaults.standard.double(forKey: "mouseSpeed")
            return v > 0 ? v : 1.5
        }
        let hid: BluetoothHID
        private var rest = CGPoint.zero // phần lẻ chưa gửi
        private var wheelRest = CGPoint.zero

        let highlights = [UIView(), UIView()]
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        init(hid: BluetoothHID) { self.hid = hid }

        /// Rung nhẹ và sáng nửa trackpad của nút (1 trái, 2 phải). `stay` = giữ sáng tới khi nhả.
        private func feedback(_ button: UInt8, stay: Bool = false) {
            haptic.impactOccurred()
            let h = highlights[Int(button) - 1]
            h.layer.removeAllAnimations()
            h.alpha = 1
            if !stay { UIView.animate(withDuration: 0.25, delay: 0.05) { h.alpha = 0 } }
        }

        private func release(_ button: UInt8) {
            let h = highlights[Int(button) - 1]
            UIView.animate(withDuration: 0.2) { h.alpha = 0 }
        }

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

        @objc func click(_ g: UITapGestureRecognizer) {
            let b = side(g)
            hid.click(b)
            feedback(b)
        }

        @objc func rightClick() {
            hid.click(2)
            feedback(2)
        }

        private var held: UInt8 = 0

        @objc func hold(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began:
                held = side(g)
                hid.setButton(held, true)
                feedback(held, stay: true)
            case .ended, .cancelled, .failed:
                hid.setButton(held, false)
                release(held)
            default: break
            }
        }

        // Kéo 1 ngón chạy song song với chạm giữ để kéo thả được.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}

/// Thanh cuộn dọc cạnh trackpad: kéo lên/xuống để cuộn, mỗi nấc rung rất nhẹ.
struct ScrollStrip: View {
    let hid: BluetoothHID
    @State private var last: CGFloat?
    @State private var rest: CGFloat = 0
    @State private var active = false
    private let tick = UISelectionFeedbackGenerator()

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(active ? Color.accentColor.opacity(0.18) : Color(.secondarySystemBackground))
            .overlay {
                VStack {
                    Image(systemName: "chevron.up")
                    Spacer()
                    Image(systemName: "line.3.horizontal")
                    Spacer()
                    Image(systemName: "chevron.down")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.vertical, 14)
            }
            .frame(width: 52)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    active = true
                    defer { last = g.location.y }
                    guard let last else { return }
                    // Kéo xuống = nội dung đi xuống (cuộn lên), giống trackpad 2 ngón.
                    rest += (g.location.y - last) / 8
                    let w = Int(rest)
                    guard w != 0 else { return }
                    rest -= CGFloat(w)
                    hid.move(dx: 0, dy: 0, wheel: w)
                    tick.selectionChanged()
                }
                .onEnded { _ in last = nil; rest = 0; active = false })
            .accessibilityLabel(tr("Thanh cuộn"))
    }
}
