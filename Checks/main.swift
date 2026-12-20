// Self-check for Shared/Delta.swift. Run:
//   swiftc Shared/Delta.swift RemoteKeys/Telex.swift Checks/main.swift -o /tmp/rk-check && /tmp/rk-check

import Foundation

func apply(_ d: Delta, to s: String) -> String {
    String(s.dropLast(d.del)) + d.ins
}

let cases: [(String, String)] = [
    ("", "Xin"),                 // gõ thêm
    ("Xin chào", "Xin ch"),      // xóa
    ("Tieng", "Tiêng"),          // Telex sửa giữa từ
    ("Tiêng", "Tiếng"),          // thêm dấu thanh
    ("ab", "aXb"),               // dán giữa chuỗi
    ("hi 👨‍👩‍👧", "hi"),             // emoji ZWJ = 1 ký tự
    ("dòng 1", "dòng 1\ndòng 2"),
]
for (old, new) in cases {
    let d = diff(old: old, new: new)
    assert(apply(d, to: old) == new, "diff sai: \(old) -> \(new): \(d)")
}
assert(diff(old: "hi 👨‍👩‍👧", new: "hi") == Delta(del: 2, ins: ""))
assert(diff(old: "Tiêng", new: "Tiếng") == Delta(del: 3, ins: "ếng"))

var buf = Delta(del: 1, ins: "a\nb").line + Delta(del: 0, ins: "c").line + Data("garbage\n{\"del\":2".utf8)
assert(takeDeltas(from: &buf) == [Delta(del: 1, ins: "a\nb"), Delta(del: 0, ins: "c")])
buf.append(Data(",\"ins\":\"\"}\n".utf8))
assert(takeDeltas(from: &buf) == [Delta(del: 2, ins: "")])
assert(buf.isEmpty)

// Delta có phím mũi tên: key nil không xuất hiện trong JSON, key có thì đi qua dây nguyên vẹn.
assert(!String(decoding: Delta(del: 1, ins: "a").line, as: UTF8.self).contains("key"))
var kbuf = Delta(del: 0, ins: "", key: "up").line
assert(takeDeltas(from: &kbuf) == [Delta(del: 0, ins: "", key: "up")])
assert(!Delta(del: 0, ins: "", key: "left").isEmpty)

/// Bấm phím trên chuỗi `s` với con trỏ ở vị trí UTF-16 `cur`, trả vị trí mới.
func press(_ key: String, _ s: String, _ cur: Int) -> Int {
    let u = Array(s.utf16)
    let before = String(decoding: u[..<cur], as: UTF16.self)
    let after = String(decoding: u[cur...], as: UTF16.self)
    return cur + cursorOffset(key: key, before: before, after: after)
}
assert(press("left", "abc", 2) == 1)
assert(press("left", "abc", 0) == 0)
assert(press("right", "abc", 3) == 3)
assert(press("left", "a😀", 3) == 1)          // emoji = 2 đơn vị UTF-16
assert(press("right", "Tiếng", 2) == 3)
assert(press("up", "abc\nde", 6) == 2)        // giữ cột 2
assert(press("up", "ab\nxyz", 6) == 2)        // dòng trên ngắn hơn: về cuối dòng trên
assert(press("up", "abc", 2) == 0)             // dòng đầu: về đầu
assert(press("down", "abc\nde", 1) == 5)      // giữ cột 1
assert(press("down", "abcd\nx", 3) == 6)      // dòng dưới ngắn hơn: về cuối
assert(press("down", "abc", 1) == 3)           // dòng cuối: về cuối
assert(press("up", "😀b\nxyz", 7) == 3)       // cột 1 sau emoji

assert(press("home", "abc\nde", 6) == 4)
assert(press("home", "abc", 2) == 0)
assert(press("end", "abc\nde", 1) == 3)
assert(press("end", "abc", 1) == 3)
assert(press("pgup", "a\nb\nc", 5) == 0)   // lên tới dòng đầu rồi về đầu văn bản
assert(press("pgdn", "a\nb\nc", 0) == 5)
let many = (1...20).map(String.init).joined(separator: "\n")
assert(press("pgdn", many, 0) == Array(many.utf16).count - (many.split(separator: "\n").dropFirst(pageLines).joined(separator: "\n").utf16.count))

// Telex
func tx(_ s: String) -> String { var t = Telex(); s.forEach { t.type($0) }; return t.text }
let telexCases: [(String, String)] = [
    ("tieengs", "tiếng"), ("vieetj", "việt"), ("dduwowngf", "đường"), ("hoaf", "hòa"),
    ("toans", "toán"), ("hoasn", "hoán"), ("nguyeenx", "nguyễn"), ("quas", "quá"),
    ("giaf", "già"), ("gif", "gì"), ("aaa", "aa"), ("ass", "as"), ("asz", "a"),
    ("Vieetj", "Việt"), ("DDAAU", "ĐÂU"), ("khoong", "không"), ("truwowcs", "trước"),
    ("truowcs", "trước"), ("muwa", "mưa"), ("nguwowif", "người"), ("thuyr", "thủy"),
    ("ngoaif", "ngoài"), ("khuyas", "khuýa"), ("ddd", "dd"), ("w", "ư"), ("xoawn", "xoăn"),
]
for (keys, want) in telexCases {
    assert(tx(keys) == want, "telex \(keys) -> \(tx(keys)), muốn \(want)")
}
var bs = Telex()
"tieengs".forEach { bs.type($0) }
assert(bs.backspace() && bs.text == "tiến")
var empty = Telex()
assert(!empty.backspace())

// HID: ký tự → mã phím US
assert(HIDKeys.usage(for: "a")! == (0x04, false))
assert(HIDKeys.usage(for: "Z")! == (0x1D, true))
assert(HIDKeys.usage(for: "0")! == (0x27, false))
assert(HIDKeys.usage(for: "!")! == (0x1E, true))
assert(HIDKeys.usage(for: "?")! == (0x38, true))
assert(HIDKeys.usage(for: "\n")! == (0x28, false))
assert(HIDKeys.usage(for: "â") == nil)
assert(HIDKeys.reportMap.count == 116)

// Dịch: khớp nguyên câu và câu có giá trị chèn
assert(L10n.translate("Cài đặt", english: true) == "Settings")
assert(L10n.translate("Cài đặt", english: false) == "Cài đặt")
assert(L10n.translate("Đã nối iPhone của Tùng", english: true) == "Connected to iPhone của Tùng")
assert(L10n.translate("Đang chờ Máy A: timeout", english: true) == "Waiting for Máy A: timeout")
assert(L10n.translate("Đã nối, chờ ghép đôi ở máy nhận", english: true) == "Connected, waiting for pairing on receiver")
assert(L10n.translate("chưa có trong bảng", english: true) == "chưa có trong bảng")

// Telex cho Bluetooth
assert(Telex.keystrokes(for: "việt") == "vieetj")
assert(Telex.keystrokes(for: "Tiếng Việt có dấu.") == "Tieengs Vieetj cos daaus.")
assert(Telex.keystrokes(for: "người đường") == "nguwowif dduwowngf")
assert(Telex.keystrokes(for: "abc 123") == "abc 123")

// Nút đa nhiệm
assert(HIDKeys.system("home", android: false)! == (HIDKeys.gui, 0x0B))
assert(HIDKeys.system("back", android: true)! == (0, 0x29))
assert(HIDKeys.system("nope", android: true) == nil)
assert(HIDKeys.system("back", android: false) == nil && HIDKeys.iosMouseButton["back"] == 0x08)

print("OK")
