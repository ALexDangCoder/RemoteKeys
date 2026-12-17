import Foundation

let serviceType = "_remotekeys._tcp"

/// One edit sent over the wire: delete `del` characters backward, then insert `ins`.
struct Delta: Codable, Equatable {
    var del: Int
    var ins: String

    var isEmpty: Bool { del == 0 && ins.isEmpty }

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
