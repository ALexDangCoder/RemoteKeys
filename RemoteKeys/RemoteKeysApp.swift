import SwiftUI

@main
struct RemoteKeysApp: App {
    @State private var sender = Sender()
    @State private var hid = BluetoothHID()

    var body: some Scene {
        WindowGroup { ContentView(sender: sender, hid: hid) }
    }
}

struct ContentView: View {
    let sender: Sender
    let hid: BluetoothHID
    /// Bluetooth: máy này thành bàn phím + chuột thật của máy kia. Wi-Fi: gửi qua bàn phím RemoteKeys.
    @AppStorage("bluetooth") private var bluetooth = false
    @AppStorage("clearOnEnter") private var clearOnEnter = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var clearToken = 0
    @State private var showHelp = false
    @State private var showReceive = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                // Thanh trên đã chật nút, nên trạng thái kết nối nằm ở đây.
                Text(bluetooth ? hid.status : sender.status)
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .lineLimit(2).multilineTextAlignment(.center)
                if bluetooth {
                    TrackpadView(hid: hid)
                        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
                        .overlay(alignment: .top) {
                            Text("Kéo 1 ngón: di chuột · Chạm nửa trái/phải: click trái/phải\n2 ngón kéo: cuộn dọc, ngang · Chạm giữ rồi kéo: kéo thả")
                                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                .padding(8).allowsHitTesting(false)
                        }
                }
                // Đọc hid.isOn lúc gửi: closure này giữ nguyên suốt đời TypingView.
                TypingView(onDelta: { [sender, hid] d in hid.isOn ? hid.send(d) : sender.send(d) },
                           clearToken: clearToken, landscape: verticalSize == .compact, bluetooth: bluetooth,
                           clearOnEnter: clearOnEnter)
                    .frame(maxHeight: bluetooth ? 56 : .infinity)
            }
                .padding(.horizontal)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu("Thêm") {
                            Button("Hướng dẫn", systemImage: "questionmark.circle") { showHelp = true }
                            Button("Nhận Bluetooth (máy này nhận chuột, phím)", systemImage: "dot.radiowaves.left.and.right") { showReceive = true }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Xóa ô") { clearToken += 1 }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Toggle(isOn: $clearOnEnter) { Image(systemName: "return") }
                            .toggleStyle(.button)
                            .accessibilityLabel("Enter xóa ô gõ")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { bluetooth.toggle() } label: {
                            Image(systemName: bluetooth ? "dot.radiowaves.left.and.right" : "wifi")
                        }
                        .accessibilityLabel(bluetooth ? "Đang dùng Bluetooth, chuyển sang Wi-Fi" : "Đang dùng Wi-Fi, chuyển sang Bluetooth")
                    }
                }
                .sheet(isPresented: $showHelp) { HelpView() }
                .sheet(isPresented: $showReceive) { ReceiveView() }
                // Setter rỗng: hai nút tự gọi accept, tránh SwiftUI gọi accept(false) trước nút.
                .alert("Cho phép máy này nhận phím gõ?",
                       isPresented: Binding(get: { sender.pending != nil }, set: { _ in })) {
                    Button("Cho phép") { sender.accept(true) }
                    Button("Từ chối", role: .cancel) { sender.accept(false) }
                } message: {
                    Text(sender.pendingName)
                }
        }
        // Chỉ quảng bá khi app đang mở, để máy nhận không thấy chính nó trong danh sách.
        .onChange(of: phase, initial: true) { _, _ in applyMode() }
        .onChange(of: bluetooth) { _, _ in applyMode() }
    }
}

extension ContentView {
    private func applyMode() {
        let active = phase == .active
        if active && !bluetooth { sender.start() } else { sender.stop() }
        if active && bluetooth { hid.start() } else { hid.stop() }
    }
}

struct HelpView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Máy nhận (máy cần gõ chữ vào)") {
                    Text("1. Mở app RemoteKeys một lần, bấm Cho phép khi iOS hỏi quyền Mạng cục bộ.")
                    Text("2. Cài đặt › Cài đặt chung › Bàn phím › Bàn phím › Thêm bàn phím mới › RemoteKeys.")
                    Text("3. Chạm RemoteKeys trong danh sách, bật Cho phép truy cập đầy đủ.")
                    Text("4. Vào app bất kỳ, giữ nút quả địa cầu, chọn RemoteKeys, chạm tên máy gõ.")
                }
                Section("Máy gõ") {
                    Text("1. Cùng Wi-Fi (hoặc hotspot) với máy nhận.")
                    Text("2. Mở app RemoteKeys và để màn hình này mở.")
                    Text("3. Bấm Cho phép khi máy nhận kết nối, rồi gõ.")
                    Text("4. Cụm Home ↑ End / ← ↓ → trên bàn phím di chuyển con trỏ ở máy nhận. Giữ để lặp.")
                    Text("5. Xoay ngang để dùng bàn phím 65% (Telex, nút VI/EN). Nút 65% / nút bàn phím để đổi qua lại.")
                    Text("6. Nút ↵ trên thanh trên (sáng màu là đang bật): bấm Enter xong thì ô gõ tự xóa chữ cũ.")
                }
                Section("Chế độ Bluetooth (chuột + bàn phím, dùng được với AnyDesk)") {
                    Text("1. Máy gõ: bấm biểu tượng Wi-Fi góc trên để chuyển sang Bluetooth, cho phép quyền Bluetooth.")
                    Text("2. Máy kia: mở RemoteKeys, menu Thêm › Nhận Bluetooth. Máy gõ tự nối sang, máy kia bấm Ghép đôi. Ghép xong thì đóng màn đó được.")
                    Text("3. Máy kia là iPhone/iPad: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch để hiện con trỏ.")
                    Text("4. Gõ tiếng Việt: trên máy kia vào Cài đặt › Cài đặt chung › Bàn phím › Bàn phím phần cứng › Tiếng Việt › Telex. Máy gõ gửi phím thô.")
                    Text("5. Không ghép được: xóa thiết bị kia trong Cài đặt › Bluetooth của cả hai máy rồi làm lại. Để app mở trên máy gõ.")
                }
                Section("Lưu ý") {
                    Text("Dữ liệu gõ gửi qua Wi-Fi chưa mã hóa. Không gõ mật khẩu trên mạng công cộng.")
                }
            }
            .navigationTitle("Hướng dẫn")
        }
    }
}
