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
    @State private var showHelp = false
    @State private var showReceive = false
    @State private var showSettings = false
    @State private var keyboardShown = !UserDefaults.standard.bool(forKey: "bluetooth")
    @AppStorage("scrollStrip") private var scrollStrip = true
    @AppStorage("language") private var language = 0
    @AppStorage("iconOnly") private var iconOnly = false
    @State private var dictation = Dictation()
    @State private var dictated = Dictated()
    @State private var micHeld = false
    /// Bàn phím 65% đang dùng: không có thanh mũi tên iOS nên nút mic nằm cạnh ô gõ.
    @State private var using65 = false
    @State private var clearAllToken = 0
    @State private var nav = (id: 0, key: "")
    // Ẩn/hiện từng thành phần, chỉnh trong Cài đặt.
    @AppStorage("showStatus") private var showStatus = true
    @AppStorage("showMic") private var showMic = true
    @AppStorage("showClearAll") private var showClearAll = true
    @AppStorage("keyboardMouse") private var keyboardMouse = true
    /// Ẩn ô gõ chỉ ẩn phần nhìn: ô vẫn giữ bàn phím và vẫn gửi chữ.
    @AppStorage("showField") private var showField = true
    @AppStorage("multitaskKeys") private var multitaskKeys = false

    var body: some View {
        // Ngang + bàn phím 65% đang hiện: bàn phím thành trackpad, nhường chỗ cho ô gõ.
        let compact = verticalSize == .compact && keyboardShown
        NavigationStack {
            // Hàng ô gõ gập (ô ẩn + bàn phím hiện) thì bỏ khoảng cách, khỏi dư lề trên thanh mũi tên.
            VStack(spacing: !showField && keyboardShown ? 0 : 12) {
                if bluetooth && !compact {
                    HStack(spacing: 8) {
                        TrackpadView(hid: hid)
                            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
                        if scrollStrip { ScrollStrip(hid: hid) }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    if showField {
                    typingView
                        .padding(.leading, 8)
                        .padding(.trailing, showClearAll ? 36 : 8)
                        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                        .overlay(alignment: bluetooth ? .trailing : .topTrailing) {
                            if showClearAll {
                                Button { clearAllToken += 1 } label: {
                                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                                        .frame(width: 36, height: 44)
                                }
                                .accessibilityLabel(tr("Xóa hết chữ"))
                            }
                        }
                    }
                    // Bàn phím iOS đang hiện thì các nút nằm trên thanh mũi tên, ô gõ dài hết.
                    // Ô gõ thấp (Bluetooth) thì các nút nằm ngang cho vừa.
                    // Ô gõ ẩn: hiện ← ↑ ↓ → thay chỗ (bàn phím hiện thì đã có trên thanh mũi tên).
                    if !showField && !keyboardShown {
                        ForEach([("arrow.left", "left", "Trái"), ("arrow.up", "up", "Lên"),
                                 ("arrow.down", "down", "Xuống"), ("arrow.right", "right", "Phải")], id: \.1) { icon, key, label in
                            Button { nav = (nav.id + 1, key) } label: {
                                Image(systemName: icon).font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity).frame(height: 48)
                                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                            }
                            .buttonRepeatBehavior(.enabled)
                            .accessibilityLabel(tr(label))
                        }
                    }
                    if !showField && !keyboardShown && multitaskKeys && bluetooth {
                        ForEach([("arrow.uturn.backward", "back", "Quay lại"), ("house", "home", "Màn hình chính"),
                                 ("square.stack", "switcher", "Đa nhiệm")], id: \.1) { icon, key, label in
                            Button { hid.system(key) } label: {
                                Image(systemName: icon).font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity).frame(height: 48)
                                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                            }
                            .accessibilityLabel(tr(label))
                        }
                    }
                    // Ô gõ ẩn + bàn phím đang hiện: gập cả hàng, khỏi để lại khoảng trống trên bàn phím.
                    if !keyboardShown || (using65 && showField) {
                    (bluetooth ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))) {
                        if showMic { micButton }
                        if bluetooth {
                            // Ẩn bàn phím để trackpad to hơn.
                            Button { keyboardShown.toggle() } label: {
                                // Cùng kiểu ô gõ: khối bo góc 12, rộng bằng thanh cuộn.
                                Image(systemName: keyboardShown ? "keyboard.chevron.compact.down" : "keyboard")
                                    .font(.body.weight(.semibold))
                                    .frame(width: 52, height: 48)
                                    .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
                            }
                            .accessibilityLabel(tr(keyboardShown ? "Ẩn bàn phím" : "Hiện bàn phím"))
                        }
                    }
                    }
                }
                .frame(maxHeight: !showField && keyboardShown ? 0 : bluetooth ? 48 : .infinity)
                // Ô gõ ẩn vẫn phải có trong cây view để giữ bàn phím và gửi chữ: nằm nền, không chiếm chỗ.
                .background { if !showField { typingView.frame(width: 1, height: 1).opacity(0) } }
            }
            .overlay { if dictation.listening || dictation.error != nil { dictationBanner } }
            // Đổi ngôn ngữ / chỉ biểu tượng thì dựng lại phần UIKit (bàn phím, nhãn trackpad).
            .id("\(language)-\(iconOnly)-\(keyboardMouse)-\(scrollStrip)-\(showMic)-\(showField)-\(multitaskKeys)")
            .padding(.horizontal, bluetooth ? 10 : 16)
            .padding(.bottom, 8)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker(tr("Chế độ"), selection: $bluetooth) {
                        if iconOnly {
                            Image(systemName: "wifi").accessibilityLabel("Wi-Fi").tag(false)
                            Image(systemName: "dot.radiowaves.left.and.right").accessibilityLabel("Bluetooth").tag(true)
                        } else {
                            Text("Wi-Fi").tag(false)
                            Text("Bluetooth").tag(true)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: iconOnly ? 140 : 220)
                }
                // Trạng thái gọn trên thanh trên; chạm để xem chữ đầy đủ.
                ToolbarItem(placement: .topBarLeading) {
                    if showStatus {
                        let status = bluetooth ? hid.status : sender.status
                        Menu {
                            Text(tr(status))
                        } label: {
                            StatusPill(text: status, connected: bluetooth ? hid.isConnected : sender.isConnected, iconOnly: true)
                        }
                    }
                }
                .noGlass()
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(tr("Hướng dẫn"), systemImage: "questionmark.circle") { showHelp = true }
                        Button(tr("Nhận Bluetooth (máy này nhận chuột, phím)"), systemImage: "dot.radiowaves.left.and.right") { showReceive = true }
                        Button(tr("Cài đặt"), systemImage: "gearshape") { showSettings = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(tr("Thêm"))
                }
                .noGlass()
            }
            .sheet(isPresented: $showHelp) { HelpView() }
            .sheet(isPresented: $showReceive) { ReceiveView() }
            .sheet(isPresented: $showSettings) { SettingsView(hid: hid) }
            // Setter rỗng: hai nút tự gọi accept, tránh SwiftUI gọi accept(false) trước nút.
            .alert(tr("Cho phép máy này nhận phím gõ?"),
                   isPresented: Binding(get: { sender.pending != nil }, set: { _ in })) {
                Button(tr("Cho phép")) { sender.accept(true) }
                Button(tr("Từ chối"), role: .cancel) { sender.accept(false) }
            } message: {
                Text(sender.pendingName)
            }
        }
        .preferredColorScheme([nil, .light, .dark][appearance])
        // Chỉ quảng bá khi app đang mở, để máy nhận không thấy chính nó trong danh sách.
        .onChange(of: phase, initial: true) { _, _ in applyMode() }
        .onAppear { [$dictated] in dictation.onText = { $dictated.wrappedValue = Dictated(token: $dictated.wrappedValue.token + 1, text: $0) } }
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
    @AppStorage("language") private var language = 0
    @AppStorage("iconOnly") private var iconOnly = false
    @AppStorage("voiceLang") private var voiceLang = 0
    @AppStorage("showStatus") private var showStatus = true
    @AppStorage("showMic") private var showMic = true
    @AppStorage("showClearAll") private var showClearAll = true
    @AppStorage("keyboardMouse") private var keyboardMouse = true
    @AppStorage("showField") private var showField = true
    @AppStorage("multitaskKeys") private var multitaskKeys = false
    @AppStorage("targetOS") private var targetOS = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Chuột")) {
                    VStack(alignment: .leading) {
                        LabeledContent(tr("Độ nhạy"), value: mouseSpeed.formatted(.number.precision(.fractionLength(1))))
                        Slider(value: $mouseSpeed, in: 0.5...4, step: 0.1) {
                            Text(tr("Độ nhạy"))
                        } minimumValueLabel: {
                            Image(systemName: "tortoise")
                        } maximumValueLabel: {
                            Image(systemName: "hare")
                        }
                    }
                    Toggle(tr("Thanh cuộn cạnh trackpad"), isOn: $scrollStrip)
                    Toggle(tr("Lướt trên bàn phím 65% để di chuột"), isOn: $keyboardMouse)
                }
                Section(tr("Bàn phím")) {
                    Toggle(tr("Enter xong thì xóa ô gõ"), isOn: $clearOnEnter)
                }
                Section {
                    Toggle(tr("Ô gõ"), isOn: $showField)
                    Toggle(tr("Nút Quay lại, Home, Đa nhiệm (Bluetooth)"), isOn: $multitaskKeys)
                    if multitaskKeys {
                        Picker(tr("Máy nhận"), selection: $targetOS) {
                            Text("iPhone / iPad").tag(0)
                            Text("Android").tag(1)
                        }
                        .pickerStyle(.segmented)
                        if targetOS == 0 {
                            Text(tr("iPhone/iPad: Quay lại và Đa nhiệm là nút chuột 4, 5. Trên máy nhận vào Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch › Thiết bị › RemoteKeys › Tùy chỉnh nút bổ sung, bấm nút trong app rồi chọn thao tác (Trình chuyển ứng dụng; Quay lại thì tạo cử chỉ vuốt từ mép trái). Lần đầu sau cập nhật cần quên thiết bị và ghép lại."))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Toggle(tr("Trạng thái kết nối"), isOn: $showStatus)
                    Toggle(tr("Nút giữ để nói"), isOn: $showMic)
                    Toggle(tr("Nút ✕ xóa hết chữ (cả máy kia)"), isOn: $showClearAll)
                } header: {
                    Text(tr("Hiện trên màn hình"))
                }
                Section {
                    Picker(tr("Giao diện"), selection: $appearance) {
                        Text(tr("Hệ thống")).tag(0)
                        Text(tr("Sáng")).tag(1)
                        Text(tr("Tối")).tag(2)
                    }
                    .pickerStyle(.segmented)
                    Toggle(tr("Chỉ hiện biểu tượng"), isOn: $iconOnly)
                } header: {
                    Text(tr("Giao diện"))
                } footer: {
                    Text(tr("Ẩn chữ trên các nút, dùng biểu tượng thay thế."))
                }
                Section(tr("Ngôn ngữ") + " / Language") {
                    Picker(tr("Ngôn ngữ"), selection: $language) {
                        Text(tr("Hệ thống")).tag(0)
                        Text("Tiếng Việt").tag(1)
                        Text("English").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Picker(tr("Giọng nói"), selection: $voiceLang) {
                        Text(tr("Theo app")).tag(0)
                        Text("Tiếng Việt").tag(1)
                        Text("English").tag(2)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(tr("Giọng nói"))
                } footer: {
                    Text(tr("Ngôn ngữ nghe khi giữ nút mic."))
                }
                // Bật/tắt Bluetooth bằng thanh Wi-Fi | Bluetooth ở màn chính.
                if bluetooth { Section {
                    StatusPill(text: hid.status, connected: hid.isConnected)
                    Button(tr("Kết nối máy mới"), systemImage: "plus.circle") { hid.restart() }
                    Button(tr("Ngắt kết nối"), systemImage: "xmark.circle", role: .destructive) { bluetooth = false }
                } header: {
                    Text(tr("Bluetooth"))
                } footer: {
                    Text(tr("Kết nối máy mới: trên máy kia mở RemoteKeys › ⋯ › Nhận Bluetooth. Quên hẳn: vào Cài đặt › Bluetooth của máy kia, chọn Quên thiết bị này."))
                } }
            }
            .navigationTitle(tr("Cài đặt"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Xong")) { dismiss() } }
        }
        .preferredColorScheme([nil, .light, .dark][appearance])
    }
}

/// Trạng thái kết nối: chấm xanh khi đã nối, cam khi đang chờ, đỏ khi lỗi.
struct StatusPill: View {
    let text: String
    let connected: Bool
    var iconOnly = false

    private var color: Color {
        if connected { return .green }
        let bad = ["Lỗi", "lỗi", "tắt", "không dùng", "chưa cho phép"].contains { text.contains($0) }
        return bad ? .red : .orange
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            if iconOnly {
                Image(systemName: connected ? "link" : "link.badge.plus").foregroundStyle(color)
            } else {
                Text(tr(text)).lineLimit(2)
            }
        }
        .accessibilityLabel(tr(text))
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(color.opacity(0.12), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}

extension ContentView {
    private var typingView: some View {
        // Đọc hid.isOn lúc gửi: closure này giữ nguyên suốt đời TypingView.
        TypingView(onDelta: { [sender, hid] d in hid.isOn ? hid.send(d) : sender.send(d) }, hid: hid,
                   clearAllToken: clearAllToken, nav: nav, landscape: verticalSize == .compact,
                   bluetooth: bluetooth, clearOnEnter: clearOnEnter, dictated: dictated,
                   onMic: { [dictation] down in
                       UIImpactFeedbackGenerator(style: down ? .medium : .light).impactOccurred()
                       down ? dictation.start() : dictation.stop()
                   },
                   keyboardShown: $keyboardShown, sheetOpen: showSettings || showHelp || showReceive,
                   using65: $using65)
    }

    /// Giữ để nói, thả tay thì gửi chữ.
    private var micButton: some View {
        Image(systemName: dictation.listening ? "mic.fill" : "mic")
            .font(.body.weight(.semibold))
            .foregroundStyle(dictation.listening ? .white : Color.accentColor)
            .frame(width: 52, height: 48)
            .background(dictation.listening ? Color.red : Color(.secondarySystemBackground), in: .rect(cornerRadius: 12))
            .scaleEffect(dictation.listening ? 1.1 : 1)
            .animation(.spring(duration: 0.2), value: dictation.listening)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !micHeld else { return }
                    micHeld = true
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    dictation.start()
                }
                .onEnded { _ in
                    micHeld = false
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dictation.stop()
                })
            .accessibilityLabel(tr("Giữ để nói"))
            .accessibilityAddTraits(.isButton)
    }

    private var dictationBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: dictation.error == nil ? "waveform" : "exclamationmark.triangle.fill")
                .foregroundStyle(dictation.error == nil ? .red : .orange)
                .symbolEffect(.variableColor.iterative, isActive: dictation.listening)
            let text = dictation.error ?? (dictation.partial.isEmpty ? (iconOnly ? "" : tr("Đang nghe… thả tay để gửi")) : dictation.partial)
            if !text.isEmpty {
                Text(text).lineLimit(5).truncationMode(.head)
            }
        }
        .font(.callout)
        .padding(14)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .shadow(radius: 8, y: 2)
        .padding(.horizontal, 24)
        .allowsHitTesting(false)
    }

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
                Section(tr("Máy nhận (máy cần gõ chữ vào)")) {
                    Text(tr("1. Mở app RemoteKeys một lần, bấm Cho phép khi iOS hỏi quyền Mạng cục bộ."))
                    Text(tr("2. Cài đặt › Cài đặt chung › Bàn phím › Bàn phím › Thêm bàn phím mới › RemoteKeys."))
                    Text(tr("3. Chạm RemoteKeys trong danh sách, bật Cho phép truy cập đầy đủ."))
                    Text(tr("4. Vào app bất kỳ, giữ nút quả địa cầu, chọn RemoteKeys, chạm tên máy gõ."))
                }
                Section(tr("Máy gõ")) {
                    Text(tr("1. Cùng Wi-Fi (hoặc hotspot) với máy nhận."))
                    Text(tr("2. Mở app RemoteKeys và để màn hình này mở."))
                    Text(tr("3. Bấm Cho phép khi máy nhận kết nối, rồi gõ."))
                    Text(tr("4. Phím ← ↑ ↓ → trên bàn phím di chuyển con trỏ ở máy nhận. Giữ để lặp."))
                    Text(tr("5. Xoay ngang là tự dùng bàn phím 65% (Telex, nút VI/EN), xoay dọc là bàn phím iOS."))
                    Text(tr("6. Cài đặt › Enter xong thì xóa ô gõ: bấm Enter xong ô gõ tự xóa chữ cũ. Nút ✕ trong ô xóa hết chữ vừa gõ, cả bên máy kia. Ẩn bớt nút trong Cài đặt."))
                    Text(tr("7. Giữ nút mic để nói, thả tay thì chữ gửi sang máy kia (chọn tiếng Việt hoặc tiếng Anh trong Cài đặt › Giọng nói). Dùng được cả hai chế độ."))
                }
                Section(tr("Chế độ Bluetooth (chuột + bàn phím, dùng được với AnyDesk)")) {
                    Text(tr("1. Máy gõ: chọn Bluetooth ở thanh trên, cho phép quyền Bluetooth."))
                    Text(tr("2. Máy kia: mở RemoteKeys, menu ⋯ › Nhận Bluetooth. Máy gõ tự nối sang, máy kia bấm Ghép đôi. Ghép xong thì đóng màn đó được."))
                    Text(tr("3. Máy kia là iPhone/iPad: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch để hiện con trỏ."))
                    Text(tr("4. Gõ tiếng Việt: trên máy kia vào Cài đặt › Cài đặt chung › Bàn phím › Bàn phím phần cứng › Tiếng Việt › Telex. Máy gõ gửi phím thô."))
                    Text(tr("Trackpad: kéo 1 ngón di chuột; chạm nửa trái/phải để click trái/phải; 2 ngón kéo để cuộn dọc, ngang; chạm giữ rồi kéo để kéo thả. Thanh dọc bên phải để cuộn nhanh (bật/tắt trong Cài đặt)."))
                    Text(tr("Xoay ngang, hiện bàn phím 65%: chạm phím để gõ, lướt trên phím để di chuột, thanh dọc bên phải để cuộn, hai nút phía trên là chuột trái/phải (giữ nút rồi lướt để kéo thả)."))
                    Text(tr("5. Không ghép được: xóa thiết bị kia trong Cài đặt › Bluetooth của cả hai máy rồi làm lại. Để app mở trên máy gõ."))
                }
                Section(tr("Lưu ý")) {
                    Text(tr("Dữ liệu gõ gửi qua Wi-Fi chưa mã hóa. Không gõ mật khẩu trên mạng công cộng."))
                }
            }
            .navigationTitle(tr("Hướng dẫn"))
        }
    }
}

extension ToolbarContent {
    /// Bỏ lớp kính bọc quanh nút trên thanh (iOS 26+).
    @ToolbarContentBuilder func noGlass() -> some ToolbarContent {
        if #available(iOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}
