import Foundation

let serviceType = "_remotekeys._tcp"

/// One edit sent over the wire: delete `del` characters backward, insert `ins`, then press arrow `key`.
struct Delta: Codable, Equatable {
    var del: Int
    var ins: String
    /// Nav key: "left", "right", "up", "down", "home", "end", "pgup", "pgdn", "delete". Omitted from JSON when nil.
    var key: String? = nil

    var isEmpty: Bool { del == 0 && ins.isEmpty && key == nil }

    /// Newline-framed JSON. JSONEncoder escapes "\n" inside `ins`, so framing stays safe.
    var line: Data {
        var d = (try? JSONEncoder().encode(self)) ?? Data()
        d.append(0x0A)
        return d
    }
}

/// Edit that turns `old` into `new`: drop everything after the common prefix, insert the new tail.
/// Counts Swift Characters (grapheme clusters), matching textDocumentProxy.deleteBackward().
// ponytail: O(n) per keystroke on the whole buffer; fine for a few thousand chars, "Xóa ô" resets it.
func diff(old: String, new: String) -> Delta {
    let o = Array(old), n = Array(new)
    var i = 0
    while i < o.count, i < n.count, o[i] == n[i] { i += 1 }
    return Delta(del: o.count - i, ins: String(n[i...]))
}

/// Pops every complete line out of `buffer` and decodes it. Bad lines are skipped.
func takeDeltas(from buffer: inout Data) -> [Delta] {
    var out: [Delta] = []
    while let nl = buffer.firstIndex(of: 0x0A) {
        let line = Data(buffer[buffer.startIndex..<nl])
        buffer = Data(buffer[buffer.index(after: nl)...])
        if let d = try? JSONDecoder().decode(Delta.self, from: line) { out.append(d) }
    }
    return out
}

/// Cursor offset for textDocumentProxy.adjustTextPosition(byCharacterOffset:), which counts UTF-16 units.
/// `before`/`after` are the proxy's documentContextBeforeInput/AfterInput.
/// Up/down keep the column (in Characters); with no line above/below they jump to start/end.
// ponytail: up/down only see the context iOS hands the keyboard (usually the current paragraph and a bit around it).
func cursorOffset(key: String, before: String, after: String) -> Int {
    switch key {
    case "left":
        return -(before.last?.utf16.count ?? 0)
    case "right":
        return after.first?.utf16.count ?? 0
    case "up":
        let lines = before.split(separator: "\n", omittingEmptySubsequences: false)
        let current = lines[lines.count - 1]
        guard lines.count >= 2 else { return -before.utf16.count }
        let prev = lines[lines.count - 2]
        let skipped = prev.dropFirst(current.count) // phần dòng trên nằm sau cột hiện tại
        return -(String(current).utf16.count + 1 + String(skipped).utf16.count)
    case "down":
        let column = before.split(separator: "\n", omittingEmptySubsequences: false).last?.count ?? 0
        let lines = after.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count >= 2 else { return after.utf16.count }
        return String(lines[0]).utf16.count + 1 + String(lines[1].prefix(column)).utf16.count
    case "home":
        let lines = before.split(separator: "\n", omittingEmptySubsequences: false)
        return -String(lines[lines.count - 1]).utf16.count
    case "end":
        return String(after.split(separator: "\n", omittingEmptySubsequences: false)[0]).utf16.count
    case "pgup", "pgdn":
        // Lặp up/down trên bản sao context, vì proxy không cập nhật context ngay sau mỗi lần dời con trỏ.
        var b = before, a = after, total = 0
        for _ in 0..<pageLines {
            let off = cursorOffset(key: key == "pgup" ? "up" : "down", before: b, after: a)
            if off == 0 { break }
            let u = Array((b + a).utf16), cur = b.utf16.count + off
            b = String(decoding: u[..<cur], as: UTF16.self)
            a = String(decoding: u[cur...], as: UTF16.self)
            total += off
        }
        return total
    default:
        return 0
    }
}

/// Số dòng PgUp/PgDn nhảy mỗi lần.
let pageLines = 8
