//
//  PGNExporter.swift
//  OpeningsSensei
//
//  Serializes an opening's move tree back into PGN movetext with variations
//  (the inverse of PGNParser). The first child at each node is the main line;
//  the rest are written as parenthesised variations.
//

import Foundation

enum PGNExporter {

    /// Produce PGN movetext for the given root moves.
    static func export(roots: [MoveNode]) -> String {
        var out = ""
        writeChildren(roots, plyIndex: 0, needNumber: true, out: &out)
        return normalize(out)
    }

    private static func writeChildren(_ children: [MoveNode], plyIndex: Int,
                                      needNumber: Bool, out: inout String) {
        guard let main = children.first else { return }

        appendMove(main.san, plyIndex: plyIndex, needNumber: needNumber, out: &out)

        // Alternatives to the main move become parenthesised variations.
        let variations = children.dropFirst()
        for variation in variations {
            out += "( "
            writeChildren([variation], plyIndex: plyIndex, needNumber: true, out: &out)
            out += ") "
        }

        // Continue the main line; after variations the next move needs a number.
        writeChildren(main.children, plyIndex: plyIndex + 1,
                      needNumber: !variations.isEmpty, out: &out)
    }

    private static func appendMove(_ san: String, plyIndex: Int,
                                   needNumber: Bool, out: inout String) {
        let moveNumber = plyIndex / 2 + 1
        if plyIndex % 2 == 0 {
            out += "\(moveNumber). \(san) "        // White
        } else if needNumber {
            out += "\(moveNumber)... \(san) "      // Black, after a variation / line start
        } else {
            out += "\(san) "
        }
    }

    private static func normalize(_ s: String) -> String {
        var r = s.replacingOccurrences(of: "( ", with: "(")
        r = r.replacingOccurrences(of: " )", with: ")")
        while r.contains("  ") { r = r.replacingOccurrences(of: "  ", with: " ") }
        return r.trimmingCharacters(in: .whitespaces)
    }
}
