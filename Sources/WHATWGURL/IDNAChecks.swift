// UTS #46 label checks: CheckHyphens (off for the URL Standard), CheckBidi
// (RFC 5893 Bidi Rule), and CheckJoiners (RFC 5892 Appendix A CONTEXTJ /
// CONTEXTO rules). The URL Standard sets CheckHyphens=beStrict (false for
// the host parser), CheckBidi=true, CheckJoiners=true.

import Foundation

/// The UTS #46 label validity checks used by ToASCII.
public enum IDNAChecks {
    /// Run CheckBidi on a label (RFC 5893). Returns true when the label
    /// satisfies the Bidi Rule.
    ///
    /// The rule only applies when the label contains at least one RTL
    /// character (bidi category R, AL, or AN).
    public static func checkBidi(_ label: String) -> Bool {
        let scalars = Array(label.unicodeScalars)
        guard !scalars.isEmpty else { return true }

        // The rule applies only to labels with an RTL character.
        var hasRTL = false
        for scalar in scalars {
            if bidiCategory(scalar.value) == "R" || bidiCategory(scalar.value) == "AL" || bidiCategory(scalar.value) == "AN" {
                hasRTL = true
                break
            }
        }
        if !hasRTL { return true }

        // Rule 1: the first character must be R, AL, or L.
        let first = bidiCategory(scalars[0].value)
        var rtl: Bool
        if first == "R" || first == "AL" {
            rtl = true
        } else if first == "L" {
            rtl = false
        } else {
            return false
        }

        // Rules 2-6.
        var validEnding = false
        var numberType: String? = nil
        for scalar in scalars {
            let dir = bidiCategory(scalar.value)
            if rtl {
                // Rule 2: only these categories may appear in an RTL label.
                if !["R", "AL", "AN", "EN", "ES", "CS", "ET", "ON", "BN", "NSM"].contains(dir) {
                    return false
                }
                // Rule 3: track the last non-NSM character's category.
                if ["R", "AL", "EN", "AN"].contains(dir) {
                    validEnding = true
                } else if dir != "NSM" {
                    validEnding = false
                }
                // Rule 4: numeral types may not mix.
                if ["AN", "EN"].contains(dir) {
                    if numberType == nil {
                        numberType = dir
                    } else if numberType != dir {
                        return false
                    }
                }
            } else {
                // Rule 5: only these categories may appear in an LTR label.
                if !["L", "EN", "ES", "CS", "ET", "ON", "BN", "NSM"].contains(dir) {
                    return false
                }
                // Rule 6: track the last non-NSM character's category.
                if ["L", "EN"].contains(dir) {
                    validEnding = true
                } else if dir != "NSM" {
                    validEnding = false
                }
            }
        }
        return validEnding
    }

    /// Run CheckJoiners on a label (RFC 5892 Appendix A). Returns true when
    /// every CONTEXTJ and CONTEXTO code point in the label satisfies its
    /// rule.
    public static func checkJoiners(_ label: String) -> Bool {
        let scalars = Array(label.unicodeScalars)
        for (pos, scalar) in scalars.enumerated() {
            let cp = scalar.value
            if contains(cp, in: IDNACheckTables.classCONTEXTJ) {
                if !validContextj(scalars, pos: pos) { return false }
            }
            if contains(cp, in: IDNACheckTables.classCONTEXTO) {
                if !validContexto(scalars, pos: pos) { return false }
            }
        }
        return true
    }

    /// CONTEXTJ rules for U+200C (ZWNJ) and U+200D (ZWJ).
    private static func validContextj(_ scalars: [Unicode.Scalar], pos: Int) -> Bool {
        let cp = scalars[pos].value
        if cp == 0x200C {
            // U+200C after a virama (combining class 9) is allowed.
            if pos > 0 && combiningClass(scalars[pos - 1].value) == 9 {
                return true
            }
            // Otherwise: a left-joining or dual character before, and a
            // right-joining or dual character after (skipping transparent).
            var okBefore = false
            var i = pos - 1
            while i >= 0 {
                let jt = joiningType(scalars[i].value)
                if jt == "T" { i -= 1; continue }
                if jt == "L" || jt == "D" { okBefore = true }
                break
            }
            if !okBefore { return false }
            var okAfter = false
            i = pos + 1
            while i < scalars.count {
                let jt = joiningType(scalars[i].value)
                if jt == "T" { i += 1; continue }
                if jt == "R" || jt == "D" { okAfter = true }
                break
            }
            return okAfter
        }
        if cp == 0x200D {
            // U+200D only after a virama.
            return pos > 0 && combiningClass(scalars[pos - 1].value) == 9
        }
        return false
    }

    /// CONTEXTO rules (RFC 5892 Appendix A.3-A.7).
    private static func validContexto(_ scalars: [Unicode.Scalar], pos: Int) -> Bool {
        let cp = scalars[pos].value
        if cp == 0x00B7 {
            // MIDDLE DOT between two lowercase Ls.
            return pos > 0 && pos < scalars.count - 1
                && scalars[pos - 1].value == 0x6C && scalars[pos + 1].value == 0x6C
        }
        if cp == 0x0375 {
            // GREEK LOWER NUMERAL SIGN followed by a Greek character.
            return pos < scalars.count - 1 && scalars.count > 1
                && contains(scalars[pos + 1].value, in: IDNACheckTables.scriptGreek)
        }
        if cp == 0x05F3 || cp == 0x05F4 {
            // Hebrew punctuation preceding/following a Hebrew character.
            return pos > 0 && contains(scalars[pos - 1].value, in: IDNACheckTables.scriptHebrew)
        }
        if cp == 0x30FB {
            // KATAKANA MIDDLE DOT in a label with Hiragana, Katakana, or Han.
            for scalar in scalars {
                if scalar.value == 0x30FB { continue }
                if contains(scalar.value, in: IDNACheckTables.scriptHiragana)
                    || contains(scalar.value, in: IDNACheckTables.scriptKatakana)
                    || contains(scalar.value, in: IDNACheckTables.scriptHan) {
                    return true
                }
            }
            return false
        }
        if cp >= 0x660 && cp <= 0x669 {
            // Arabic-Indic digits: no Extended Arabic-Indic digits in the label.
            return !scalars.contains { $0.value >= 0x6F0 && $0.value <= 0x6F9 }
        }
        if cp >= 0x6F0 && cp <= 0x6F9 {
            // Extended Arabic-Indic digits: no Arabic-Indic digits in the label.
            return !scalars.contains { $0.value >= 0x660 && $0.value <= 0x669 }
        }
        return false
    }

    // MARK: Table lookups

    /// True when `cp` is in the given (start, end) range table.
    private static func contains(_ cp: UInt32, in ranges: [(start: UInt32, end: UInt32)]) -> Bool {
        // Linear scan is fine for these small tables; binary search would be
        // better for the large ones, but correctness first.
        ranges.contains { $0.start <= cp && cp < $0.end }
    }

    /// The joining type of a code point: "C", "D", "L", "R", "T", or nil.
    static func joiningType(_ cp: UInt32) -> String? {
        if contains(cp, in: IDNACheckTables.joiningC) { return "C" }
        if contains(cp, in: IDNACheckTables.joiningD) { return "D" }
        if contains(cp, in: IDNACheckTables.joiningL) { return "L" }
        if contains(cp, in: IDNACheckTables.joiningR) { return "R" }
        if contains(cp, in: IDNACheckTables.joiningT) { return "T" }
        return nil
    }

    /// The Unicode bidi category of a code point, or nil when unknown.
    static func bidiCategory(_ cp: UInt32) -> String? {
        for cat in ["L", "R", "AL", "AN", "EN", "ES", "CS", "ET", "ON", "BN", "NSM", "WS", "B", "S", "LRE", "RLE", "LRO", "RLO", "LRI", "RLI", "LRE", "PDF", "PDI", "LRI", "FSI"] {
            if let ranges = bidiRanges[cat], contains(cp, in: ranges) { return cat }
        }
        return nil
    }

    /// The canonical combining class of a code point (only class 9 matters
    /// here, for the virama check).
    static func combiningClass(_ cp: UInt32) -> Int {
        contains(cp, in: IDNACheckTables.ccc9) ? 9 : 0
    }

    /// Bidi category range tables, keyed by category.
    private static let bidiRanges: [String: [(start: UInt32, end: UInt32)]] = [
        "L": IDNACheckTables.bidiL,
        "R": IDNACheckTables.bidiR,
        "AL": IDNACheckTables.bidiAL,
        "AN": IDNACheckTables.bidiAN,
        "EN": IDNACheckTables.bidiEN,
        "ES": IDNACheckTables.bidiES,
        "CS": IDNACheckTables.bidiCS,
        "ET": IDNACheckTables.bidiET,
        "ON": IDNACheckTables.bidiON,
        "BN": IDNACheckTables.bidiBN,
        "NSM": IDNACheckTables.bidiNSM,
        "WS": IDNACheckTables.bidiWS,
        "B": IDNACheckTables.bidiB,
        "S": IDNACheckTables.bidiS,
    ]
}