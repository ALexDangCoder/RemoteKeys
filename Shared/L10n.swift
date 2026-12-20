import Foundation

/// Ngôn ngữ giao diện: code viết chữ tiếng Việt, `tr()` đổi sang tiếng Anh khi cần.
/// Khóa có `%@` khớp cả chuỗi đã chèn giá trị (vd. "Đã nối iPhone").
/// ponytail: bảng dịch tay trong code, chuyển sang String Catalog nếu thêm nhiều ngôn ngữ.
enum L10n {
    /// UserDefaults "language": 0 theo hệ thống, 1 tiếng Việt, 2 tiếng Anh.
    static var english: Bool {
        switch UserDefaults.standard.integer(forKey: "language") {
        case 1: false
        case 2: true
        default: !(Locale.preferredLanguages.first ?? "vi").hasPrefix("vi")
        }
    }

    static func translate(_ vi: String, english: Bool) -> String {
        guard english else { return vi }
        if let en = table[vi] { return en }
        for (re, en) in patterns {
            let ns = vi as NSString
            guard let m = re.firstMatch(in: vi, range: NSRange(location: 0, length: ns.length)) else { continue }
            var out = en
            for i in 1..<m.numberOfRanges {
                guard let r = out.range(of: "%@") else { break }
                out.replaceSubrange(r, with: ns.substring(with: m.range(at: i)))
            }
            return out
        }
        return vi
    }

    private static let patterns: [(NSRegularExpression, String)] = table.keys.filter { $0.contains("%@") }.map { key in
        let pattern = "^" + key.components(separatedBy: "%@").map(NSRegularExpression.escapedPattern).joined(separator: "(.*)") + "$"
        return (try! NSRegularExpression(pattern: pattern), table[key]!)
    }

    static let table: [String: String] = [
        // Trạng thái
        "Bluetooth: đang bật": "Bluetooth: on",
        "Bluetooth: đã kết nối": "Bluetooth: connected",
        "Bluetooth: chưa cho phép (Cài đặt › RemoteKeys)": "Bluetooth: not allowed (Settings › RemoteKeys)",
        "Bluetooth: đang tắt": "Bluetooth: off",
        "Bluetooth: không dùng được": "Bluetooth: unavailable",
        "Bluetooth lỗi: %@": "Bluetooth error: %@",
        "Đang tìm máy nhận (mở app, chọn Nhận Bluetooth)": "Looking for receiver (open the app, choose Receive Bluetooth)",
        "Đã nối, chờ ghép đôi ở máy nhận": "Connected, waiting for pairing on receiver",
        "Đang nối %@...": "Connecting %@...",
        "Đang khởi động…": "Starting…",
        "Đang chờ máy nhận…": "Waiting for receiver…",
        "Lỗi mạng: %@": "Network error: %@",
        "Đã nối %@": "Connected to %@",
        "Mất kết nối, đang chờ máy nhận…": "Disconnected, waiting for receiver…",
        "Đang bật Bluetooth...": "Turning on Bluetooth...",
        "Đang chờ máy gõ...": "Waiting for the typing phone...",
        "Chưa cho phép Bluetooth: Cài đặt › RemoteKeys › Bluetooth": "Bluetooth not allowed: Settings › RemoteKeys › Bluetooth",
        "Bluetooth đang tắt": "Bluetooth is off",
        "Bluetooth không dùng được": "Bluetooth unavailable",
        // Màn chính
        "Chế độ": "Mode",
        "Ẩn bàn phím": "Hide keyboard",
        "Hiện bàn phím": "Show keyboard",
        "Ô gõ": "Text field",
        "Nút Quay lại, Home, Đa nhiệm (Bluetooth)": "Back, Home, App switcher buttons (Bluetooth)",
        "Máy nhận": "Receiver",
        "iPhone/iPad: Quay lại và Đa nhiệm là nút chuột 4, 5. Trên máy nhận vào Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch › Thiết bị › RemoteKeys › Tùy chỉnh nút bổ sung, bấm nút trong app rồi chọn thao tác (Trình chuyển ứng dụng; Quay lại thì tạo cử chỉ vuốt từ mép trái). Lần đầu sau cập nhật cần quên thiết bị và ghép lại.": "iPhone/iPad: Back and App switcher are mouse buttons 4 and 5. On the receiver open Settings › Accessibility › Touch › AssistiveTouch › Devices › RemoteKeys › Customize Additional Buttons, press the button in this app, then pick an action (App Switcher; for Back, create a swipe-from-left-edge gesture). After this update, forget the device and pair again once.",
        "Quay lại": "Back",
        "Màn hình chính": "Home",
        "Đa nhiệm": "App switcher",
        "Enter xóa ô gõ": "Enter clears input",
        "Đang bật": "On",
        "Đang tắt": "Off",
        "Giữ để nói": "Hold to talk",
        "Không dùng được micro": "Microphone is not available",
        "Đang nghe… thả tay để gửi": "Listening… release to send",
        "Cần cho phép Micro và Nhận dạng giọng nói trong Cài đặt": "Allow Microphone and Speech Recognition in Settings",
        "Nhận dạng giọng nói chưa sẵn sàng": "Speech recognition is not available",
        "Hướng dẫn": "Help",
        "Nhận Bluetooth (máy này nhận chuột, phím)": "Receive Bluetooth (this phone gets mouse, keys)",
        "Cài đặt": "Settings",
        "Thêm": "More",
        "Cho phép máy này nhận phím gõ?": "Allow this device to receive keystrokes?",
        "Cho phép": "Allow",
        "Từ chối": "Deny",
        "Gõ ở đây": "Type here",
        "Gõ ở đây, chữ hiện bên máy nhận": "Type here, text appears on the receiver",
        "Chuột trái": "Left click",
        "Chuột phải": "Right click",
        "Thanh cuộn": "Scroll bar",
        "Lên": "Up",
        "Xuống": "Down",
        "Trái": "Left",
        "Phải": "Right",
        "Xóa": "Delete",
        "Xóa phía sau": "Forward delete",
        "Tiếng Việt · Telex": "Vietnamese · Telex",
        // Cài đặt
        "Chuột": "Mouse",
        "Độ nhạy": "Sensitivity",
        "Thanh cuộn cạnh trackpad": "Scroll bar beside trackpad",
        "Bàn phím": "Keyboard",
        "Enter xong thì xóa ô gõ": "Clear input after Enter",
        "Giao diện": "Appearance",
        "Hệ thống": "System",
        "Sáng": "Light",
        "Tối": "Dark",
        "Chỉ hiện biểu tượng": "Icons only",
        "Ẩn chữ trên các nút, dùng biểu tượng thay thế.": "Hide button labels and use icons instead.",
        "Ngôn ngữ": "Language",
        "Kết nối máy mới": "Connect new device",
        "Ngắt kết nối": "Disconnect",
        "Kết nối máy mới: trên máy kia mở RemoteKeys › ⋯ › Nhận Bluetooth. Quên hẳn: vào Cài đặt › Bluetooth của máy kia, chọn Quên thiết bị này.":
            "Connect new device: on the other phone open RemoteKeys › ⋯ › Receive Bluetooth. To forget it: on the other phone go to Settings › Bluetooth and choose Forget This Device.",
        "Xong": "Done",
        // Nhận Bluetooth
        "Nhận Bluetooth": "Receive Bluetooth",
        "1. Trên máy gõ: mở RemoteKeys, chọn Bluetooth ở thanh trên.": "1. On the typing phone: open RemoteKeys and choose Bluetooth at the top.",
        "2. Giữ màn hình này mở. Máy gõ sẽ tự nối sang.": "2. Keep this screen open. The typing phone connects automatically.",
        "3. Khi máy này hỏi Yêu cầu ghép đôi Bluetooth, bấm Ghép đôi.": "3. When this phone shows Bluetooth Pairing Request, tap Pair.",
        "4. Ghép xong thì đóng màn này, chuột và bàn phím vẫn chạy trong mọi app.": "4. After pairing, close this screen. Mouse and keyboard keep working in every app.",
        "Con trỏ chuột: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch.": "Mouse pointer: turn on Settings › Accessibility › Touch › AssistiveTouch.",
        // Hướng dẫn
        "Máy nhận (máy cần gõ chữ vào)": "Receiver (the phone you type into)",
        "1. Mở app RemoteKeys một lần, bấm Cho phép khi iOS hỏi quyền Mạng cục bộ.": "1. Open RemoteKeys once and tap Allow when iOS asks for Local Network access.",
        "2. Cài đặt › Cài đặt chung › Bàn phím › Bàn phím › Thêm bàn phím mới › RemoteKeys.": "2. Settings › General › Keyboard › Keyboards › Add New Keyboard › RemoteKeys.",
        "3. Chạm RemoteKeys trong danh sách, bật Cho phép truy cập đầy đủ.": "3. Tap RemoteKeys in the list and turn on Allow Full Access.",
        "4. Vào app bất kỳ, giữ nút quả địa cầu, chọn RemoteKeys, chạm tên máy gõ.": "4. In any app, hold the globe key, choose RemoteKeys, tap the typing phone's name.",
        "Máy gõ": "Typing phone",
        "1. Cùng Wi-Fi (hoặc hotspot) với máy nhận.": "1. Join the same Wi-Fi (or hotspot) as the receiver.",
        "2. Mở app RemoteKeys và để màn hình này mở.": "2. Open RemoteKeys and keep this screen open.",
        "3. Bấm Cho phép khi máy nhận kết nối, rồi gõ.": "3. Tap Allow when the receiver connects, then type.",
        "4. Phím ← ↑ ↓ → trên bàn phím di chuyển con trỏ ở máy nhận. Giữ để lặp.": "4. The ← ↑ ↓ → keys move the cursor on the receiver. Hold to repeat.",
        "5. Xoay ngang là tự dùng bàn phím 65% (Telex, nút VI/EN), xoay dọc là bàn phím iOS.": "5. Landscape switches to the 65% keyboard (Telex, VI/EN key); portrait uses the iOS keyboard.",
        "6. Cài đặt › Enter xong thì xóa ô gõ: bấm Enter xong ô gõ tự xóa chữ cũ. Nút ✕ trong ô xóa hết chữ vừa gõ, cả bên máy kia. Ẩn bớt nút trong Cài đặt.": "6. Settings › Clear input after Enter: the input clears old text after Enter. The ✕ in the input deletes everything you typed, on the other device too. Hide buttons in Settings.",
        "Xoay ngang, hiện bàn phím 65%: chạm phím để gõ, lướt trên phím để di chuột, thanh dọc bên phải để cuộn, hai nút phía trên là chuột trái/phải (giữ nút rồi lướt để kéo thả).": "Landscape with the 65% keyboard: tap keys to type, swipe over the keys to move the mouse, use the right bar to scroll; the two buttons above are left/right click (hold one and swipe to drag).",
        "Xóa hết chữ": "Clear all text",
        "Lướt trên bàn phím 65% để di chuột": "Swipe on the 65% keyboard to move the mouse",
        "Hiện trên màn hình": "Show on screen",
        "Trạng thái kết nối": "Connection status",
        "Nút giữ để nói": "Hold-to-talk button",
        "Nút ✕ xóa hết chữ (cả máy kia)": "✕ button: clear all text (both sides)",
        "7. Giữ nút mic để nói, thả tay thì chữ gửi sang máy kia (chọn tiếng Việt hoặc tiếng Anh trong Cài đặt › Giọng nói). Dùng được cả hai chế độ.": "7. Hold the mic button to talk; release to send the text to the other device (pick Vietnamese or English in Settings › Voice). Works in both modes.",
        "Giọng nói": "Voice",
        "Theo app": "App language",
        "Ngôn ngữ nghe khi giữ nút mic.": "Language heard while holding the mic button.",
        "Chế độ Bluetooth (chuột + bàn phím, dùng được với AnyDesk)": "Bluetooth mode (mouse + keyboard, works with AnyDesk)",
        "1. Máy gõ: chọn Bluetooth ở thanh trên, cho phép quyền Bluetooth.": "1. Typing phone: choose Bluetooth at the top and allow Bluetooth access.",
        "2. Máy kia: mở RemoteKeys, menu ⋯ › Nhận Bluetooth. Máy gõ tự nối sang, máy kia bấm Ghép đôi. Ghép xong thì đóng màn đó được.": "2. Other phone: open RemoteKeys, menu ⋯ › Receive Bluetooth. The typing phone connects; tap Pair on the other phone, then you can close that screen.",
        "3. Máy kia là iPhone/iPad: bật Cài đặt › Trợ năng › Cảm ứng › AssistiveTouch để hiện con trỏ.": "3. If the other device is an iPhone/iPad: turn on Settings › Accessibility › Touch › AssistiveTouch to show the pointer.",
        "4. Gõ tiếng Việt: trên máy kia vào Cài đặt › Cài đặt chung › Bàn phím › Bàn phím phần cứng › Tiếng Việt › Telex. Máy gõ gửi phím thô.": "4. Vietnamese typing: on the other device go to Settings › General › Keyboard › Hardware Keyboard › Vietnamese › Telex. The typing phone sends raw keys.",
        "Trackpad: kéo 1 ngón di chuột; chạm nửa trái/phải để click trái/phải; 2 ngón kéo để cuộn dọc, ngang; chạm giữ rồi kéo để kéo thả. Thanh dọc bên phải để cuộn nhanh (bật/tắt trong Cài đặt).": "Trackpad: drag one finger to move; tap the left/right half to left/right click; drag two fingers to scroll both ways; touch and hold then drag to drag and drop. The bar on the right scrolls quickly (toggle in Settings).",
        "5. Không ghép được: xóa thiết bị kia trong Cài đặt › Bluetooth của cả hai máy rồi làm lại. Để app mở trên máy gõ.": "5. Can't pair: remove the other device in Settings › Bluetooth on both phones and try again. Keep the app open on the typing phone.",
        "Lưu ý": "Note",
        "Dữ liệu gõ gửi qua Wi-Fi chưa mã hóa. Không gõ mật khẩu trên mạng công cộng.": "Keystrokes over Wi-Fi are not encrypted. Don't type passwords on public networks.",
        // Bàn phím máy nhận
        "Bàn phím tiếp theo": "Next keyboard",
        "Cần bật Cho phép truy cập đầy đủ: Cài đặt › Cài đặt chung › Bàn phím › RemoteKeys.": "Turn on Allow Full Access: Settings › General › Keyboard › RemoteKeys.",
        "Đang tìm máy gõ… (mở app RemoteKeys trên máy kia)": "Looking for the typing phone… (open RemoteKeys on it)",
        "Lỗi tìm máy: %@": "Discovery error: %@",
        "Chưa thấy máy gõ nào. Hai máy cùng Wi-Fi chưa?": "No typing phone found. Are both on the same Wi-Fi?",
        "Đang nối %@…": "Connecting %@…",
        "Đang nhận từ %@": "Receiving from %@",
        "Đang chờ %@: %@": "Waiting for %@: %@",
        "Lỗi kết nối: %@": "Connection error: %@",
        "Máy gõ đã ngắt. Chạm tên máy để nối lại.": "Typing phone disconnected. Tap its name to reconnect.",
    ]
}

func tr(_ vi: String) -> String { L10n.translate(vi, english: L10n.english) }
