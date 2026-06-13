//
//  ImportPGNView.swift
//  OpeningsSensei
//
//  Paste (or review an imported) PGN with variations, name it, and save.
//

import SwiftUI
import SwiftData

struct ImportPGNView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var pgnText: String
    @State private var parseError: String?
    @State private var lineCount: Int?

    init(initialText: String = "") {
        _pgnText = State(initialValue: initialText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Najdorf Sicilian", text: $name)
                }
                Section {
                    TextEditor(text: $pgnText)
                        .frame(minHeight: 180)
                        .font(.system(.body, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("PGN (with variations)")
                } footer: {
                    Text("Paste moves like: 1. e4 c5 2. Nf3 d6 (2... Nc6 3. d4) 3. d4 …")
                }

                if let lineCount {
                    Section {
                        Label("Parsed \(lineCount) line\(lineCount == 1 ? "" : "s").",
                              systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                if let parseError {
                    Section {
                        Label(parseError, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .zenScreen()
            .navigationTitle("Import Opening")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                                  || pgnText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        parseError = nil
        lineCount = nil
        do {
            let roots = try PGNParser.parse(pgnText)
            let opening = Opening(name: name.trimmingCharacters(in: .whitespaces), roots: roots)
            lineCount = OpeningTree.leafCount(roots)
            modelContext.insert(opening)
            dismiss()
        } catch {
            parseError = error.localizedDescription
        }
    }
}
