//
//  OpeningDetailView.swift
//  OpeningsSensei
//
//  Per-opening hub: pick a color to train, see its mark, toggle which colors
//  you're practising, and review the line structure.
//

import SwiftUI
import SwiftData
import UIKit

struct OpeningDetailView: View {
    @Bindable var opening: Opening
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Folder.name) private var folders: [Folder]

    @State private var trainingColor: PieceColor? = nil
    @State private var showResetConfirm = false
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var exportURL: URL? = nil
    @State private var didCopy = false

    var body: some View {
        List {
            Section {
                ColorTrainingCard(opening: opening, color: .white) {
                    trainingColor = .white
                }
                ColorTrainingCard(opening: opening, color: .black) {
                    trainingColor = .black
                }
            } header: {
                Text("Train")
            } footer: {
                Text("Green = every line played cleanly · Orange = some lines clean, some with mistakes · Red = mistakes only · Grey = not yet practised.")
            }

            Section("Folders") {
                if folders.isEmpty {
                    Text("No folders yet.").foregroundStyle(.secondary)
                }
                ForEach(folders) { folder in
                    Button { toggleMembership(folder) } label: {
                        HStack {
                            Image(systemName: isMember(folder) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isMember(folder) ? Color.accentColor : .secondary)
                            Text(folder.name).foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
                Button { newFolderName = ""; showNewFolder = true } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
            }

            Section("Lines") {
                LabeledContent("Total lines", value: "\(opening.leafKeys.count)")
                LabeledContent("Added", value: opening.dateAdded.formatted(date: .abbreviated, time: .shortened))
                NavigationLink {
                    OpeningPreviewView(opening: opening)
                } label: {
                    Label("Preview / watch lines", systemImage: "eye")
                }
                NavigationLink {
                    OpeningLinesView(opening: opening)
                } label: {
                    Label("Browse all lines", systemImage: "list.bullet.indent")
                }
            }

            Section("Export") {
                if let url = exportURL {
                    ShareLink(item: url) {
                        Label("Export PGN", systemImage: "square.and.arrow.up")
                    }
                }
                Button { copyPGN() } label: {
                    Label(didCopy ? "Copied!" : "Copy PGN",
                          systemImage: didCopy ? "checkmark" : "doc.on.doc")
                }
            }

            Section {
                Button(role: .destructive) { showResetConfirm = true } label: {
                    Label("Reset progress", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .listRowBackground(Theme.surface)
        .zenScreen()
        .navigationTitle(opening.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { exportURL = makeExportURL() }
        .fullScreenCover(item: $trainingColor) { color in
            TrainingView(opening: opening, trainedColor: color)
        }
        .confirmationDialog("Reset all progress for this opening?",
                            isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                opening.progress = OpeningProgress()
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("New Folder", isPresented: $showNewFolder) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") { createFolderAndAdd() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func isMember(_ folder: Folder) -> Bool {
        opening.folders.contains { $0 === folder }
    }

    private func toggleMembership(_ folder: Folder) {
        if let index = opening.folders.firstIndex(where: { $0 === folder }) {
            opening.folders.remove(at: index)
        } else {
            opening.folders.append(folder)
        }
    }

    private func createFolderAndAdd() {
        let name = newFolderName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let folder = Folder(name: name)
        modelContext.insert(folder)
        opening.folders.append(folder)
    }

    private func makeExportURL() -> URL? {
        let pgn = PGNExporter.export(roots: opening.tree())
        guard !pgn.isEmpty else { return nil }
        let safe = opening.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "-").trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safe.isEmpty ? "opening" : safe).pgn")
        try? pgn.data(using: .utf8)?.write(to: url)
        return url
    }

    private func copyPGN() {
        UIPasteboard.general.string = PGNExporter.export(roots: opening.tree())
        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { didCopy = false }
    }
}

private struct ColorTrainingCard: View {
    let opening: Opening
    let color: PieceColor
    let onTrain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(color == .white ? "White" : "Black")
                    .font(Theme.serif(20))
                    .foregroundStyle(Theme.ink)
                TrainingMarkBadge(mark: opening.mark(for: color))
                Spacer()
            }
            Text(statusText)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Button {
                onTrain()
            } label: {
                Label("Train as \(color == .white ? "White" : "Black")",
                      systemImage: "play.fill")
            }
            .buttonStyle(ZenPrimaryButtonStyle())
        }
        .padding(.vertical, 6)
    }

    private var statusText: String {
        switch opening.mark(for: color) {
        case .untrained: return "Not practised yet."
        case .mixed(let done, let total): return "\(done) of \(total) lines played cleanly."
        case .green: return "Every line mastered."
        case .red: return "Every line still has mistakes — keep practising."
        }
    }
}

/// Allow `PieceColor` to drive a `fullScreenCover(item:)`.
extension PieceColor: Identifiable {
    public var id: String { rawValue }
}
