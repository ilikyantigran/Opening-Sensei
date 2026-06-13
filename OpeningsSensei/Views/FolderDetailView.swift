//
//  FolderDetailView.swift
//  OpeningsSensei
//
//  Lists the openings filed under a folder. Supports renaming the folder and
//  removing openings from it (or deleting them).
//

import SwiftUI
import SwiftData

struct FolderDetailView: View {
    @Bindable var folder: Folder
    @Environment(\.modelContext) private var modelContext
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showAddOpenings = false

    private var openings: [Opening] {
        folder.openings.sorted { $0.dateAdded > $1.dateAdded }
    }

    var body: some View {
        Group {
            if openings.isEmpty {
                ContentUnavailableView {
                    Label("Empty folder", systemImage: "folder")
                } description: {
                    Text("Tap + to add openings to this folder.")
                } actions: {
                    Button("Add Openings") { showAddOpenings = true }
                        .buttonStyle(ZenPrimaryButtonStyle())
                        .frame(maxWidth: 240)
                }
            } else {
                List {
                    ForEach(openings) { opening in
                        NavigationLink(value: opening) { OpeningRow(opening: opening) }
                    }
                    .onDelete(perform: removeFromFolder)
                }
                .listRowBackground(Theme.surface)
            }
        }
        .zenScreen()
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAddOpenings = true } label: {
                    Label("Add Openings", systemImage: "plus")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { renameText = folder.name; showRename = true } label: {
                    Label("Rename", systemImage: "pencil")
                }
            }
        }
        .sheet(isPresented: $showAddOpenings) {
            AddOpeningsToFolderView(folder: folder)
        }
        .alert("Rename Folder", isPresented: $showRename) {
            TextField("Folder name", text: $renameText)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { folder.name = name }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Swipe-to-remove takes the opening out of this folder (keeps the opening,
    /// and any membership in other folders).
    private func removeFromFolder(_ offsets: IndexSet) {
        let list = openings
        for index in offsets {
            list[index].folders.removeAll { $0 === folder }
        }
    }
}

/// Sheet to pick which openings belong to a folder (tap to toggle membership).
private struct AddOpeningsToFolderView: View {
    @Bindable var folder: Folder
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Opening.dateAdded, order: .reverse) private var allOpenings: [Opening]

    var body: some View {
        NavigationStack {
            Group {
                if allOpenings.isEmpty {
                    ContentUnavailableView("No openings yet", systemImage: "books.vertical")
                } else {
                    List(allOpenings) { opening in
                        Button { toggle(opening) } label: {
                            HStack {
                                Image(systemName: isMember(opening) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isMember(opening) ? Color.accentColor : .secondary)
                                Text(opening.name).foregroundStyle(.primary)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .zenScreen()
            .navigationTitle("Add to \(folder.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func isMember(_ opening: Opening) -> Bool {
        opening.folders.contains { $0 === folder }
    }

    private func toggle(_ opening: Opening) {
        if let index = opening.folders.firstIndex(where: { $0 === folder }) {
            opening.folders.remove(at: index)
        } else {
            opening.folders.append(folder)
        }
    }
}
