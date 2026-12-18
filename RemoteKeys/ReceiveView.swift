import CoreBluetooth
import SwiftUI

/// Máy nhận: phát `BluetoothHID.beacon` để máy gõ tìm thấy và nối sang. Chỉ cần mở màn này lúc ghép đôi.
struct ReceiveView: View {
    @State private var beacon = Beacon()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 64)).foregroundStyle(.tint)
                    .symbolEffect(.variableColor.iterative, isActive: beacon.on)
                Text(tr(beacon.status)).font(.headline).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("1. Trên máy gõ: mở RemoteKeys, chọn Bluetooth ở thanh trên."))
                    Text(tr("2. Giữ màn hình này mở. Máy gõ sẽ tự nối sang."))
                    Text(tr("3. Khi máy này hỏi Yêu cầu ghép đôi Bluetooth, bấm Ghép đôi."))
                    Text(tr("4. Ghép xong thì đóng màn này, chuột và bàn phím vẫn chạy trong mọi app."))
                    Text(tr("Con trỏ chuột: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch."))
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                Spacer()
            }
            .padding()
            .navigationTitle(tr("Nhận Bluetooth"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Xong")) { dismiss() } }
        }
        .onAppear { beacon.start() }
        .onDisappear { beacon.stop() }
    }
}

@Observable
final class Beacon: NSObject, CBPeripheralManagerDelegate {
    private(set) var status = "Đang bật Bluetooth..."
    private(set) var on = false
    @ObservationIgnored private var manager: CBPeripheralManager?
    @ObservationIgnored private var wanted = false

    func start() {
        wanted = true
        if let m = manager { peripheralManagerDidUpdateState(m) }
        else { manager = CBPeripheralManager(delegate: self, queue: nil) }
    }

    func stop() {
        wanted = false
        on = false
        manager?.stopAdvertising()
    }

    func peripheralManagerDidUpdateState(_ m: CBPeripheralManager) {
        guard wanted else { return }
        switch m.state {
        case .poweredOn:
            m.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [BluetoothHID.beacon]])
            on = true
            status = "Đang chờ máy gõ..."
        case .unauthorized: status = "Chưa cho phép Bluetooth: Cài đặt › RemoteKeys › Bluetooth"
        case .poweredOff: status = "Bluetooth đang tắt"
        default: status = "Bluetooth không dùng được"
        }
    }
}
