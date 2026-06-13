//
//  OpeningPreviewView.swift
//  OpeningsSensei
//
//  Watch (preview) mode: step through an opening's tree while arrows show the
//  possible continuations from the current position — the main line as a fat
//  arrow, alternatives as lighter arrows. Tap an arrow's destination (or use
//  the controls) to walk the tree.
//

import SwiftUI
import Observation

@Observable
final class PreviewEngine {
    let roots: [MoveNode]
    private(set) var board: ChessBoard = .initial
    private(set) var path: [MoveNode] = []
    var orientation: PieceColor = .white

    init(roots: [MoveNode]) { self.roots = roots }

    /// Book moves available at the current position.
    var currentChildren: [MoveNode] { path.last?.children ?? roots }

    /// Arrows for every continuation; the first child is the main line.
    var arrows: [BoardArrow] {
        currentChildren.enumerated().map { index, node in
            BoardArrow(from: node.move.from, to: node.move.to, isMain: index == 0)
        }
    }

    var lastMove: Move? { path.last?.move }
    var lineSAN: [String] { path.map { $0.san } }
    var atEnd: Bool { currentChildren.isEmpty }
    var canGoBack: Bool { !path.isEmpty }

    /// Only book continuations are "legal" here, so taps follow the tree.
    func bookMoves(from square: Int) -> [Move] {
        currentChildren.filter { $0.move.from == square }.map { $0.move }
    }

    func follow(from: Int, to: Int, promotion: PieceType?) {
        let match = currentChildren.first {
            $0.move.from == from && $0.move.to == to &&
            (promotion == nil || $0.move.promotion == promotion)
        }
        if let node = match { advance(node) }
    }

    /// Step forward along the main line (first child).
    func forwardMain() {
        if let node = currentChildren.first { advance(node) }
    }

    func back() {
        guard !path.isEmpty else { return }
        path.removeLast()
        board = path.last?.boardAfter ?? .initial
    }

    func reset() {
        path = []
        board = .initial
    }

    func flip() { orientation = orientation.opposite }

    private func advance(_ node: MoveNode) {
        let isCapture = board.piece(at: node.move.to) != nil || node.move.isEnPassant
        path.append(node)
        board = node.boardAfter
        SoundManager.shared.play(capture: isCapture)
    }
}

struct OpeningPreviewView: View {
    let opening: Opening
    @Environment(\.dismiss) private var dismiss
    @State private var engine: PreviewEngine

    init(opening: Opening) {
        self.opening = opening
        _engine = State(initialValue: PreviewEngine(roots: opening.tree()))
    }

    var body: some View {
        VStack(spacing: 14) {
            ChessBoardView(
                board: engine.board,
                orientation: engine.orientation,
                lastMove: engine.lastMove,
                interactionEnabled: true,
                arrows: engine.arrows,
                legalMovesProvider: { engine.bookMoves(from: $0) },
                onMove: { from, to, promo in
                    engine.follow(from: from, to: to, promotion: promo)
                }
            )
            .padding(.horizontal)

            legend

            moveList

            continuationChips

            controls

            Spacer()
        }
        .padding(.top, 8)
        .zenScreen()
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { engine.flip() } label: {
                    Image(systemName: "arrow.up.arrow.down.righttriangle.up.righttriangle.down")
                }
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 18) {
            HStack(spacing: 6) {
                Capsule().fill(Color(red: 0.18, green: 0.55, blue: 0.30))
                    .frame(width: 22, height: 7)
                Text("Main line").font(.caption)
            }
            HStack(spacing: 6) {
                Capsule().fill(Color(red: 0.18, green: 0.55, blue: 0.30).opacity(0.42))
                    .frame(width: 22, height: 4)
                Text("Alternatives").font(.caption)
            }
        }
        .foregroundStyle(.secondary)
    }

    private var moveList: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(engine.lineSAN.isEmpty ? "Starting position" : numbered(engine.lineSAN))
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal)
        }
        .frame(minHeight: 22)
    }

    /// Tappable labels for each continuation at the current position.
    private var continuationChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(engine.currentChildren.enumerated()), id: \.offset) { index, node in
                    Button {
                        engine.follow(from: node.move.from, to: node.move.to,
                                      promotion: node.move.promotion)
                    } label: {
                        Text(node.san)
                            .font(.callout.monospaced())
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(index == 0 ? Color.accentColor.opacity(0.2)
                                                   : Color.secondary.opacity(0.12),
                                        in: Capsule())
                            .overlay(index == 0 ? Capsule().stroke(Color.accentColor, lineWidth: 1) : nil)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
        .frame(minHeight: 34)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button { engine.reset() } label: {
                Image(systemName: "backward.end.fill")
            }
            .disabled(!engine.canGoBack)

            Button { engine.back() } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .disabled(!engine.canGoBack)

            Button { engine.forwardMain() } label: {
                Label("Main line", systemImage: "chevron.right")
            }
            .disabled(engine.atEnd)
        }
        .buttonStyle(.bordered)
    }

    private func numbered(_ sans: [String]) -> String {
        var out = ""
        for (i, san) in sans.enumerated() {
            if i % 2 == 0 { out += "\(i / 2 + 1). " }
            out += san + " "
        }
        return out.trimmingCharacters(in: .whitespaces)
    }
}
