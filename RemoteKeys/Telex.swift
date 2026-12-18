import Foundation

/// Bộ gõ Telex cho một từ. Giữ riêng chữ (đã có mũ/móc, chưa dấu thanh) và dấu thanh;
/// mỗi lần render mới đặt dấu, nên dấu tự dời đúng chỗ khi từ dài thêm (hóa + n → hoán).
// ponytail: chỉ Telex, đặt dấu kiểu mới (hòa, thủy). Thêm VNI hoặc kiểu cũ khi có người cần.
struct Telex {
    private(set) var letters: [Character] = []
    /// 0 không dấu, 1 sắc, 2 huyền, 3 hỏi, 4 ngã, 5 nặng.
    private(set) var tone = 0

    private static let rows: [[Character]] = [
        "aáàảãạ", "ăắằẳẵặ", "âấầẩẫậ", "eéèẻẽẹ", "êếềểễệ", "iíìỉĩị",
        "oóòỏõọ", "ôốồổỗộ", "ơớờởỡợ", "uúùủũụ", "ưứừửữự", "yýỳỷỹỵ",
    ].map(Array.init)
    private static let toneKeys: [Character: Int] = ["s": 1, "f": 2, "r": 3, "x": 4, "j": 5]
    private static let hat: [Character: Character] = ["a": "â", "e": "ê", "o": "ô"]
    private static let horn: [Character: Character] = ["a": "ă", "o": "ơ", "u": "ư"]

    var text: String {
        guard tone != 0, let i = tonePosition() else { return String(letters) }
        var out = letters
        out[i] = Self.toned(out[i], tone)
        return String(out)
    }

    mutating func reset() {
        letters = []
        tone = 0
    }

    /// Xóa chữ cuối của từ. Trả false khi từ đã rỗng.
    mutating func backspace() -> Bool {
        guard !letters.isEmpty else { return false }
        letters.removeLast()
        if tonePosition() == nil { tone = 0 }
        return true
    }

    /// Gõ một chữ cái ASCII (a-z, A-Z).
    mutating func type(_ c: Character) {
        let k = Self.lower(c)

        // s f r x j: đặt dấu thanh. Gõ lại đúng dấu đang có thì bỏ dấu và giữ chữ (ass → as).
        if let t = Self.toneKeys[k], tonePosition() != nil {
            if tone == t { tone = 0; letters.append(c) } else { tone = t }
            return
        }
        if k == "z", tone != 0 { tone = 0; return }

        // dd → đ, đd → dd.
        if k == "d" {
            if let i = letters.lastIndex(where: { Self.lower($0) == "d" }) {
                letters[i] = Self.sameCase(letters[i], "đ"); return
            }
            if let i = letters.lastIndex(where: { Self.lower($0) == "đ" }) {
                letters[i] = Self.sameCase(letters[i], "d"); letters.append(c); return
            }
        }

        // aa → â, ee → ê, oo → ô; gõ lần nữa thì trả lại (âa → aa).
        if let h = Self.hat[k] {
            if let i = letters.lastIndex(where: { Self.lower($0) == k }) {
                letters[i] = Self.sameCase(letters[i], h); return
            }
            if let i = letters.lastIndex(where: { Self.lower($0) == h }) {
                letters[i] = Self.sameCase(letters[i], k); letters.append(c); return
            }
        }

        // w: uo → ươ, a/o/u → ă/ơ/ư, gõ lại thì trả lại; không có nguyên âm thì ra ư.
        if k == "w" {
            let low = letters.map(Self.lower)
            if let i = low.indices.dropLast().first(where: { "uư".contains(low[$0]) && low[$0 + 1] == "o" }) {
                letters[i] = Self.sameCase(letters[i], "ư")
                letters[i + 1] = Self.sameCase(letters[i + 1], "ơ")
                return
            }
            if let i = low.lastIndex(where: { Self.horn[$0] != nil }) {
                letters[i] = Self.sameCase(letters[i], Self.horn[low[i]]!); return
            }
            if let i = low.lastIndex(where: { Self.horn.values.contains($0) }),
               let base = Self.horn.first(where: { $0.value == low[i] })?.key {
                letters[i] = Self.sameCase(letters[i], base); letters.append(c); return
            }
            letters.append(Self.sameCase(c, "ư"))
            return
        }

        letters.append(c)
    }

    /// Vị trí nguyên âm mang dấu thanh, hoặc nil nếu từ chưa có nguyên âm.
    private func tonePosition() -> Int? {
        let low = letters.map(Self.lower)
        var vowels = low.indices.filter { i in Self.rows.contains { $0[0] == low[i] } }
        guard let first = vowels.first else { return nil }
        // "qu", "gi" đứng trước nguyên âm khác: u, i là phụ âm (quá, giá).
        if vowels.count > 1, first > 0,
           (low[first] == "u" && low[first - 1] == "q") || (low[first] == "i" && low[first - 1] == "g") {
            vowels.removeFirst()
        }
        // Chỉ xét cụm nguyên âm liền nhau cuối cùng.
        var cluster = [vowels.removeLast()]
        while let v = vowels.last, v == cluster[0] - 1 { cluster.insert(vowels.removeLast(), at: 0) }

        if let i = cluster.last(where: { "ăâêôơư".contains(low[$0]) }) { return i } // tiếng, người
        if cluster.count == 1 { return cluster[0] }
        if cluster[cluster.count - 1] < low.count - 1 { return cluster[cluster.count - 1] } // toán, hoàng
        return cluster.count == 2 ? cluster[0] : cluster[1] // hòa, mía, ngoài
    }

    private static func lower(_ c: Character) -> Character { Character(String(c).lowercased()) }

    private static func sameCase(_ like: Character, _ c: Character) -> Character {
        like.isUppercase ? Character(String(c).uppercased()) : c
    }

    private static func toned(_ c: Character, _ tone: Int) -> Character {
        guard let row = rows.first(where: { $0[0] == lower(c) }) else { return c }
        return sameCase(c, row[tone])
    }
}

extension Telex {
    /// Đổi chữ có dấu thành phím Telex để gửi qua bàn phím Bluetooth ("việt" → "vieejt");
    /// máy nhận bật Telex cho bàn phím phần cứng sẽ ghép lại. Dấu thanh gõ ở cuối từ.
    // ponytail: "uơ" (thuở) thành "uow" bị Telex máy nhận đọc là "ươ"; hiếm, sửa khi có người gặp.
    static func keystrokes(for s: String) -> String {
        let marks: [Character: String] = ["ă": "aw", "â": "aa", "ê": "ee", "ô": "oo", "ơ": "ow", "ư": "uw", "đ": "dd"]
        let toneKey: [String] = ["", "s", "f", "r", "x", "j"]
        var out = "", tone = 0
        func endWord() {
            out += toneKey[tone]
            tone = 0
        }
        for c in s {
            let low = lower(c), upper = c != low
            var base = low
            if let row = rows.first(where: { $0.contains(low) }), let t = row.firstIndex(of: low) {
                base = row[0]
                if t != 0 { tone = t }
            }
            guard base.isLetter else {
                endWord()
                out.append(c)
                continue
            }
            let keys = marks[base] ?? String(base)
            out += upper ? keys.uppercased() : keys
        }
        endWord()
        return out
    }
}
