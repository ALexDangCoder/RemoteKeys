// Self-check for Shared/Delta.swift. Run:
//   swiftc Shared/Delta.swift Checks/main.swift -o /tmp/rk-check && /tmp/rk-check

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

print("OK")
