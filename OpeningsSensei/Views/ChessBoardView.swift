//
//  ChessBoardView.swift
//  OpeningsSensei
//
//  A tap-to-move chessboard rendered with outlined piece glyphs. Reused by the
//  training, builder, and preview screens via the `onMove` closure. Can also
//  draw move arrows (used by the line-preview mode).
//

import SwiftUI
import UIKit

/// An arrow drawn on the board (used in preview mode).
struct BoardArrow: Identifiable {
    let id = UUID()
    let from: Int
    let to: Int
    /// The main line is drawn as a fat arrow; alternatives are lighter/thinner.
    let isMain: Bool
}

struct ChessBoardView: View {
    let board: ChessBoard
    var orientation: PieceColor = .white
    var lastMove: Move? = nil
    /// When set, briefly highlights an illegal/off-book attempt in red.
    var wrongSquares: (from: Int, to: Int)? = nil
    var interactionEnabled: Bool = true
    /// Arrows to overlay (preview mode). Empty for normal play.
    var arrows: [BoardArrow] = []
    /// Provides legal destinations from a square (for highlighting + promotion detection).
    var legalMovesProvider: (Int) -> [Move]
    var onMove: (_ from: Int, _ to: Int, _ promotion: PieceType?) -> Void

    @State private var selected: Int? = nil
    @State private var promotionPending: (from: Int, to: Int)? = nil

    // Cream/gold palette matching the app theme.
    private let light = Theme.boardLight
    private let dark = Theme.boardDark

    private var ranks: [Int] { orientation == .white ? Array((0...7).reversed()) : Array(0...7) }
    private var files: [Int] { orientation == .white ? Array(0...7) : Array((0...7).reversed()) }

    private var targets: Set<Int> {
        guard interactionEnabled, let sel = selected else { return [] }
        return Set(legalMovesProvider(sel).map { $0.to })
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / 8
            ZStack {
                VStack(spacing: 0) {
                    ForEach(ranks, id: \.self) { rank in
                        HStack(spacing: 0) {
                            ForEach(files, id: \.self) { file in
                                squareView(file: file, rank: rank, cell: cell)
                            }
                        }
                    }
                }
                if !arrows.isEmpty {
                    ArrowOverlay(arrows: arrows, cell: cell, files: files, ranks: ranks)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
        .confirmationDialog("Promote to", isPresented: promotionBinding, titleVisibility: .visible) {
            ForEach([PieceType.queen, .rook, .bishop, .knight], id: \.self) { type in
                Button(promotionName(type)) {
                    if let p = promotionPending { onMove(p.from, p.to, type) }
                    promotionPending = nil
                    selected = nil
                }
            }
            Button("Cancel", role: .cancel) { promotionPending = nil }
        }
    }

    private func squareView(file: Int, rank: Int, cell: CGFloat) -> some View {
        let sq = Square.make(file: file, rank: rank)
        let isLight = (file + rank) % 2 != 0
        let piece = board.piece(at: sq)

        return ZStack {
            Rectangle().fill(isLight ? light : dark)

            if lastMove?.from == sq || lastMove?.to == sq {
                Rectangle().fill(Color.yellow.opacity(0.35))
            }
            if let w = wrongSquares, w.from == sq || w.to == sq {
                Rectangle().fill(Color.red.opacity(0.45))
            }
            if selected == sq {
                Rectangle().fill(Color.blue.opacity(0.45))
            }
            if targets.contains(sq) {
                if piece == nil {
                    Circle().fill(Color.black.opacity(0.22))
                        .frame(width: cell * 0.3, height: cell * 0.3)
                } else {
                    Circle().strokeBorder(Color.black.opacity(0.3), lineWidth: cell * 0.08)
                        .frame(width: cell * 0.92, height: cell * 0.92)
                }
            }
            if let piece {
                PieceGlyph(piece: piece, size: cell * 0.82)
            }
            coordinateLabels(file: file, rank: rank, isLight: isLight, cell: cell)
        }
        .frame(width: cell, height: cell)
        .contentShape(Rectangle())
        .onTapGesture { tap(sq) }
    }

    @ViewBuilder
    private func coordinateLabels(file: Int, rank: Int, isLight: Bool, cell: CGFloat) -> some View {
        let labelColor = (isLight ? dark : light).opacity(0.95)
        let isBottomRow = (orientation == .white && rank == 0) || (orientation == .black && rank == 7)
        let isLeftCol = (orientation == .white && file == 0) || (orientation == .black && file == 7)
        ZStack {
            if isLeftCol {
                Text("\(rank + 1)")
                    .font(.system(size: cell * 0.18, weight: .semibold))
                    .foregroundStyle(labelColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(2)
            }
            if isBottomRow {
                Text(String(UnicodeScalar(UInt8(97 + file))))
                    .font(.system(size: cell * 0.18, weight: .semibold))
                    .foregroundStyle(labelColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(2)
            }
        }
    }

    private func tap(_ sq: Int) {
        guard interactionEnabled else { return }
        if let sel = selected {
            if sel == sq { selected = nil; return }
            if let p = board.piece(at: sq), p.color == board.sideToMove {
                selected = sq
                return
            }
            let moves = legalMovesProvider(sel).filter { $0.to == sq }
            if moves.contains(where: { $0.promotion != nil }) {
                promotionPending = (sel, sq)
            } else if !moves.isEmpty {
                onMove(sel, sq, nil)
                selected = nil
            } else {
                selected = nil
            }
        } else {
            if let p = board.piece(at: sq), p.color == board.sideToMove {
                selected = sq
            }
        }
    }

    private var promotionBinding: Binding<Bool> {
        Binding(get: { promotionPending != nil },
                set: { if !$0 { promotionPending = nil } })
    }

    private func promotionName(_ type: PieceType) -> String {
        switch type {
        case .queen: return "Queen"
        case .rook: return "Rook"
        case .bishop: return "Bishop"
        case .knight: return "Knight"
        default: return ""
        }
    }
}

// MARK: - Piece rendering (solid silhouette + outline)

struct PieceGlyph: View {
    let piece: Piece
    let size: CGFloat

    /// Asset-catalog name expected for image-based pieces, e.g. "wK", "bN".
    private var assetName: String {
        let color = piece.color == .white ? "w" : "b"
        let kind: String
        switch piece.type {
        case .king:   kind = "K"
        case .queen:  kind = "Q"
        case .rook:   kind = "R"
        case .bishop: kind = "B"
        case .knight: kind = "N"
        case .pawn:   kind = "P"
        }
        return color + kind
    }

    var body: some View {
        if let image = UIImage(named: assetName) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 1.22, height: size * 1.22)
        } else {
            fallbackGlyph
        }
    }

    // Fallback used until real piece artwork is added to the asset catalog.
    private var fill: Color { piece.color == .white ? .white : Color(white: 0.08) }
    private var outline: Color { piece.color == .white ? .black : Color(white: 0.75) }
    private var stroke: CGFloat { max(1, size * 0.045) }
    private var offsets: [CGSize] {
        [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
            .map { CGSize(width: CGFloat($0.0) * stroke, height: CGFloat($0.1) * stroke) }
    }

    private var fallbackGlyph: some View {
        ZStack {
            ForEach(Array(offsets.enumerated()), id: \.offset) { _, off in
                Text(piece.silhouette)
                    .font(.system(size: size))
                    .foregroundStyle(outline)
                    .offset(off)
            }
            Text(piece.silhouette)
                .font(.system(size: size))
                .foregroundStyle(fill)
        }
        .shadow(color: .black.opacity(0.2), radius: 0.5, y: 0.5)
    }
}

// MARK: - Arrow overlay

private struct ArrowOverlay: View {
    let arrows: [BoardArrow]
    let cell: CGFloat
    let files: [Int]
    let ranks: [Int]

    private let color = Color(red: 0.18, green: 0.55, blue: 0.30)

    var body: some View {
        Canvas { ctx, _ in
            // Draw alternatives first so the main arrow sits on top.
            for arrow in arrows.sorted(by: { !$0.isMain && $1.isMain }) {
                draw(arrow, in: ctx)
            }
        }
    }

    private func center(_ sq: Int) -> CGPoint {
        let col = files.firstIndex(of: Square.file(sq)) ?? 0
        let row = ranks.firstIndex(of: Square.rank(sq)) ?? 0
        return CGPoint(x: (CGFloat(col) + 0.5) * cell, y: (CGFloat(row) + 0.5) * cell)
    }

    private func draw(_ arrow: BoardArrow, in ctx: GraphicsContext) {
        let start = center(arrow.from)
        let end = center(arrow.to)
        let dx = end.x - start.x, dy = end.y - start.y
        let len = max(hypot(dx, dy), 0.001)
        let ux = dx / len, uy = dy / len

        let lineWidth = arrow.isMain ? cell * 0.18 : cell * 0.085
        let opacity = arrow.isMain ? 0.92 : 0.42
        let head = cell * (arrow.isMain ? 0.40 : 0.30)

        // Pull the shaft in from both ends a little.
        let p0 = CGPoint(x: start.x + ux * cell * 0.18, y: start.y + uy * cell * 0.18)
        let shaftEnd = CGPoint(x: end.x - ux * head, y: end.y - uy * head)

        var shaft = Path()
        shaft.move(to: p0)
        shaft.addLine(to: shaftEnd)
        ctx.stroke(shaft, with: .color(color.opacity(opacity)),
                   style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

        // Arrowhead triangle.
        let px = -uy, py = ux
        let halfW = head * 0.62
        let tip = end
        let left = CGPoint(x: shaftEnd.x + px * halfW, y: shaftEnd.y + py * halfW)
        let right = CGPoint(x: shaftEnd.x - px * halfW, y: shaftEnd.y - py * halfW)
        var headPath = Path()
        headPath.move(to: tip)
        headPath.addLine(to: left)
        headPath.addLine(to: right)
        headPath.closeSubpath()
        ctx.fill(headPath, with: .color(color.opacity(opacity)))
    }
}
