//
//  SAN.swift
//  OpeningsSensei
//
//  Standard Algebraic Notation: parse a SAN token against a position to
//  resolve the concrete Move, and generate SAN for a move (used by the
//  manual builder and move-list display).
//

import Foundation

enum SAN {

    // MARK: Parsing

    /// Resolve a SAN token (e.g. "Nf3", "cxd4", "O-O", "e8=Q+") against `board`.
    /// Returns the matching legal move, or nil if it doesn't correspond to one.
    static func move(from token: String, on board: ChessBoard) -> Move? {
        var s = token
        // Strip decorations and annotations.
        for junk in ["+", "#", "!", "?"] { s = s.replacingOccurrences(of: junk, with: "") }
        s = s.replacingOccurrences(of: "e.p.", with: "")
        guard !s.isEmpty else { return nil }

        let legal = board.legalMoves()

        // Castling.
        if s == "O-O" || s == "0-0" { return legal.first { $0.isCastleKingside } }
        if s == "O-O-O" || s == "0-0-0" { return legal.first { $0.isCastleQueenside } }

        // Promotion suffix: "=Q" or trailing piece letter ("e8Q").
        var promotion: PieceType? = nil
        if let eq = s.firstIndex(of: "=") {
            if let letter = s[s.index(after: eq)...].first {
                promotion = pieceType(forLetter: letter)
            }
            s = String(s[..<eq])
        } else if let last = s.last, "NBRQ".contains(last),
                  s.count >= 3 {
            // e.g. "e8Q" — only treat as promotion if the char before is a rank digit.
            let beforeLast = s[s.index(s.endIndex, offsetBy: -2)]
            if beforeLast.isNumber {
                promotion = pieceType(forLetter: last)
                s.removeLast()
            }
        }

        // Leading piece letter (otherwise a pawn move).
        var pieceType: PieceType = .pawn
        if let first = s.first, "NBRQK".contains(first) {
            pieceType = self.pieceType(forLetter: first) ?? .pawn
            s.removeFirst()
        }

        // Drop capture marker.
        s = s.replacingOccurrences(of: "x", with: "")

        // Destination is the trailing two characters.
        guard s.count >= 2 else { return nil }
        let destStr = String(s.suffix(2))
        guard let dest = Square.fromName(destStr) else { return nil }
        s = String(s.dropLast(2))

        // Remaining characters are disambiguation (a file letter and/or a rank digit).
        var fromFile: Int? = nil
        var fromRank: Int? = nil
        for ch in s {
            if let ascii = ch.asciiValue, ch.isLetter, ("a"..."h").contains(ch) {
                fromFile = Int(ascii) - 97
            } else if let digit = ch.wholeNumberValue, (1...8).contains(digit) {
                fromRank = digit - 1
            }
        }

        let matches = legal.filter { m in
            guard board.piece(at: m.from)?.type == pieceType else { return false }
            guard m.to == dest else { return false }
            guard m.promotion == promotion else { return false }
            if let ff = fromFile, Square.file(m.from) != ff { return false }
            if let fr = fromRank, Square.rank(m.from) != fr { return false }
            return true
        }
        return matches.first
    }

    private static func pieceType(forLetter letter: Character) -> PieceType? {
        switch letter {
        case "N": return .knight
        case "B": return .bishop
        case "R": return .rook
        case "Q": return .queen
        case "K": return .king
        default:  return nil
        }
    }

    // MARK: Generation

    /// Produce SAN for `move` from position `board`.
    static func string(for move: Move, on board: ChessBoard) -> String {
        if move.isCastleKingside { return decorate("O-O", move: move, board: board) }
        if move.isCastleQueenside { return decorate("O-O-O", move: move, board: board) }

        guard let piece = board.piece(at: move.from) else { return "?" }
        let isCapture = board.piece(at: move.to) != nil || move.isEnPassant
        var result = ""

        if piece.type == .pawn {
            if isCapture {
                result += String(UnicodeScalar(UInt8(97 + Square.file(move.from)))) + "x"
            }
            result += Square.name(move.to)
            if let promo = move.promotion {
                result += "=" + promo.sanLetter
            }
        } else {
            result += piece.type.sanLetter
            result += disambiguation(for: move, piece: piece, board: board)
            if isCapture { result += "x" }
            result += Square.name(move.to)
        }

        return decorate(result, move: move, board: board)
    }

    private static func disambiguation(for move: Move, piece: Piece, board: ChessBoard) -> String {
        let rivals = board.legalMoves().filter {
            $0.to == move.to && $0.from != move.from &&
            board.piece(at: $0.from)?.type == piece.type
        }
        guard !rivals.isEmpty else { return "" }

        let sameFile = rivals.contains { Square.file($0.from) == Square.file(move.from) }
        let sameRank = rivals.contains { Square.rank($0.from) == Square.rank(move.from) }

        if !sameFile {
            return String(UnicodeScalar(UInt8(97 + Square.file(move.from))))
        } else if !sameRank {
            return String(Square.rank(move.from) + 1)
        } else {
            return Square.name(move.from)
        }
    }

    private static func decorate(_ base: String, move: Move, board: ChessBoard) -> String {
        let after = board.applying(move)
        guard after.isInCheck(after.sideToMove) else { return base }
        return after.legalMoves().isEmpty ? base + "#" : base + "+"
    }
}
