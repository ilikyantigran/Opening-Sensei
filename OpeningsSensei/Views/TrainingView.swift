//
//  TrainingView.swift
//  OpeningsSensei
//
//  The training session: play the opening for your color, get correct/wrong
//  feedback, re-roll the opponent's reply, and have progress recorded.
//

import SwiftUI
import SwiftData

struct TrainingView: View {
    @Bindable var opening: Opening
    let trainedColor: PieceColor
    @Environment(\.dismiss) private var dismiss

    @State private var engine: TrainingEngine
    @State private var flashWrong = false
    @State private var lampPop = false

    init(opening: Opening, trainedColor: PieceColor) {
        self.opening = opening
        self.trainedColor = trainedColor
        let roots = opening.tree()
        var clean: [String: Bool] = [:]
        var studied = Set<String>()
        for (key, status) in opening.progress.progress(for: trainedColor).lines {
            studied.insert(key)
            if status == .clean { clean[key] = true }
        }
        let engine = TrainingEngine(roots: roots, trainedColor: trainedColor,
                                    cleanLines: clean, studied: studied)
        _engine = State(initialValue: engine)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                header

                ChessBoardView(
                    board: engine.board,
                    orientation: engine.orientation,
                    lastMove: engine.lastMove,
                    wrongSquares: flashWrong ? engine.wrongAttemptSquares : nil,
                    interactionEnabled: engine.isUsersTurn,
                    arrows: engine.hintArrows,
                    legalMovesProvider: { engine.legalMoves(from: $0) },
                    onMove: handleMove
                )
                .padding(.horizontal)

                trainedNotice

                feedbackBanner

                moveList

                controls

                Spacer()
            }
            .padding(.top, 8)
            .animation(.easeInOut(duration: 0.25), value: engine.currentLineTrained)
            .zenScreen()
            .navigationTitle("Train: \(trainedColor == .white ? "White" : "Black")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { engine.flipBoard() } label: {
                        Label("Flip board", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
            .onAppear { syncCleanLines() }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 12) {
            Text(opening.name).font(Theme.serif(17)).foregroundStyle(Theme.ink)
            Spacer()
            TrainingMarkBadge(mark: opening.mark(for: trainedColor))
            hintLamp
        }
        .padding(.horizontal)
    }

    /// Always visible; only tappable after a mistake. Gives a small one-time
    /// pop when it becomes available, and shows hint arrows on tap.
    private var hintLamp: some View {
        Button { engine.showHint() } label: {
            Image(systemName: engine.hintAvailable ? "lightbulb.fill" : "lightbulb")
                .font(.title3)
                .foregroundStyle(engine.hintAvailable ? Theme.gold : Theme.muted.opacity(0.4))
                .scaleEffect(lampPop ? 1.28 : 1.0)
        }
        .disabled(!engine.hintAvailable)
        .accessibilityLabel("Show hint")
        .onChange(of: engine.hintAvailable) { _, available in
            guard available else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { lampPop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                withAnimation(.easeOut(duration: 0.22)) { lampPop = false }
            }
        }
    }

    @ViewBuilder
    private var trainedNotice: some View {
        if engine.isUsersTurn && engine.currentLineTrained {
            Label("You've already mastered this line", systemImage: "checkmark.seal.fill")
                .font(.caption).bold()
                .foregroundStyle(Color(hex: 0x2E7D32))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.green.opacity(0.15), in: Capsule())
                .transition(.scale.combined(with: .opacity))
        }
    }

    private var feedbackBanner: some View {
        Text(engine.feedback)
            .font(.callout).bold()
            .foregroundStyle(feedbackColor)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(feedbackColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            .animation(.default, value: engine.feedback)
    }

    private var moveList: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(numbered(engine.playedSAN))
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal)
        }
        .frame(minHeight: 22)
    }

    @ViewBuilder
    private var controls: some View {
        switch engine.phase {
        case .lineComplete where engine.allLinesStudied:
            VStack(spacing: 10) {
                Text("Every line studied — nicely done.")
                    .font(Theme.serif(16))
                    .foregroundStyle(Theme.ink)
                Button {
                    dismiss()
                } label: {
                    Label("Back to opening", systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(ZenPrimaryButtonStyle())
            }
            .padding(.horizontal)
        case .lineComplete:
            VStack(spacing: 10) {
                Button {
                    engine.nextLine()
                } label: {
                    Label("Next line", systemImage: "arrow.right.circle.fill")
                }
                .buttonStyle(ZenPrimaryButtonStyle())
                Button {
                    engine.restartLine()
                } label: {
                    Label("Restart this line", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        case .playing:
            HStack(spacing: 10) {
                Button {
                    engine.restartLine()
                } label: {
                    Label("Restart", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    engine.changeVariation()
                    persistIfNeeded()
                } label: {
                    Label("Variation", systemImage: "shuffle")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!engine.canChangeVariation)
                Button {
                    engine.nextLine()
                } label: {
                    Label("Skip", systemImage: "arrow.right.to.line")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .padding(.horizontal)
        }
    }

    private var feedbackColor: Color {
        let f = engine.feedback
        if f.hasPrefix("✗") { return .red }
        if f.hasPrefix("✓") || f == "Correct." { return .green }
        return .primary
    }

    // MARK: Actions

    private func handleMove(from: Int, to: Int, promo: PieceType?) {
        engine.attempt(from: from, to: to, promotion: promo)
        if engine.wrongAttemptSquares != nil {
            flashWrong = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                flashWrong = false
            }
        }
        persistIfNeeded()
    }

    /// On line completion, persist the result to the opening.
    private func persistIfNeeded() {
        if case let .lineComplete(clean) = engine.phase {
            let key = engine.playedSAN.joined(separator: " ")
            opening.record(lineKey: key, clean: clean, color: trainedColor)
            syncCleanLines()
        }
    }

    /// Tell the engine which lines are already clean so opponent replies steer
    /// toward lines that still need coverage.
    private func syncCleanLines() {
        var map: [String: Bool] = [:]
        for (key, status) in opening.progress.progress(for: trainedColor).lines where status == .clean {
            map[key] = true
        }
        engine.cleanLines = map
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
