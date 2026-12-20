import CoreBluetooth
import Observation

/// Biến máy này thành bàn phím + chuột Bluetooth thật (HID over GATT).
/// iPhone/iPad không liệt kê máy này trong Cài đặt › Bluetooth, nên máy kia mở app ở chế độ Nhận
/// (phát `beacon`), máy này quét thấy thì tự kết nối sang; máy kia thấy dịch vụ HID và hỏi ghép đôi.
/// - iOS chặn UUID 16-bit của SIG (0x1812...) khi thêm dịch vụ, nhưng nhận dạng 128-bit đầy đủ.
/// - Report bắt buộc mã hóa: máy kia truy cập là iOS tự hiện hộp ghép đôi.
/// - Máy kia đăng ký nhận xong thì gửi ngay một report rỗng, không thì có máy đứng chờ.
@Observable
final class BluetoothHID: NSObject, CBPeripheralManagerDelegate, CBCentralManagerDelegate {
    /// Dịch vụ riêng máy nhận phát ra để máy gõ tìm thấy.
    static let beacon = CBUUID(string: "DB52ECAC-4EFC-4E9D-BF12-448CEAEC686D")

    private(set) var status = "Bluetooth: đang bật"
    var isConnected: Bool { status == "Bluetooth: đã kết nối" }
    /// Đang ở chế độ Bluetooth. ContentView đọc cờ này lúc gửi để chọn đường đi.
    private(set) var isOn = false

    @ObservationIgnored private var manager: CBPeripheralManager?
    @ObservationIgnored private var central: CBCentralManager?
    /// Máy nhận đang nối; phải giữ tham chiếu, không thì iOS ngắt kết nối.
    @ObservationIgnored private var target: CBPeripheral?
    @ObservationIgnored private var keyboardChar: CBMutableCharacteristic?
    @ObservationIgnored private var mouseChar: CBMutableCharacteristic?
    @ObservationIgnored private var added = 0
    @ObservationIgnored private var subscribers = Set<UUID>()
    /// Report chưa gửi được vì hàng đợi CoreBluetooth đầy; gửi tiếp khi iOS báo sẵn sàng.
    @ObservationIgnored private var pending: [(Data, CBMutableCharacteristic)] = []
    /// Chuyển động chuột dồn lại khi đang nghẽn, để con trỏ không trễ dần.
    @ObservationIgnored private var carry = (dx: 0, dy: 0, wheel: 0, pan: 0)
    @ObservationIgnored private var buttons: UInt8 = 0

    private static func uuid(_ short: String) -> CBUUID {
        CBUUID(string: "0000\(short)-0000-1000-8000-00805F9B34FB")
    }

    func start() {
        isOn = true
        // Đăng ký sự kiện kết nối phải xong trước khi thêm dịch vụ HID, nên dựng central trước.
        if let c = central { centralManagerDidUpdateState(c) }
        else { central = CBCentralManager(delegate: self, queue: nil) }
    }

    /// Bỏ kết nối hiện tại và tìm lại máy nhận (máy kia mở màn Nhận Bluetooth).
    func restart() {
        stop()
        start()
    }

    func stop() {
        isOn = false
        central?.stopScan()
        if let t = target { central?.cancelPeripheralConnection(t) }
        target = nil
        manager?.stopAdvertising()
        manager?.removeAllServices()
        keyboardChar = nil
        mouseChar = nil
        subscribers.removeAll()
        pending.removeAll()
    }

    // MARK: Gửi phím

    /// Áp Delta (cùng định dạng chế độ Wi-Fi) thành phím bấm.
    func send(_ d: Delta) {
        for _ in 0..<d.del { tap(HIDKeys.backspace) }
        // Chữ có dấu (từ giọng nói) đổi thành phím Telex; máy kia cần bật Telex cho bàn phím phần cứng.
        for c in Telex.keystrokes(for: d.ins) {
            if let (u, shift) = HIDKeys.usage(for: c) { tap(u, modifiers: shift ? HIDKeys.leftShift : 0) }
        }
        if let k = d.key, let u = HIDKeys.nav[k] { tap(u) }
    }

    /// Home / Đa nhiệm / Quay lại, theo loại máy nhận chọn trong Cài đặt.
    func system(_ action: String) {
        let android = UserDefaults.standard.integer(forKey: "targetOS") == 1
        if !android, let b = HIDKeys.iosMouseButton[action] { return click(b) }
        if let (m, u) = HIDKeys.system(action, android: android) { tap(u, modifiers: m) }
    }

    private func tap(_ usage: UInt8, modifiers: UInt8 = 0) {
        guard let c = keyboardChar else { return }
        enqueue(Data([modifiers, 0, usage, 0, 0, 0, 0, 0]), c)
        enqueue(Data(count: 8), c)
    }

    // MARK: Gửi chuột

    /// `wheel` dương = cuộn lên, `pan` dương = cuộn sang phải.
    func move(dx: Int, dy: Int, wheel: Int = 0, pan: Int = 0) {
        carry.dx += dx; carry.dy += dy; carry.wheel += wheel; carry.pan += pan
        if pending.isEmpty { flushMouse() }
    }

    @ObservationIgnored private var rest = CGPoint.zero // phần lẻ chưa gửi

    /// Ngón tay kéo (trackpad, lướt bàn phím 65%) thành chuyển động chuột; kéo nhanh thì con trỏ đi xa hơn.
    func pointer(_ t: CGPoint, velocity v: CGPoint) {
        let speed = UserDefaults.standard.double(forKey: "mouseSpeed") // chỉnh trong Cài đặt, mặc định 1,5
        let gain = (speed > 0 ? speed : 1.5) * (1 + min(hypot(v.x, v.y) / 800, 2))
        rest.x += t.x * gain; rest.y += t.y * gain
        let dx = Int(rest.x), dy = Int(rest.y)
        rest.x -= CGFloat(dx); rest.y -= CGFloat(dy)
        if dx != 0 || dy != 0 { move(dx: dx, dy: dy) }
    }

    func click(_ button: UInt8) {
        guard let c = mouseChar else { return }
        enqueue(Data([button, 0, 0, 0, 0]), c)
        enqueue(Data([buttons, 0, 0, 0, 0]), c)
    }

    /// Nhấn/nhả một nút chuột (1 trái, 2 phải); giữ nút trái rồi di chuột là kéo thả.
    func setButton(_ button: UInt8, _ down: Bool) {
        guard let c = mouseChar else { return }
        buttons = down ? buttons | button : buttons & ~button
        enqueue(Data([buttons, 0, 0, 0, 0]), c)
    }

    private func flushMouse() {
        guard let c = mouseChar else { carry = (0, 0, 0, 0); return }
        let clamp = { (v: Int) in max(-127, min(127, v)) }
        while carry != (0, 0, 0, 0) {
            let step = (clamp(carry.dx), clamp(carry.dy), clamp(carry.wheel), clamp(carry.pan))
            let bytes = [step.0, step.1, step.2, step.3].map { UInt8(bitPattern: Int8($0)) }
            guard manager?.updateValue(Data([buttons] + bytes), for: c, onSubscribedCentrals: nil) == true else { return }
            carry.dx -= step.0; carry.dy -= step.1; carry.wheel -= step.2; carry.pan -= step.3
        }
    }

    private func enqueue(_ data: Data, _ c: CBMutableCharacteristic) {
        guard !subscribers.isEmpty else { return }
        pending.append((data, c))
        if pending.count == 1 { drain() }
    }

    private func drain() {
        while let (data, c) = pending.first {
            guard manager?.updateValue(data, for: c, onSubscribedCentrals: nil) == true else { return }
            pending.removeFirst()
        }
        flushMouse()
    }

    // MARK: Dựng GATT

    private func setUp(_ m: CBPeripheralManager) {
        guard isOn, keyboardChar == nil else { return }
        added = 0
        let enc: CBAttributePermissions = .readEncryptionRequired
        func report(_ id: UInt8) -> CBMutableCharacteristic {
            let c = CBMutableCharacteristic(type: Self.uuid("2A4D"), properties: [.read, .notify], value: nil, permissions: enc)
            c.descriptors = [CBMutableDescriptor(type: Self.uuid("2908"), value: Data([id, 0x01]))] // input report
            return c
        }
        let kb = report(HIDKeys.keyboardID), mouse = report(HIDKeys.mouseID)
        let hid = CBMutableService(type: Self.uuid("1812"), primary: true)
        hid.characteristics = [
            CBMutableCharacteristic(type: Self.uuid("2A4A"), properties: .read, value: nil, permissions: enc), // HID Information
            CBMutableCharacteristic(type: Self.uuid("2A4B"), properties: .read, value: nil, permissions: enc), // Report Map
            CBMutableCharacteristic(type: Self.uuid("2A4C"), properties: .writeWithoutResponse, value: nil,
                                    permissions: .writeEncryptionRequired), // HID Control Point
            kb, mouse,
        ]
        let info = CBMutableService(type: Self.uuid("180A"), primary: true)
        info.characteristics = [CBMutableCharacteristic(type: Self.uuid("2A50"), properties: .read, value: nil, permissions: .readable)] // PnP ID
        keyboardChar = kb
        mouseChar = mouse
        m.add(info)
        m.add(hid)
    }

    private static func value(for uuid: CBUUID) -> Data? {
        switch uuid {
        case Self.uuid("2A4A"): return Data([0x11, 0x01, 0x00, 0x02]) // HID 1.11, không quốc gia, normally connectable
        case Self.uuid("2A4B"): return HIDKeys.reportMap
        case Self.uuid("2A50"): return Data([0x02, 0x09, 0x12, 0x01, 0x00, 0x01, 0x00]) // USB vendor 0x1209 (pid.codes)
        default: return nil
        }
    }

    // MARK: CBPeripheralManagerDelegate

    func peripheralManagerDidUpdateState(_ m: CBPeripheralManager) {
        status = Self.describe(m.state)
        if m.state == .poweredOn { setUp(m) }
    }

    private static func describe(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: "Bluetooth: đang bật"
        case .unauthorized: "Bluetooth: chưa cho phép (Cài đặt › RemoteKeys)"
        case .poweredOff: "Bluetooth: đang tắt"
        default: "Bluetooth: không dùng được"
        }
    }

    func peripheralManager(_ m: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        // Dịch vụ Device Information có thể bị iOS từ chối (hệ thống tự có); chỉ HID là bắt buộc.
        if let error, service.uuid == Self.uuid("1812") { status = "Bluetooth lỗi: \(error.localizedDescription)"; return }
        added += 1
        guard added == 2 else { return }
        m.startAdvertising([CBAdvertisementDataLocalNameKey: "RemoteKeys",
                            CBAdvertisementDataServiceUUIDsKey: [CBUUID(string: "1812")]])
        status = Self.waiting
    }

    private static let waiting = "Đang tìm máy nhận (mở app, chọn Nhận Bluetooth)"

    func peripheralManager(_ m: CBPeripheralManager, didReceiveRead r: CBATTRequest) {
        let data: Data
        switch r.characteristic.uuid {
        case Self.uuid("2A4D"): data = r.characteristic === keyboardChar ? Data(count: 8) : Data([buttons, 0, 0, 0, 0])
        default:
            guard let v = Self.value(for: r.characteristic.uuid) else { m.respond(to: r, withResult: .attributeNotFound); return }
            data = v
        }
        guard r.offset <= data.count else { m.respond(to: r, withResult: .invalidOffset); return }
        r.value = data.subdata(in: r.offset..<data.count)
        m.respond(to: r, withResult: .success)
    }

    func peripheralManager(_ m: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        // HID Control Point (suspend/exit suspend): không cần làm gì.
        if let first = requests.first { m.respond(to: first, withResult: .success) }
    }

    func peripheralManager(_ m: CBPeripheralManager, central: CBCentral, didSubscribeTo c: CBCharacteristic) {
        subscribers.insert(central.identifier)
        status = "Bluetooth: đã kết nối"
        if let c = c as? CBMutableCharacteristic {
            m.updateValue(c === keyboardChar ? Data(count: 8) : Data(count: 5), for: c, onSubscribedCentrals: [central])
        }
    }

    func peripheralManager(_ m: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom c: CBCharacteristic) {
        subscribers.remove(central.identifier)
        if subscribers.isEmpty { pending.removeAll(); status = target == nil ? Self.waiting : "Đã nối, chờ ghép đôi ở máy nhận" }
    }

    func peripheralManagerIsReady(toUpdateSubscribers m: CBPeripheralManager) { drain() }

    // MARK: CBCentralManagerDelegate: tìm và nối sang máy nhận

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        guard isOn else { return }
        guard c.state == .poweredOn else { status = Self.describe(c.state); return }
        c.registerForConnectionEvents(options: nil)
        if let m = manager { if m.state == .poweredOn { setUp(m) } }
        else { manager = CBPeripheralManager(delegate: self, queue: nil) }
        if target == nil { c.scanForPeripherals(withServices: [Self.beacon]) }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard isOn, target == nil else { return }
        c.stopScan()
        target = p
        status = "Đang nối \(p.name ?? "iPhone")..."
        c.connect(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        if subscribers.isEmpty { status = "Đã nối, chờ ghép đôi ở máy nhận" }
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { reconnect(c) }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { reconnect(c) }

    private func reconnect(_ c: CBCentralManager) {
        target = nil
        guard isOn else { return }
        if subscribers.isEmpty { status = Self.waiting }
        c.scanForPeripherals(withServices: [Self.beacon])
    }
}
