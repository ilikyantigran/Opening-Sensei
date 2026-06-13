//
//  OpeningLinesView.swift
//  OpeningsSensei
//
//  Lists every root-to-leaf line in the opening with its per-color status.
//

import SwiftUI

struct OpeningLinesView: View {
    let opening: Opening

    private var lines: [String] { opening.leafKeys }

    var body: some View {
        List {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                VStack(alignment: .leading, spacing: 6) {
                    Text(prettyLine(line))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 14) {
                        statusChip(title: "W", status: opening.progress.white.lines[line])
                        statusChip(title: "B", status: opening.progress.black.lines[line])
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .listRowBackground(Theme.surface)
        .zenScreen()
        .navigationTitle("\(lines.count) Lines")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Number the moves for readability: "1. e4 c5 2. Nf3 ..."
    private func prettyLine(_ line: String) -> String {
        let sans = line.split(separator: " ").map(String.init)
        var out = ""
        for (i, san) in sans.enumerated() {
            if i % 2 == 0 { out += "\(i / 2 + 1). " }
            out += san + " "
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    @ViewBuilder
    private func statusChip(title: String, status: LineStatus?) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color(for: status)).frame(width: 9, height: 9)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func color(for status: LineStatus?) -> Color {
        switch status {
        case .clean: return .green
        case .mistake: return .red
        case nil: return Color(.systemGray3)
        }
    }
}
