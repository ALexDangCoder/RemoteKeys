import Foundation

/// Bảng phím HID (US layout) và report descriptor. Không phụ thuộc CoreBluetooth để Checks chạy được.
enum HIDKeys {
    static let keyboardID: UInt8 = 1
    static let mouseID: UInt8 = 2
    static let leftShift: UInt8 = 0x02
    static let backspace: UInt8 = 0x2A

    /// Report 1: bàn phím 8 byte (modifier, reserved, 6 phím).
    /// Report 2: chuột 5 byte (5 nút, X, Y, wheel, cuộn ngang AC Pan; số có dấu -127...127).
    /// Nút 4, 5 dùng cho Quay lại / Đa nhiệm trên iPhone (gán trong AssistiveTouch).
    static let reportMap = Data([
        0x05, 0x01, 0x09, 0x06, 0xA1, 0x01, 0x85, keyboardID,
        0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x08, 0x81, 0x02,
        0x95, 0x01, 0x75, 0x08, 0x81, 0x01,
        0x95, 0x06, 0x75, 0x08, 0x15, 0x00, 0x25, 0x65, 0x05, 0x07, 0x19, 0x00, 0x29, 0x65, 0x81, 0x00,
        0xC0,
        0x05, 0x01, 0x09, 0x02, 0xA1, 0x01, 0x85, mouseID, 0x09, 0x01, 0xA1, 0x00,
        0x05, 0x09, 0x19, 0x01, 0x29, 0x05, 0x15, 0x00, 0x25, 0x01, 0x95, 0x05, 0x75, 0x01, 0x81, 0x02,
        0x95, 0x01, 0x75, 0x03, 0x81, 0x01,
        0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x09, 0x38, 0x15, 0x81, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x03, 0x81, 0x06,
        0x05, 0x0C, 0x0A, 0x38, 0x02, 0x15, 0x81, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x01, 0x81, 0x06,
        0xC0, 0xC0,
    ])

    private static let plain: [Character: UInt8] = {
        var m: [Character: UInt8] = [:]
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { m[c] = 0x04 + UInt8(i) }
        for (i, c) in "1234567890".enumerated() { m[c] = 0x1E + UInt8(i) }
        let rest: [(Character, UInt8)] = [("\n", 0x28), ("\t", 0x2B), (" ", 0x2C), ("-", 0x2D), ("=", 0x2E),
            ("[", 0x2F), ("]", 0x30), ("\\", 0x31), (";", 0x33), ("'", 0x34), ("`", 0x35), (",", 0x36),
            (".", 0x37), ("/", 0x38)]
        for (c, u) in rest { m[c] = u }
        return m
    }()
    /// Ký tự cần Shift → phím gốc.
    private static let shifted: [Character: Character] = Dictionary(uniqueKeysWithValues:
        zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ!@#$%^&*()_+{}|:\"~<>?", "abcdefghijklmnopqrstuvwxyz1234567890-=[]\\;'`,./"))

    /// (mã phím, cần Shift) cho một ký tự; nil nếu bàn phím US không gõ được (vd. chữ có dấu).
    static func usage(for c: Character) -> (UInt8, Bool)? {
        if let u = plain[c] { return (u, false) }
        if let base = shifted[c], let u = plain[base] { return (u, true) }
        if c == "\r\n" { return (0x28, false) }
        return nil
    }

    static let gui: UInt8 = 0x08, alt: UInt8 = 0x04

    /// Nút đa nhiệm = phím tắt bàn phím của máy nhận: (modifier, usage). Không cần đổi Report Map nên khỏi ghép đôi lại.
    /// iPhone không có phím tắt Quay lại / Đa nhiệm: hai nút đó gửi nút chuột 4, 5 (xem BluetoothHID.system).
    static func system(_ action: String, android: Bool) -> (UInt8, UInt8)? {
        switch (action, android) {
        case ("home", false): return (gui, 0x0B)     // Cmd+H
        case ("home", true): return (gui, 0x28)      // Meta+Enter
        case ("switcher", true): return (gui, 0x2B)  // Meta+Tab: Gần đây
        case ("back", true): return (0, 0x29)        // Esc
        default: return nil
        }
    }

    /// iPhone/iPad: Quay lại = nút chuột 4, Đa nhiệm = nút chuột 5.
    static let iosMouseButton: [String: UInt8] = ["back": 0x08, "switcher": 0x10]

    static let nav: [String: UInt8] = [
        "right": 0x4F, "left": 0x50, "down": 0x51, "up": 0x52,
        "home": 0x4A, "pgup": 0x4B, "delete": 0x4C, "end": 0x4D, "pgdn": 0x4E,
    ]
}
