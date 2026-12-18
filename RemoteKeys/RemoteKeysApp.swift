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
    /// 0 theo hệ thống, 1 sáng, 2 tối.
    @AppStorage("appearance") private var appearance = 0
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var clearToken = 0
    @State private var showHelp = false
    @State private var showReceive = false
    @State private var showSettings = false
    @State private var keyboardShown = !UserDefaults.standard.bool(forKey: "bluetooth")
    @AppStorage("scrollStrip") private var scrollStrip = true

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                StatusPill(text: bluetooth ? hid.status : sender.status,
                           connected: bluetooth ? hid.isConnected : sender.isConnected)
                if bluetooth {
                    HStack(spacing: 8) {
                        TrackpadView(hid: hid)
                            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
                        if scrollStrip { ScrollStrip(hid: hid) }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    // Đọc hid.isOn lúc gửi: closure này giữ nguyên suốt đời TypingView.
                    TypingView(onDelta: { [sender, hid] d in hid.isOn ? hid.send(d) : sender.send(d) },
                               clearToken: clearToken, landscape: verticalSize == .compact, bluetooth: bluetooth,
                               clearOnEnter: clearOnEnter, keyboardShown: $keyboardShown)
                        .padding(.horizontal, 8)
                        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                    // Ô gõ thấp (Bluetooth) thì 2 nút nằm ngang cho vừa.
                    (bluetooth ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))) {
                        if bluetooth {
                            // Ẩn bàn phím để trackpad to hơn.
                            Button { keyboardShown.toggle() } label: {
                                Image(systemName: keyboardShown ? "keyboard.chevron.compact.down" : "keyboard")
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(keyboardShown ? "Ẩn bàn phím" : "Hiện bàn phím")
                        }
                        Toggle(isOn: $clearOnEnter) {
                            Image(systemName: "return").frame(width: 28, height: 28)
                        }
                        .toggleStyle(.button)
                        .accessibilityLabel("Enter xóa ô gõ")
                        .accessibilityHint(clearOnEnter ? "Đang bật" : "Đang tắt")
                        Button { clearToken += 1 } label: {
                            Image(systemName: "eraser").frame(width: 28, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Xóa ô gõ")
                    }
                }
                .frame(maxHeight: bluetooth ? 48 : .infinity)
            }
            .padding(.horizontal, bluetooth ? 10 : 16)
            .padding(.bottom, 8)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Chế độ", selection: $bluetooth) {
                        Text("Wi-Fi").tag(false)
                        Text("Bluetooth").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Hướng dẫn", systemImage: "questionmark.circle") { showHelp = true }
                        Button("Nhận Bluetooth (máy này nhận chuột, phím)", systemImage: "dot.radiowaves.left.and.right") { showReceive = true }
                        Button("Cài đặt", systemImage: "gearshape") { showSettings = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Thêm")
                }
            }
            .sheet(isPresented: $showHelp) { HelpView() }
            .sheet(isPresented: $showReceive) { ReceiveView() }
            .sheet(isPresented: $showSettings) { SettingsView(hid: hid) }
            // Setter rỗng: hai nút tự gọi accept, tránh SwiftUI gọi accept(false) trước nút.
            .alert("Cho phép máy này nhận phím gõ?",
                   isPresented: Binding(get: { sender.pending != nil }, set: { _ in })) {
                Button("Cho phép") { sender.accept(true) }
                Button("Từ chối", role: .cancel) { sender.accept(false) }
            } message: {
                Text(sender.pendingName)
            }
        }
        .preferredColorScheme([nil, .light, .dark][appearance])
        // Chỉ quảng bá khi app đang mở, để máy nhận không thấy chính nó trong danh sách.
        .onChange(of: phase, initial: true) { _, _ in applyMode() }
        .onChange(of: bluetooth) { _, bt in
            keyboardShown = !bt // Bluetooth: ẩn bàn phím sẵn cho trackpad rộng
            applyMode()
        }
    }
}

struct SettingsView: View {
    let hid: BluetoothHID
    @AppStorage("mouseSpeed") private var mouseSpeed = 1.5
    @AppStorage("scrollStrip") private var scrollStrip = true
    @AppStorage("clearOnEnter") private var clearOnEnter = false
    @AppStorage("appearance") private var appearance = 0
    @AppStorage("bluetooth") private var bluetooth = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Chuột") {
                    VStack(alignment: .leading) {
                        LabeledContent("Độ nhạy", value: mouseSpeed.formatted(.number.precision(.fractionLength(1))))
                        Slider(value: $mouseSpeed, in: 0.5...4, step: 0.1) {
                            Text("Độ nhạy")
                        } minimumValueLabel: {
                            Image(systemName: "tortoise")
                        } maximumValueLabel: {
                            Image(systemName: "hare")
                        }
                    }
                    Toggle("Thanh cuộn cạnh trackpad", isOn: $scrollStrip)
                }
                Section("Bàn phím") {
                    Toggle("Enter xong thì xóa ô gõ", isOn: $clearOnEnter)
                }
                Section("Giao diện") {
                    Picker("Giao diện", selection: $appearance) {
                        Text("Hệ thống").tag(0)
                        Text("Sáng").tag(1)
                        Text("Tối").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Toggle("Chế độ Bluetooth", isOn: $bluetooth)
                    if bluetooth {
                        StatusPill(text: hid.status, connected: hid.isConnected)
                        Button("Kết nối máy mới", systemImage: "plus.circle") { hid.restart() }
                        Button("Ngắt kết nối", systemImage: "xmark.circle", role: .destructive) { bluetooth = false }
                    }
                } header: {
                    Text("Bluetooth")
                } footer: {
                    Text("Kết nối máy mới: trên máy kia mở RemoteKeys › ⋯ › Nhận Bluetooth. Quên hẳn: vào Cài đặt › Bluetooth của máy kia, chọn Quên thiết bị này.")
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Xong") { dismiss() } }
        }
        .preferredColorScheme([nil, .light, .dark][appearance])
    }
}

/// Trạng thái kết nối: chấm xanh khi đã nối, cam khi đang chờ, đỏ khi lỗi.
struct StatusPill: View {
    let text: String
    let connected: Bool

    private var color: Color {
        if connected { return .green }
        let bad = ["Lỗi", "lỗi", "tắt", "không dùng", "chưa cho phép"].contains { text.contains($0) }
        return bad ? .red : .orange
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).lineLimit(2)
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(color.opacity(0.12), in: .capsule)
        .accessibilityElement(children: .combine)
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
                    Text("6. Nút ↵ cạnh ô gõ (tô màu là đang bật): bấm Enter xong thì ô gõ tự xóa chữ cũ. Nút tẩy để xóa ô ngay.")
                }
                Section("Chế độ Bluetooth (chuột + bàn phím, dùng được với AnyDesk)") {
                    Text("1. Máy gõ: chọn Bluetooth ở thanh trên, cho phép quyền Bluetooth.")
                    Text("2. Máy kia: mở RemoteKeys, menu ⋯ › Nhận Bluetooth. Máy gõ tự nối sang, máy kia bấm Ghép đôi. Ghép xong thì đóng màn đó được.")
                    Text("3. Máy kia là iPhone/iPad: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch để hiện con trỏ.")
                    Text("4. Gõ tiếng Việt: trên máy kia vào Cài đặt › Cài đặt chung › Bàn phím › Bàn phím phần cứng › Tiếng Việt › Telex. Máy gõ gửi phím thô.")
                    Text("Trackpad: kéo 1 ngón di chuột; chạm nửa trái/phải để click trái/phải; 2 ngón kéo để cuộn dọc, ngang; chạm giữ rồi kéo để kéo thả. Thanh dọc bên phải để cuộn nhanh (bật/tắt trong Cài đặt).")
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
