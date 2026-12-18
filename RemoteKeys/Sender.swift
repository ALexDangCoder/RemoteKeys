import Network
import Observation
import UIKit

/// Máy gõ: mở cổng TCP, quảng bá Bonjour, gửi Delta cho máy nhận đã được cho phép.
// ponytail: TCP chưa mã hóa, người cùng Wi-Fi nghe được phím gõ. Nâng cấp: TLS-PSK trong NWParameters, khóa từ mã 6 số.
@Observable final class Sender {
    var status = "Đang khởi động…"
    var isConnected: Bool { status.hasPrefix("Đã nối") }
    /// Kết nối mới đang chờ người dùng bấm Cho phép / Từ chối.
    var pending: NWConnection?

    private var listener: NWListener?
    private var conn: NWConnection?
    /// Máy đã cho phép trong phiên này: nối lại thì không hỏi nữa.
    private var approvedHosts: Set<String> = []

    var pendingName: String { pending.map { Self.host($0) } ?? "" }

    func start() {
        guard listener == nil else { return }
        do {
            let l = try NWListener(using: .tcp)
            l.service = NWListener.Service(name: UIDevice.current.name, type: serviceType)
            l.stateUpdateHandler = { [weak self] s in
                guard let self else { return }
                switch s {
                case .ready: if conn == nil { status = "Đang chờ máy nhận…" }
                case .failed(let e): status = "Lỗi mạng: \(e)"; listener = nil
                default: break
                }
            }
            l.newConnectionHandler = { [weak self] c in
                guard let self else { return }
                if approvedHosts.contains(Self.host(c)) { use(c) } else { pending?.cancel(); pending = c }
            }
            l.start(queue: .main)
            listener = l
        } catch {
            status = "Lỗi mạng: \(error)"
        }
    }

    func stop() {
        listener?.cancel(); listener = nil
        conn?.cancel(); conn = nil
        pending?.cancel(); pending = nil
    }

    func accept(_ ok: Bool) {
        guard let c = pending else { return }
        pending = nil
        if ok { approvedHosts.insert(Self.host(c)); use(c) } else { c.cancel() }
    }

    func send(_ d: Delta) {
        guard !d.isEmpty, let conn else { return }
        conn.send(content: d.line, completion: .idempotent)
    }

    private func use(_ c: NWConnection) {
        conn?.cancel()
        conn = c
        c.stateUpdateHandler = { [weak self, weak c] s in
            guard let self, let c, c === conn else { return }
            switch s {
            case .ready: status = "Đã nối \(Self.host(c))"
            case .failed, .cancelled: conn = nil; status = "Mất kết nối, đang chờ máy nhận…"
            default: break
            }
        }
        c.start(queue: .main)
        watchClose(c)
    }

    /// Máy nhận không gửi gì; đọc chỉ để biết khi nó đóng bàn phím.
    private func watchClose(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] _, _, done, err in
            if done || err != nil { c.cancel() } else { self?.watchClose(c) }
        }
    }

    private static func host(_ c: NWConnection) -> String {
        if case .hostPort(let h, _) = c.endpoint { return "\(h)".components(separatedBy: "%").first ?? "\(h)" }
        return "\(c.endpoint)"
    }
}
