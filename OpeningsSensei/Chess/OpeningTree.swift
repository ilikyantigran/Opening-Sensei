//
//  OpeningTree.swift
//  OpeningsSensei
//
//  In-memory move tree used for training and display, a Codable form for
//  persistence, and a PGN-with-variations parser that builds the tree.
//

import Foundation

// MARK: - In-memory tree

/// A node in the opening tree. Each node represents one half-move (ply).
final class MoveNode {
    let san: String
    let move: Move
    /// Board position *after* this move was played.
    let boardAfter: ChessBoard
    var children: [MoveNode] = []
    weak var parent: MoveNode?

    init(san: String, move: Move, boardAfter: ChessBoard) {
        self.san = san
        self.move = move
        self.boardAfter = boardAfter
    }

    var isLeaf: Bool { children.isEmpty }
}

// MARK: - Codable form (persistence)

/// Lightweight serializable node — only the SAN and children. Concrete moves
/// and positions are reconstructed by replaying SAN from the start position.
struct SNode: Codable {
    var san: String
    var children: [SNode]
}

enum OpeningTree {

    /// Convert in-memory roots to their serializable form.
    static func serialize(_ roots: [MoveNode]) -> [SNode] {
        roots.map { node in
            SNode(san: node.san, children: serialize(node.children))
        }
    }

    /// Rebuild the in-memory tree from serialized nodes by replaying SAN.
    static func rebuild(_ roots: [SNode],
                        from startBoard: ChessBoard = .initial) -> [MoveNode] {
        var result: [MoveNode] = []
        for snode in roots {
            guard let move = SAN.move(from: snode.san, on: startBoard) else { continue }
            let after = startBoard.applying(move)
            let node = MoveNode(san: snode.san, move: move, boardAfter: after)
            node.children = rebuild(snode.children, from: after)
            node.children.forEach { $0.parent = node }
            result.append(node)
        }
        return result
    }

    // MARK: Leaf enumeration

    /// All root-to-leaf paths, each represented by the joined SAN of its moves.
    /// Used as stable keys for per-line training progress.
    static func leafKeys(_ roots: [MoveNode]) -> [String] {
        var keys: [String] = []
        func walk(_ node: MoveNode, prefix: [String]) {
            let path = prefix + [node.san]
            if node.isLeaf {
                keys.append(path.joined(separator: " "))
            } else {
                node.children.forEach { walk($0, prefix: path) }
            }
        }
        roots.forEach { walk($0, prefix: []) }
        return keys
    }

    /// Total number of leaf lines.
    static func leafCount(_ roots: [MoveNode]) -> Int {
        leafKeys(roots).count
    }
}

// MARK: - PGN parsing

enum PGNParseError: LocalizedError {
    case illegalMove(token: String, position: String)
    case empty

    var errorDescription: String? {
        switch self {
        case .illegalMove(let token, _):
            return "“\(token)” is not a legal move at that point in the line."
        case .empty:
            return "No moves were found."
        }
    }
}

enum PGNParser {

    /// Parse PGN movetext (with nested variations in parentheses) into a move tree.
    /// Headers, comments, NAGs and result markers are ignored.
    static func parse(_ text: String) throws -> [MoveNode] {
        let tokens = tokenize(text)
        let root = MoveNode(san: "", move: Move(from: 0, to: 0), boardAfter: .initial)
        var index = 0
        try parseLine(tokens, &index, board: .initial, parent: root)
        if root.children.isEmpty { throw PGNParseError.empty }
        return root.children
    }

    /// Strip headers/comments/NAGs, then split into SAN / move-number / paren tokens.
    private static func tokenize(_ text: String) -> [String] {
        var s = text

        // Remove PGN header lines like [Event "..."].
        s = s.replacingOccurrences(of: "\\[[^\\]]*\\]",
                                   with: " ", options: .regularExpression)
        // Remove brace comments.
        s = s.replacingOccurrences(of: "\\{[^}]*\\}",
                                   with: " ", options: .regularExpression)
        // Remove NAGs ($1, $2, ...).
        s = s.replacingOccurrences(of: "\\$\\d+",
                                   with: " ", options: .regularExpression)
        // Ensure parentheses are standalone tokens.
        s = s.replacingOccurrences(of: "(", with: " ( ")
        s = s.replacingOccurrences(of: ")", with: " ) ")

        let raw = s.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" })
        return raw.map(String.init).filter { !$0.isEmpty }
    }

    private static func isMoveNumber(_ token: String) -> Bool {
        // e.g. "1.", "6...", "12."
        return token.range(of: "^[0-9]+\\.*$", options: .regularExpression) != nil
    }

    private static func isResult(_ token: String) -> Bool {
        ["1-0", "0-1", "1/2-1/2", "*"].contains(token)
    }

    /// Recursively parse a sequence of moves. A "(" starts a variation that is
    /// an alternative to the move most recently played (branching from the
    /// position before it). A ")" ends the current variation.
    private static func parseLine(_ tokens: [String], _ index: inout Int,
                                  board: ChessBoard, parent: MoveNode) throws {
        var board = board
        var attachTo = parent          // node receiving the next move as a child
        var prevBoard = board          // board before the most recent move
        var prevAttachTo = parent      // parent of the most recent move

        while index < tokens.count {
            let token = tokens[index]

            if token == ")" {
                index += 1
                return
            }
            if token == "(" {
                index += 1
                // Variation branches from the position before the last move.
                try parseLine(tokens, &index, board: prevBoard, parent: prevAttachTo)
                continue
            }
            if isMoveNumber(token) || isResult(token) {
                index += 1
                continue
            }

            // A SAN move.
            guard let move = SAN.move(from: token, on: board) else {
                throw PGNParseError.illegalMove(token: token, position: "")
            }
            let after = board.applying(move)
            // Reuse an existing identical child (handles transpositions / repeats).
            let node: MoveNode
            if let existing = attachTo.children.first(where: { $0.move == move }) {
                node = existing
            } else {
                let fresh = MoveNode(san: SAN.string(for: move, on: board),
                                     move: move, boardAfter: after)
                fresh.parent = attachTo
                attachTo.children.append(fresh)
                node = fresh
            }

            prevBoard = board
            prevAttachTo = attachTo
            board = after
            attachTo = node
            index += 1
        }
    }
}
