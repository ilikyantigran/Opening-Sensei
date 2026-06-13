//
//  BuilderEngine.swift
//  OpeningsSensei
//
//  Lets the user construct an opening by playing moves on the board for both
//  sides. Replaying a different move from a position that already has a child
//  creates a sibling branch, so any tree (with variations) can be built.
//

import Foundation
import Observation

@Observable
final class BuilderEngine {

    /// Virtual root holding the first moves as children.
    private let root = MoveNode(san: "", move: Move(from: 0, to: 0), boardAfter: .initial)
    private var current: MoveNode

    private(set) var board: ChessBoard = .initial
    private(set) var lastMove: Move? = nil
    private(set) var feedback: String = "Play moves for both sides to build your opening."

    init() {
        current = root
    }

    // MARK: Derived state

    /// SAN of the moves from the root to the current position (the active line).
    var lineSAN: [String] {
        var sans: [String] = []
        var node: MoveNode? = current
        while let n = node, n !== root {
            sans.insert(n.san, at: 0)
            node = n.parent
        }
        return sans
    }

    var canUndo: Bool { current !== root }
    var moveCount: Int { OpeningTree.serialize(root.children).isEmpty ? 0 : totalNodes(root) - 1 }
    var hasContent: Bool { !root.children.isEmpty }

    /// Number of distinct branch points (positions with more than one reply).
    var variationCount: Int { countBranches(root) }

    func legalMoves(from square: Int) -> [Move] {
        board.legalMoves(from: square)
    }

    // MARK: Editing

    func play(from: Int, to: Int, promotion: PieceType?) {
        let legal = board.legalMoves().filter { $0.from == from && $0.to == to }
        guard let move = legal.first(where: { $0.promotion == promotion }) ?? legal.first else {
            feedback = "That isn't a legal move."
            return
        }
        let isCapture = board.piece(at: move.to) != nil || move.isEnPassant
        let after = board.applying(move)
        if let existing = current.children.first(where: { $0.move == move }) {
            current = existing
        } else {
            let node = MoveNode(san: SAN.string(for: move, on: board), move: move, boardAfter: after)
            node.parent = current
            current.children.append(node)
            current = node
        }
        board = after
        lastMove = move
        feedback = "Added \(current.san)."
        SoundManager.shared.play(capture: isCapture)
    }

    func undo() {
        guard let parent = current.parent else { return }
        current = parent
        rebuildBoard()
        feedback = canUndo ? "Stepped back." : "Back to the start."
    }

    func goToStart() {
        current = root
        rebuildBoard()
        feedback = "At the starting position. Add another variation, or play on."
    }

    private func rebuildBoard() {
        board = current.boardAfter
        lastMove = current === root ? nil : current.move
    }

    // MARK: Output

    /// The opening tree ready for persistence (nil if nothing was built).
    func buildRoots() -> [MoveNode]? {
        root.children.isEmpty ? nil : root.children
    }

    // MARK: Helpers

    private func totalNodes(_ node: MoveNode) -> Int {
        1 + node.children.reduce(0) { $0 + totalNodes($1) }
    }

    private func countBranches(_ node: MoveNode) -> Int {
        var count = node.children.count > 1 ? 1 : 0
        for child in node.children { count += countBranches(child) }
        return count
    }
}
