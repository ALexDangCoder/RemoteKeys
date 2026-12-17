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

print("OK")
