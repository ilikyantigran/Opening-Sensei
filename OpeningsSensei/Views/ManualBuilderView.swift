//
//  ManualBuilderView.swift
//  OpeningsSensei
//
//  Build an opening by playing moves on the board for both sides. Step back
//  and play a different move to create variations.
//

import SwiftUI
import SwiftData

struct ManualBuilderView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var engine = BuilderEngine()
    @State private var name = ""
    @State private var showSave = false
    @State private var orientation: PieceColor = .white

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ChessBoardView(
                    board: engine.board,
                    orientation: orientation,
                    lastMove: engine.lastMove,
                    legalMovesProvider: { engine.legalMoves(from: $0) },
                    onMove: { from, to, promo in
                        engine.play(from: from, to: to, promotion: promo)
                    }
                )
                .padding(.horizontal)

                Text(engine.feedback)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                currentLine

                HStack {
                    Label("\(engine.variationCount) branch\(engine.variationCount == 1 ? "" : "es")",
                          systemImage: "arrow.triangle.branch")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Button { engine.undo() } label: {
                        Label("Back", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!engine.canUndo)

                    Button { engine.goToStart() } label: {
                        Label("Start", systemImage: "backward.end.fill")
                    }
                    .disabled(!engine.canUndo)

                    Button { orientation = orientation.opposite } label: {
                        Label("Flip", systemImage: "arrow.up.arrow.down")
                    }
                }
                .buttonStyle(.bordered)

                Spacer()
            }
            .padding(.top)
            .zenScreen()
            .navigationTitle("Build Opening")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { showSave = true }
                        .disabled(!engine.hasContent)
                }
            }
            .alert("Name this opening", isPresented: $showSave) {
                TextField("Name", text: $name)
                Button("Save", action: save)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Add a memorable name for this opening.")
            }
        }
    }

    private var currentLine: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(engine.lineSAN.isEmpty ? "—" : numbered(engine.lineSAN))
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal)
        }
    }

    private func numbered(_ sans: [String]) -> String {
        var out = ""
        for (i, san) in sans.enumerated() {
            if i % 2 == 0 { out += "\(i / 2 + 1). " }
            out += san + " "
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let roots = engine.buildRoots() else { return }
        modelContext.insert(Opening(name: trimmed, roots: roots))
        dismiss()
    }
}
