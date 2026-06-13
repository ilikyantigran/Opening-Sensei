//
//  ChessEngine.swift
//  OpeningsSensei
//
//  A small, self-contained chess model: board representation, legal-move
//  generation, and move application. No external dependencies.
//

import Foundation

// MARK: - Basic types

enum PieceColor: String, Codable, Hashable {
    case white
    case black

    var opposite: PieceColor { self == .white ? .black : .white }
}

enum PieceType: String, Codable, Hashable {
    case pawn, knight, bishop, rook, queen, king

    /// Uppercase SAN letter (pawn has none).
    var sanLetter: String {
        switch self {
        case .pawn:   return ""
        case .knight: return "N"
        case .bishop: return "B"
        case .rook:   return "R"
        case .queen:  return "Q"
        case .king:   return "K"
        }
    }
}

struct Piece: Equatable, Hashable, Codable {
    var color: PieceColor
    var type: PieceType

    /// Solid silhouette glyph (the filled U+265A…F set) used for both colors.
    /// We tint it with the piece's colour and add an outline at render time,
    /// which gives crisp two-tone pieces (white body + dark edge / solid black).
    var silhouette: String {
        switch type {
        case .king:   return "\u{265A}"
        case .queen:  return "\u{265B}"
        case .rook:   return "\u{265C}"
        case .bishop: return "\u{265D}"
        case .knight: return "\u{265E}"
        case .pawn:   return "\u{265F}"
        }
    }
}

// MARK: - Square helpers
//
// Squares are indexed 0...63. index = rank * 8 + file.
// file 0 = a-file, rank 0 = rank 1 (white's back rank). So a1 = 0, h8 = 63.

enum Square {
    static func make(file: Int, rank: Int) -> Int { rank * 8 + file }
    static func file(_ sq: Int) -> Int { sq % 8 }
    static func rank(_ sq: Int) -> Int { sq / 8 }
    static func isValid(file: Int, rank: Int) -> Bool {
        file >= 0 && file < 8 && rank >= 0 && rank < 8
    }

    static func name(_ sq: Int) -> String {
        let f = Character(UnicodeScalar(UInt8(97 + file(sq))))   // 'a'
        let r = rank(sq) + 1
        return "\(f)\(r)"
    }

    static func fromName(_ name: String) -> Int? {
        let chars = Array(name)
        guard chars.count == 2,
              let fileScalar = chars[0].asciiValue,
              let rankDigit = chars[1].wholeNumberValue else { return nil }
        let file = Int(fileScalar) - 97
        let rank = rankDigit - 1
        guard isValid(file: file, rank: rank) else { return nil }
        return make(file: file, rank: rank)
    }
}

// MARK: - Move

struct Move: Equatable, Hashable, Codable {
    var from: Int
    var to: Int
    var promotion: PieceType?
    var isEnPassant: Bool = false
    var isCastleKingside: Bool = false
    var isCastleQueenside: Bool = false
}

// MARK: - Board

struct ChessBoard: Equatable {
    /// 64 squares, optional piece per square.
    var squares: [Piece?]
    var sideToMove: PieceColor
    var whiteCastleK: Bool
    var whiteCastleQ: Bool
    var blackCastleK: Bool
    var blackCastleQ: Bool
    /// En-passant target square (the square *behind* a pawn that just moved two), if any.
    var enPassant: Int?

    static let initial: ChessBoard = {
        var sq = [Piece?](repeating: nil, count: 64)
        let back: [PieceType] = [.rook, .knight, .bishop, .queen, .king, .bishop, .knight, .rook]
        for f in 0..<8 {
            sq[Square.make(file: f, rank: 0)] = Piece(color: .white, type: back[f])
            sq[Square.make(file: f, rank: 1)] = Piece(color: .white, type: .pawn)
            sq[Square.make(file: f, rank: 6)] = Piece(color: .black, type: .pawn)
            sq[Square.make(file: f, rank: 7)] = Piece(color: .black, type: back[f])
        }
        return ChessBoard(squares: sq, sideToMove: .white,
                          whiteCastleK: true, whiteCastleQ: true,
                          blackCastleK: true, blackCastleQ: true,
                          enPassant: nil)
    }()

    func piece(at sq: Int) -> Piece? { squares[sq] }

    func pieceAt(file: Int, rank: Int) -> Piece? {
        guard Square.isValid(file: file, rank: rank) else { return nil }
        return squares[Square.make(file: file, rank: rank)]
    }

    func kingSquare(_ color: PieceColor) -> Int? {
        squares.firstIndex { $0 == Piece(color: color, type: .king) }
    }
}

// MARK: - Attack detection

extension ChessBoard {
    /// Is `sq` attacked by any piece of `color`?
    func isAttacked(_ sq: Int, by color: PieceColor) -> Bool {
        let f = Square.file(sq)
        let r = Square.rank(sq)

        // Pawn attacks: a pawn of `color` attacks diagonally forward.
        let pawnDir = (color == .white) ? 1 : -1
        for df in [-1, 1] {
            if let p = pieceAt(file: f + df, rank: r - pawnDir),
               p.color == color, p.type == .pawn {
                return true
            }
        }

        // Knight attacks.
        let knightDeltas = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
        for (df, dr) in knightDeltas {
            if let p = pieceAt(file: f + df, rank: r + dr),
               p.color == color, p.type == .knight {
                return true
            }
        }

        // King adjacency.
        for df in -1...1 {
            for dr in -1...1 where !(df == 0 && dr == 0) {
                if let p = pieceAt(file: f + df, rank: r + dr),
                   p.color == color, p.type == .king {
                    return true
                }
            }
        }

        // Sliding: bishop/queen on diagonals.
        let diagonals = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
        for (df, dr) in diagonals {
            if slideHits(fromFile: f, fromRank: r, df: df, dr: dr,
                         color: color, types: [.bishop, .queen]) { return true }
        }

        // Sliding: rook/queen on ranks & files.
        let straights = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        for (df, dr) in straights {
            if slideHits(fromFile: f, fromRank: r, df: df, dr: dr,
                         color: color, types: [.rook, .queen]) { return true }
        }

        return false
    }

    private func slideHits(fromFile: Int, fromRank: Int, df: Int, dr: Int,
                           color: PieceColor, types: [PieceType]) -> Bool {
        var f = fromFile + df
        var r = fromRank + dr
        while Square.isValid(file: f, rank: r) {
            if let p = squares[Square.make(file: f, rank: r)] {
                return p.color == color && types.contains(p.type)
            }
            f += df
            r += dr
        }
        return false
    }

    func isInCheck(_ color: PieceColor) -> Bool {
        guard let ksq = kingSquare(color) else { return false }
        return isAttacked(ksq, by: color.opposite)
    }
}

// MARK: - Move generation

extension ChessBoard {
    /// All fully-legal moves for the side to move.
    func legalMoves() -> [Move] {
        pseudoLegalMoves().filter { move in
            let after = applying(move)
            return !after.isInCheck(sideToMove)
        }
    }

    /// Legal moves originating from a given square.
    func legalMoves(from sq: Int) -> [Move] {
        legalMoves().filter { $0.from == sq }
    }

    private func pseudoLegalMoves() -> [Move] {
        var moves: [Move] = []
        for sq in 0..<64 {
            guard let p = squares[sq], p.color == sideToMove else { continue }
            switch p.type {
            case .pawn:   addPawnMoves(from: sq, into: &moves)
            case .knight: addStepMoves(from: sq, deltas: knightDeltas, into: &moves)
            case .king:   addStepMoves(from: sq, deltas: kingDeltas, into: &moves)
                          addCastling(into: &moves)
            case .bishop: addSlideMoves(from: sq, dirs: diagDirs, into: &moves)
            case .rook:   addSlideMoves(from: sq, dirs: straightDirs, into: &moves)
            case .queen:  addSlideMoves(from: sq, dirs: diagDirs + straightDirs, into: &moves)
            }
        }
        return moves
    }

    private var knightDeltas: [(Int, Int)] {
        [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
    }
    private var kingDeltas: [(Int, Int)] {
        [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]
    }
    private var diagDirs: [(Int, Int)] { [(1, 1), (1, -1), (-1, 1), (-1, -1)] }
    private var straightDirs: [(Int, Int)] { [(1, 0), (-1, 0), (0, 1), (0, -1)] }

    private func addStepMoves(from sq: Int, deltas: [(Int, Int)], into moves: inout [Move]) {
        let f = Square.file(sq), r = Square.rank(sq)
        for (df, dr) in deltas {
            let nf = f + df, nr = r + dr
            guard Square.isValid(file: nf, rank: nr) else { continue }
            let target = Square.make(file: nf, rank: nr)
            if let occ = squares[target], occ.color == sideToMove { continue }
            moves.append(Move(from: sq, to: target))
        }
    }

    private func addSlideMoves(from sq: Int, dirs: [(Int, Int)], into moves: inout [Move]) {
        let f = Square.file(sq), r = Square.rank(sq)
        for (df, dr) in dirs {
            var nf = f + df, nr = r + dr
            while Square.isValid(file: nf, rank: nr) {
                let target = Square.make(file: nf, rank: nr)
                if let occ = squares[target] {
                    if occ.color != sideToMove { moves.append(Move(from: sq, to: target)) }
                    break
                }
                moves.append(Move(from: sq, to: target))
                nf += df; nr += dr
            }
        }
    }

    private func addPawnMoves(from sq: Int, into moves: inout [Move]) {
        let f = Square.file(sq), r = Square.rank(sq)
        let dir = (sideToMove == .white) ? 1 : -1
        let startRank = (sideToMove == .white) ? 1 : 6
        let promoRank = (sideToMove == .white) ? 7 : 0

        // Forward one.
        let oneRank = r + dir
        if Square.isValid(file: f, rank: oneRank) {
            let one = Square.make(file: f, rank: oneRank)
            if squares[one] == nil {
                appendPawn(from: sq, to: one, promoRank: promoRank, into: &moves)
                // Forward two from start.
                if r == startRank {
                    let two = Square.make(file: f, rank: r + 2 * dir)
                    if squares[two] == nil {
                        moves.append(Move(from: sq, to: two))
                    }
                }
            }
        }

        // Captures (including en passant).
        for df in [-1, 1] {
            let nf = f + df, nr = r + dir
            guard Square.isValid(file: nf, rank: nr) else { continue }
            let target = Square.make(file: nf, rank: nr)
            if let occ = squares[target], occ.color != sideToMove {
                appendPawn(from: sq, to: target, promoRank: promoRank, into: &moves)
            } else if target == enPassant {
                moves.append(Move(from: sq, to: target, isEnPassant: true))
            }
        }
    }

    private func appendPawn(from: Int, to: Int, promoRank: Int, into moves: inout [Move]) {
        if Square.rank(to) == promoRank {
            for promo in [PieceType.queen, .rook, .bishop, .knight] {
                moves.append(Move(from: from, to: to, promotion: promo))
            }
        } else {
            moves.append(Move(from: from, to: to))
        }
    }

    private func addCastling(into moves: inout [Move]) {
        guard !isInCheck(sideToMove) else { return }
        if sideToMove == .white {
            if whiteCastleK, squares[5] == nil, squares[6] == nil,
               !isAttacked(5, by: .black), !isAttacked(6, by: .black) {
                moves.append(Move(from: 4, to: 6, isCastleKingside: true))
            }
            if whiteCastleQ, squares[3] == nil, squares[2] == nil, squares[1] == nil,
               !isAttacked(3, by: .black), !isAttacked(2, by: .black) {
                moves.append(Move(from: 4, to: 2, isCastleQueenside: true))
            }
        } else {
            if blackCastleK, squares[61] == nil, squares[62] == nil,
               !isAttacked(61, by: .white), !isAttacked(62, by: .white) {
                moves.append(Move(from: 60, to: 62, isCastleKingside: true))
            }
            if blackCastleQ, squares[59] == nil, squares[58] == nil, squares[57] == nil,
               !isAttacked(59, by: .white), !isAttacked(58, by: .white) {
                moves.append(Move(from: 60, to: 58, isCastleQueenside: true))
            }
        }
    }
}

// MARK: - Applying moves

extension ChessBoard {
    /// Returns a new board with `move` applied. Assumes the move is legal/pseudo-legal.
    func applying(_ move: Move) -> ChessBoard {
        var board = self
        guard let moving = squares[move.from] else { return board }

        board.enPassant = nil

        // En-passant capture removes the pawn beside the destination.
        if move.isEnPassant {
            let capturedSquare = Square.make(file: Square.file(move.to),
                                             rank: Square.rank(move.from))
            board.squares[capturedSquare] = nil
        }

        // Move the piece.
        board.squares[move.from] = nil
        if let promo = move.promotion {
            board.squares[move.to] = Piece(color: moving.color, type: promo)
        } else {
            board.squares[move.to] = moving
        }

        // Castling: relocate the rook.
        if move.isCastleKingside {
            if moving.color == .white { board.squares[7] = nil; board.squares[5] = Piece(color: .white, type: .rook) }
            else { board.squares[63] = nil; board.squares[61] = Piece(color: .black, type: .rook) }
        } else if move.isCastleQueenside {
            if moving.color == .white { board.squares[0] = nil; board.squares[3] = Piece(color: .white, type: .rook) }
            else { board.squares[56] = nil; board.squares[59] = Piece(color: .black, type: .rook) }
        }

        // Double pawn push sets the en-passant target.
        if moving.type == .pawn, abs(Square.rank(move.to) - Square.rank(move.from)) == 2 {
            board.enPassant = Square.make(file: Square.file(move.from),
                                          rank: (Square.rank(move.from) + Square.rank(move.to)) / 2)
        }

        // Update castling rights.
        if moving.type == .king {
            if moving.color == .white { board.whiteCastleK = false; board.whiteCastleQ = false }
            else { board.blackCastleK = false; board.blackCastleQ = false }
        }
        // Rook moves or rook captured on a corner removes that right.
        for square in [move.from, move.to] {
            switch square {
            case 0:  board.whiteCastleQ = false
            case 7:  board.whiteCastleK = false
            case 56: board.blackCastleQ = false
            case 63: board.blackCastleK = false
            default: break
            }
        }

        board.sideToMove = sideToMove.opposite
        return board
    }
}
