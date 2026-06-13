//
//  TrainingEngine.swift
//  OpeningsSensei
//
//  Drives a training session: the user plays moves for their chosen color,
//  the app replies for the opponent, and wrong moves bounce back until
//  corrected. "Next line" steers toward the untrained leaf line closest to the
//  one just completed (longest shared prefix), so coverage grows methodically.
//

import Foundation
import Observation

@Observable
final class TrainingEngine {

    enum Phase: Equatable {
        case playing
        case lineComplete(clean: Bool)
    }

    // Inputs
    let roots: [MoveNode]
    let trainedColor: PieceColor
    var onLineComplete: ((_ lineKey: String, _ clean: Bool) -> Void)?

    // Observable session state
    private(set) var board: ChessBoard = .initial
    private(set) var phase: Phase = .playing
    private(set) var feedback: String = ""
    private(set) var lastMove: Move? = nil
    private(set) var wrongAttemptSquares: (from: Int, to: Int)? = nil

    // Tree data
    /// Every root-to-leaf line as its SAN sequence.
    private let allLeafLines: [[String]]
    /// Forced common moves before the opening's first branch; pre-played so the
    /// user starts at the first fork.
    private let firstForkPrefix: [MoveNode]
    /// Leaf lines already completed cleanly for this color (key = joined SAN).
    var cleanLines: [String: Bool] = [:]
    /// Leaf lines already practised (clean OR with mistakes); drives line choice
    /// and the "all lines studied" state.
    var studiedLines: Set<String> = []

    // Current session
    private struct Step { let node: MoveNode; let auto: Bool }
    private var path: [Step] = []
    private var mistakeMade = false
    /// The leaf line the opponent is steering toward this session.
    private var targetLine: [String] = []

    init(roots: [MoveNode], trainedColor: PieceColor,
         cleanLines: [String: Bool] = [:], studied: Set<String> = []) {
        self.roots = roots
        self.trainedColor = trainedColor
        self.orientation = trainedColor
        self.cleanLines = cleanLines
        self.studiedLines = studied
        self.allLeafLines = TrainingEngine.leafLineArrays(roots)
        self.firstForkPrefix = TrainingEngine.computeFirstForkPrefix(roots)
        nextLine()
    }

    /// True once every leaf line has been practised at least once.
    var allLinesStudied: Bool {
        !allLeafLines.isEmpty && allLeafLines.allSatisfy {
            studiedLines.contains($0.joined(separator: " "))
        }
    }

    // MARK: Derived state

    /// Board orientation (which side sits at the bottom). Starts at the trained
    /// colour and can be flipped by the user.
    private(set) var orientation: PieceColor = .white

    func flipBoard() { orientation = orientation.opposite }

    /// Hint lamp: only available after a wrong attempt on the current move,
    /// and only until the next correct move is played.
    private(set) var hintAvailable = false
    private(set) var showingHint = false

    func showHint() {
        guard hintAvailable else { return }
        showingHint = true
    }

    /// Arrows for the move(s) the user should play, shown when the hint is on
    /// (main option = fat arrow, alternatives = lighter — same as preview mode).
    var hintArrows: [BoardArrow] {
        guard showingHint else { return [] }
        return currentCandidates.enumerated().map { index, node in
            BoardArrow(from: node.move.from, to: node.move.to, isMain: index == 0)
        }
    }

    private var currentCandidates: [MoveNode] { path.last?.node.children ?? roots }

    var isUsersTurn: Bool { board.sideToMove == trainedColor && phase == .playing }

    /// True when every remaining line from the current position is already
    /// clean (green) from earlier training — i.e. the user has stepped into a
    /// variation they've already mastered.
    var currentLineTrained: Bool {
        let nodes: [MoveNode]
        let prefix: [String]
        if let last = path.last {
            nodes = [last.node]
            prefix = Array(currentPathSAN.dropLast())
        } else {
            nodes = roots
            prefix = []
        }
        var keys: [String] = []
        for node in nodes { keys += leafKeys(under: node, prefix: prefix) }
        guard !keys.isEmpty else { return false }
        return keys.allSatisfy { cleanLines[$0] == true }
    }

    var playedSAN: [String] { path.map { $0.node.san } }

    private var currentPathSAN: [String] { path.map { $0.node.san } }

    // MARK: Session setup

    /// Begin a session aimed at a random not-yet-studied line.
    func nextLine() {
        targetLine = chooseTargetLine() ?? mainLine ?? []
        resetSession()
    }

    /// Replay the current line from the start (same target line) for another try.
    func restartLine() {
        resetSession()
    }

    private func resetSession() {
        mistakeMade = false
        hintAvailable = false
        showingHint = false
        wrongAttemptSquares = nil
        phase = .playing

        // Start at the first fork: silently pre-play the forced common moves.
        path = firstForkPrefix.map { Step(node: $0, auto: true) }
        board = firstForkPrefix.last?.boardAfter ?? .initial
        lastMove = firstForkPrefix.last?.move

        feedback = trainedColor == .white
            ? "Your move — play the opening as White."
            : "Your move — play the opening as Black."
        autoPlayOpponentIfNeeded()
        if currentCandidates.isEmpty { completeLine() }
    }

    // MARK: User input

    func legalMoves(from square: Int) -> [Move] { board.legalMoves(from: square) }

    func attempt(from: Int, to: Int, promotion: PieceType?) {
        guard isUsersTurn else { return }
        wrongAttemptSquares = nil

        let legal = board.legalMoves().filter {
            $0.from == from && $0.to == to &&
            ($0.promotion == promotion || $0.promotion == nil)
        }
        guard let played = legal.first(where: { $0.promotion == promotion }) ?? legal.first else {
            flagWrong(from: from, to: to)
            return
        }
        guard let matched = currentCandidates.first(where: { $0.move == played }) else {
            flagWrong(from: from, to: to)
            return
        }

        advance(to: matched, auto: false)
        hintAvailable = false      // correct move clears the hint until the next mistake
        showingHint = false
        feedback = "Correct."
        finishOrContinue()
    }

    private func flagWrong(from: Int, to: Int) {
        mistakeMade = true
        hintAvailable = true       // a wrong attempt unlocks the hint lamp
        wrongAttemptSquares = (from, to)
        feedback = "✗ Not part of this opening. Try another move."
    }

    // MARK: Variation control

    func changeVariation() {
        guard let last = path.last, last.auto else { return }
        let siblings = (path.dropLast().last?.node.children) ?? roots
        guard siblings.count > 1 else {
            feedback = "No other reply available here."
            return
        }
        let currentIndex = siblings.firstIndex { $0 === last.node } ?? 0
        let next = siblings[(currentIndex + 1) % siblings.count]

        path.removeLast()
        board = path.last?.node.boardAfter ?? .initial
        // The user has chosen to leave the suggested line.
        targetLine = []
        advance(to: next, auto: true)
        feedback = "Switched to a different line."
        finishOrContinue(announceUserTurn: false)
    }

    var canChangeVariation: Bool {
        guard let last = path.last, last.auto else { return false }
        let siblings = (path.dropLast().last?.node.children) ?? roots
        return siblings.count > 1
    }

    // MARK: Flow

    private func advance(to node: MoveNode, auto: Bool) {
        let isCapture = board.piece(at: node.move.to) != nil || node.move.isEnPassant
        path.append(Step(node: node, auto: auto))
        board = node.boardAfter
        lastMove = node.move
        SoundManager.shared.play(capture: isCapture)
    }

    private func finishOrContinue(announceUserTurn: Bool = true) {
        if currentCandidates.isEmpty { completeLine(); return }
        autoPlayOpponentIfNeeded()
        if currentCandidates.isEmpty { completeLine(); return }
        if announceUserTurn { feedback = "Your move." }
    }

    private func autoPlayOpponentIfNeeded() {
        while board.sideToMove != trainedColor, !currentCandidates.isEmpty {
            advance(to: chooseOpponentReply(from: currentCandidates), auto: true)
        }
    }

    /// Follow the target line while we're still on it; otherwise fall back to a
    /// coverage-biased random reply.
    private func chooseOpponentReply(from candidates: [MoveNode]) -> MoveNode {
        if onTargetPath(), path.count < targetLine.count {
            let wanted = targetLine[path.count]
            if let node = candidates.first(where: { $0.san == wanted }) { return node }
        }
        let unfinished = candidates.filter { subtreeHasUnfinishedLine($0) }
        let pool = unfinished.isEmpty ? candidates : unfinished
        return pool.randomElement() ?? candidates[0]
    }

    /// True if the moves played so far are a prefix of the target line.
    private func onTargetPath() -> Bool {
        guard !targetLine.isEmpty, path.count <= targetLine.count else { return false }
        for (i, step) in path.enumerated() where targetLine[i] != step.node.san { return false }
        return true
    }

    private func subtreeHasUnfinishedLine(_ node: MoveNode) -> Bool {
        for key in leafKeys(under: node, prefix: currentPathSAN) where cleanLines[key] != true {
            return true
        }
        return false
    }

    private func leafKeys(under node: MoveNode, prefix: [String]) -> [String] {
        var keys: [String] = []
        func walk(_ n: MoveNode, _ acc: [String]) {
            let path = acc + [n.san]
            if n.isLeaf { keys.append(path.joined(separator: " ")) }
            else { n.children.forEach { walk($0, path) } }
        }
        walk(node, prefix)
        return keys
    }

    private func completeLine() {
        let line = currentPathSAN
        let key = line.joined(separator: " ")
        let clean = !mistakeMade
        phase = .lineComplete(clean: clean)
        feedback = clean
            ? "✓ Line complete — played perfectly!"
            : "Line complete, but there were mistakes along the way."
        if clean { cleanLines[key] = true }
        studiedLines.insert(key)
        onLineComplete?(key, clean)
    }

    // MARK: Target-line selection

    /// A random leaf line that hasn't been studied yet (nil if all studied).
    private func chooseTargetLine() -> [String]? {
        let untrained = allLeafLines.filter {
            !studiedLines.contains($0.joined(separator: " "))
        }
        return untrained.randomElement()
    }

    /// The main line: follow the first child at every node (fallback target).
    private var mainLine: [String]? {
        var sans: [String] = []
        var node = roots.first
        while let n = node {
            sans.append(n.san)
            node = n.children.first
        }
        return sans.isEmpty ? nil : sans
    }

    /// The forced common moves up to (and including) the node where the opening
    /// first branches. Empty if the opening branches immediately or is a single
    /// line — in which case play starts from the initial position.
    private static func computeFirstForkPrefix(_ roots: [MoveNode]) -> [MoveNode] {
        guard roots.count == 1 else { return [] }   // branches at move 1
        var prefix: [MoveNode] = []
        var node = roots[0]
        while true {
            prefix.append(node)
            if node.children.count == 1 {
                node = node.children[0]
            } else {
                break                                 // 0 children (single line) or a fork
            }
        }
        // No fork at all (single line) → start from the beginning.
        if prefix.last?.children.isEmpty == true { return [] }
        return prefix
    }

    private static func leafLineArrays(_ roots: [MoveNode]) -> [[String]] {
        var out: [[String]] = []
        func walk(_ node: MoveNode, _ acc: [String]) {
            let path = acc + [node.san]
            if node.isLeaf { out.append(path) }
            else { node.children.forEach { walk($0, path) } }
        }
        roots.forEach { walk($0, []) }
        return out
    }
}
