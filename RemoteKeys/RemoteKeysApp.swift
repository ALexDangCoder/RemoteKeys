import SwiftUI

@main
struct RemoteKeysApp: App {
    @State private var sender = Sender()

    var body: some Scene {
        WindowGroup { ContentView(sender: sender) }
    }
}

struct ContentView: View {
    let sender: Sender
    @Environment(\.scenePhase) private var phase
    @Environment(\.verticalSizeClass) private var verticalSize
    @State private var clearToken = 0
    @State private var showHelp = false

    var body: some View {
        NavigationStack {
            TypingView(onDelta: sender.send, clearToken: clearToken, landscape: verticalSize == .compact)
                .padding(.horizontal)
                .navigationTitle(sender.status)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Hướng dẫn") { showHelp = true }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Xóa ô") { clearToken += 1 }
                    }
                }
                .sheet(isPresented: $showHelp) { HelpView() }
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
        .onChange(of: phase, initial: true) { _, p in
            if p == .active { sender.start() } else { sender.stop() }
        }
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
                }
                Section("Lưu ý") {
                    Text("Dữ liệu gõ gửi qua Wi-Fi chưa mã hóa. Không gõ mật khẩu trên mạng công cộng.")
                }
            }
            .navigationTitle("Hướng dẫn")
        }
    }
}
