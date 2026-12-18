import Network
import UIKit

/// Máy nhận: tìm máy gõ qua Bonjour, nối TCP, áp từng Delta vào ô đang nhập.
final class KeyboardViewController: UIInputViewController {
    private let lastSenderKey = "lastSender"
    private var browser: NWBrowser?
    private var conn: NWConnection?
    private var buffer = Data()

    private let status = UILabel()
    private let list = UIStackView()
    private let scroll = UIScrollView()
    private var height: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()

        let globe = UIButton(type: .system)
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.accessibilityLabel = tr("Bàn phím tiếp theo")
        globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        globe.isHidden = !needsInputModeSwitchKey

        let delete = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
            self?.textDocumentProxy.deleteBackward()
        })
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        delete.accessibilityLabel = tr("Xóa")

        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        status.numberOfLines = 2

        let top = UIStackView(arrangedSubviews: [globe, status, delete])
        top.spacing = 12
        globe.setContentHuggingPriority(.required, for: .horizontal)
        delete.setContentHuggingPriority(.required, for: .horizontal)

        list.axis = .vertical
        list.spacing = 4
        list.alignment = .leading
        scroll.addSubview(list)

        let root = UIStackView(arrangedSubviews: [top, scroll])
        root.axis = .vertical
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false
        list.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)

        let height = view.heightAnchor.constraint(equalToConstant: 200)
        height.priority = .defaultHigh
        self.height = height
        NSLayoutConstraint.activate([
            height,
            root.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            root.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            list.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            list.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            list.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            list.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
    }

    /// Đã nối: thu thành dải mỏng (chỉ trạng thái, đổi bàn phím, xóa) để gần như không che màn hình.
    /// iOS bắt bàn phím phải hiện mới chèn được chữ, nên không ẩn hẳn được.
    private func compact(_ on: Bool) {
        scroll.isHidden = on
        status.numberOfLines = on ? 1 : 2
        height?.constant = on ? 44 : 200
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startBrowsing()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        browser?.cancel(); browser = nil
        conn?.cancel(); conn = nil
        compact(false)
    }

    private func startBrowsing() {
        guard hasFullAccess else {
            status.text = tr("Cần bật Cho phép truy cập đầy đủ: Cài đặt › Cài đặt chung › Bàn phím › RemoteKeys.")
            return
        }
        guard browser == nil else { return }
        status.text = tr("Đang tìm máy gõ… (mở app RemoteKeys trên máy kia)")
        let b = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in self?.show(Array(results)) }
        b.stateUpdateHandler = { [weak self] s in
            if case .failed(let e) = s { self?.status.text = tr("Lỗi tìm máy: \(e)") }
        }
        b.start(queue: .main)
        browser = b
    }

    private func show(_ results: [NWBrowser.Result]) {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let last = UserDefaults.standard.string(forKey: lastSenderKey)
        for r in results {
            guard case .service(let name, _, _, _) = r.endpoint else { continue }
            let btn = UIButton(type: .system, primaryAction: UIAction(title: "⌨︎  \(name)") { [weak self] _ in
                self?.connect(r.endpoint, name: name)
            })
            btn.titleLabel?.font = .preferredFont(forTextStyle: .body)
            list.addArrangedSubview(btn)
            if conn == nil, name == last { connect(r.endpoint, name: name) }
        }
        if results.isEmpty, conn == nil { status.text = tr("Chưa thấy máy gõ nào. Hai máy cùng Wi-Fi chưa?") }
    }

    private func connect(_ endpoint: NWEndpoint, name: String) {
        conn?.cancel()
        buffer.removeAll()
        let c = NWConnection(to: endpoint, using: .tcp)
        conn = c
        status.text = tr("Đang nối \(name)…")
        c.stateUpdateHandler = { [weak self, weak c] s in
            guard let self, let c, c === conn else { return }
            switch s {
            case .ready:
                status.text = tr("Đang nhận từ \(name)")
                UserDefaults.standard.set(name, forKey: lastSenderKey)
                compact(true)
            case .waiting(let e): status.text = tr("Đang chờ \(name): \(e)")
            case .failed(let e): status.text = tr("Lỗi kết nối: \(e)"); conn = nil; compact(false)
            default: break
            }
        }
        c.start(queue: .main)
        receive(c)
    }

    private func receive(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, err in
            guard let self, c === conn else { return }
            if let data {
                buffer.append(data)
                takeDeltas(from: &buffer).forEach(apply)
            }
            if done || err != nil {
                status.text = tr("Máy gõ đã ngắt. Chạm tên máy để nối lại.")
                conn = nil
                c.cancel()
                compact(false)
            } else {
                receive(c)
            }
        }
    }

    private func apply(_ d: Delta) {
        for _ in 0..<d.del { textDocumentProxy.deleteBackward() }
        if !d.ins.isEmpty { textDocumentProxy.insertText(d.ins) }
        if d.key == "delete" {
            // Xóa phía sau con trỏ: dời qua 1 ký tự rồi xóa lùi.
            if let next = textDocumentProxy.documentContextAfterInput?.first {
                textDocumentProxy.adjustTextPosition(byCharacterOffset: next.utf16.count)
                textDocumentProxy.deleteBackward()
            }
        } else if let key = d.key {
            let p = textDocumentProxy
            let offset = cursorOffset(key: key, before: p.documentContextBeforeInput ?? "",
                                      after: p.documentContextAfterInput ?? "")
            if offset != 0 { p.adjustTextPosition(byCharacterOffset: offset) }
        }
    }
}
