//
//  ContentView.swift
//  OpeningsSensei
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Opening.dateAdded, order: .reverse) private var openings: [Opening]
    @Query(sort: \Folder.name) private var folders: [Folder]

    @AppStorage(SoundManager.enabledKey) private var soundEnabled = true

    @State private var activeSheet: ImportRoute? = nil
    @State private var showFileImporter = false
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var loadError: String?

    private var ungrouped: [Opening] { openings.filter { $0.folders.isEmpty } }

    var body: some View {
        NavigationStack {
            Group {
                if openings.isEmpty && folders.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .zenScreen()
            .navigationTitle("Opening Sensei")
            .navigationDestination(for: Opening.self) { OpeningDetailView(opening: $0) }
            .navigationDestination(for: Folder.self) { FolderDetailView(folder: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        soundEnabled.toggle()
                    } label: {
                        Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    .accessibilityLabel(soundEnabled ? "Mute moves" : "Unmute moves")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { newFolderName = ""; showNewFolder = true } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { activeSheet = .paste(nil) } label: {
                            Label("Paste PGN", systemImage: "doc.on.clipboard")
                        }
                        Button { showFileImporter = true } label: {
                            Label("Import .pgn File", systemImage: "folder")
                        }
                        Button { activeSheet = .manual } label: {
                            Label("Build on Board", systemImage: "hand.draw")
                        }
                    } label: {
                        Label("Add Opening", systemImage: "plus")
                    }
                }
            }
            .sheet(item: $activeSheet) { route in
                switch route {
                case .paste(let text): ImportPGNView(initialText: text ?? "")
                case .manual: ManualBuilderView()
                }
            }
            .fileImporter(isPresented: $showFileImporter,
                          allowedContentTypes: pgnContentTypes,
                          allowsMultipleSelection: false) { handleFileImport($0) }
            .alert("New Folder", isPresented: $showNewFolder) {
                TextField("Folder name", text: $newFolderName)
                Button("Create") { createFolder() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Couldn't open file", isPresented: .constant(loadError != nil)) {
                Button("OK") { loadError = nil }
            } message: {
                Text(loadError ?? "")
            }
        }
    }

    private var listContent: some View {
        List {
            if !folders.isEmpty {
                Section("Folders") {
                    ForEach(folders) { folder in
                        NavigationLink(value: folder) { FolderRow(folder: folder) }
                    }
                    .onDelete(perform: deleteFolders)
                }
            }
            Section(folders.isEmpty ? "" : "Openings") {
                ForEach(ungrouped) { opening in
                    NavigationLink(value: opening) { OpeningRow(opening: opening) }
                }
                .onDelete(perform: deleteUngrouped)
            }
        }
        .listRowBackground(Theme.surface)
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 160, height: 160)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            Text("Opening Sensei")
                .font(Theme.serif(26, .bold))
                .foregroundStyle(Theme.ink)
            Text("Add an opening to start training. Paste PGN, import a .pgn file, or build a line on the board.")
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Paste PGN") { activeSheet = .paste(nil) }
                .buttonStyle(ZenPrimaryButtonStyle())
                .frame(maxWidth: 240)
        }
        .padding()
    }

    private var pgnContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .text, .data]
        if let pgn = UTType(filenameExtension: "pgn") { types.insert(pgn, at: 0) }
        return types
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        modelContext.insert(Folder(name: name))
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                activeSheet = .paste(try String(contentsOf: url, encoding: .utf8))
            } catch {
                loadError = error.localizedDescription
            }
        case .failure(let error):
            loadError = error.localizedDescription
        }
    }

    private func deleteUngrouped(_ offsets: IndexSet) {
        let list = ungrouped
        for index in offsets { modelContext.delete(list[index]) }
    }

    private func deleteFolders(_ offsets: IndexSet) {
        // Openings inside survive (their folder is nullified by the delete rule).
        for index in offsets { modelContext.delete(folders[index]) }
    }
}

/// Which import flow to present.
enum ImportRoute: Identifiable {
    case paste(String?)
    case manual

    var id: String {
        switch self {
        case .paste: return "paste"
        case .manual: return "manual"
        }
    }
}

// MARK: - Rows

struct FolderRow: View {
    let folder: Folder

    var body: some View {
        HStack {
            Image(systemName: "folder.fill").foregroundStyle(Theme.gold)
            Text(folder.name).font(Theme.serif(17)).foregroundStyle(Theme.ink)
            Spacer()
            Text("\(folder.openings.count)")
                .font(.subheadline)
                .foregroundStyle(Theme.goldDeep)
                .padding(.horizontal, 9).padding(.vertical, 2)
                .background(Theme.gold.opacity(0.18), in: Capsule())
        }
        .padding(.vertical, 2)
    }
}

struct OpeningRow: View {
    let opening: Opening

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(opening.name)
                .font(Theme.serif(17))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 16) {
                ColorMarkLabel(title: "White", mark: opening.mark(for: .white))
                ColorMarkLabel(title: "Black", mark: opening.mark(for: .black))
                Spacer()
                Text("\(opening.leafKeys.count) lines")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ColorMarkLabel: View {
    let title: String
    let mark: TrainingMark

    var body: some View {
        HStack(spacing: 5) {
            TrainingMarkBadge(mark: mark)
            Text(title).font(.subheadline)
        }
    }
}

/// The coloured training indicator (green / orange / red / grey + progress).
struct TrainingMarkBadge: View {
    let mark: TrainingMark

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 12, height: 12)
            if case let .mixed(done, total) = mark {
                Text("\(done)/\(total)").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var color: Color {
        switch mark {
        case .untrained: return Color(.systemGray3)
        case .mixed: return Color(hex: 0xE0B200)
        case .green: return .green
        case .red: return .red
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Opening.self, Folder.self], inMemory: true)
}
