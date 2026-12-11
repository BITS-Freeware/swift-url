// UTS #46 IDNA mapping: apply the IdnaMappingTable to a domain string.
//
// The table is generated (see gen_table.py in the dev scratch) from
// unicode.org's IdnaMappingTable.txt v18.0.0. Statuses: valid (keep),
// mapped (replace), disallowed (fail), ignored (drop), deviation (keep;
// the URL Standard uses Transitional_Processing=false, so deviations are
// kept as-is).

import Foundation

/// The result of UTS #46 mapping for one code point range.
enum IDNAMappingStatus: UInt8 {
    case valid = 0
    case mapped = 1
    case disallowed = 2
    case ignored = 3
    case deviation = 4
}

/// Apply UTS #46 mapping (the "IDNA Mapping" step of ToASCII/ToUnicode) to
/// a domain string, returning the mapped code points or nil when a code
/// point is disallowed.
///
/// - Note: This does NOT normalize (NFC) or punycode-encode; it only applies
///   the character mapping table. Callers add normalization and encoding.
public enum IDNAMapping {
    /// Map a string using the UTS #46 mapping table.
    ///
    /// - Returns: the mapped string, or nil if any code point is disallowed.
    public static func map(_ input: String) -> String? {
        var out: [UInt32] = []
        out.reserveCapacity(input.unicodeScalars.count)
        for scalar in input.unicodeScalars {
            guard let mapped = mapScalar(scalar.value) else { return nil }
            out.append(contentsOf: mapped)
        }
        return decodeUTF32(out)
    }

    /// Map a single code point. Returns the replacement code points, or nil
    /// if the code point is disallowed.
    public static func mapScalar(_ cp: UInt32) -> [UInt32]? {
        let row = findRow(cp)
        guard let row = row else { return nil }
        switch IDNAMappingStatus(rawValue: row.status) {
        case .valid, .deviation:
            return [cp]
        case .mapped:
            guard row.repLen > 0 else { return [cp] }
            let start = Int(row.repStart)
            let end = start + Int(row.repLen)
            guard end <= IDNAMappingReplacements.values.count else { return [cp] }
            return Array(IDNAMappingReplacements.values[start..<end])
        case .ignored:
            return []
        case .disallowed, .none:
            return nil
        }
    }

    /// Binary search for the row containing `cp`.
    static func findRow(_ cp: UInt32) -> (start: UInt32, end: UInt32, status: UInt8, repStart: UInt32, repLen: UInt8)? {
        let rows = IDNAMappingPacked.rows
        var lo = 0
        var hi = rows.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let row = rows[mid]
            if cp < row.start {
                hi = mid - 1
            } else if cp > row.end {
                lo = mid + 1
            } else {
                return row
            }
        }
        return nil
    }

    /// Decode UTF-32 code points into a String.
    private static func decodeUTF32(_ cps: [UInt32]) -> String? {
        var scalars: [Unicode.Scalar] = []
        scalars.reserveCapacity(cps.count)
        for cp in cps {
            guard let s = Unicode.Scalar(cp) else { return nil }
            scalars.append(s)
        }
        return String(String.UnicodeScalarView(scalars))
    }
}