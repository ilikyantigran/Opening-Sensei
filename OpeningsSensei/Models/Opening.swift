//
//  Opening.swift
//  OpeningsSensei
//
//  Persistent opening model (SwiftData) plus per-color training progress and
//  the derived training "mark" shown in the list.
//

import Foundation
import SwiftData

// MARK: - Training status of a single leaf line

nonisolated enum LineStatus: String, Codable {
    case clean      // completed to the leaf with no wrong moves
    case mistake    // a wrong move was made on the way to this leaf
}

// MARK: - Per-color progress

/// Maps leaf-line key -> status. Absence of a key means "not yet practised".
nonisolated struct ColorProgress: Codable {
    var lines: [String: LineStatus] = [:]
}

nonisolated struct OpeningProgress: Codable {
    var white = ColorProgress()
    var black = ColorProgress()

    func progress(for color: PieceColor) -> ColorProgress {
        color == .white ? white : black
    }

    mutating func set(_ status: LineStatus, forLine key: String, color: PieceColor) {
        if color == .white { white.lines[key] = status }
        else { black.lines[key] = status }
    }
}

// MARK: - Derived mark

enum TrainingMark {
    case untrained                       // grey: nothing practised
    case mixed(done: Int, total: Int)    // yellow: practised but not all-clean / all-mistake
    case green                           // every line clean
    case red                             // every line has mistakes

    /// Compute the mark for one color. Green only if *all* lines are clean,
    /// red only if *all* lines have mistakes; anything in between is yellow.
    static func compute(progress: ColorProgress, allLeafKeys: [String]) -> TrainingMark {
        guard !allLeafKeys.isEmpty else { return .untrained }
        var clean = 0
        var mistake = 0
        for key in allLeafKeys {
            switch progress.lines[key] {
            case .clean: clean += 1
            case .mistake: mistake += 1
            case nil: break
            }
        }
        let total = allLeafKeys.count
        if clean == 0 && mistake == 0 { return .untrained }
        if clean == total { return .green }
        if mistake == total { return .red }
        return .mixed(done: clean, total: total)
    }
}

// MARK: - Whether the user has opted to train each color

nonisolated struct ColorSelection: Codable {
    var white = false
    var black = false
}

// MARK: - SwiftData model

@Model
final class Opening {
    var name: String
    var dateAdded: Date

    /// Serialized move tree (SNode array, JSON encoded).
    var treeData: Data
    /// Serialized OpeningProgress (JSON encoded).
    var progressData: Data
    /// Which colors the user has marked for training (the per-opening checkboxes).
    var selectionData: Data
    /// Folders this opening belongs to (many-to-many; inverse of `Folder.openings`).
    var folders: [Folder] = []

    init(name: String, roots: [MoveNode]) {
        self.name = name
        self.dateAdded = Date()
        self.treeData = (try? JSONEncoder().encode(OpeningTree.serialize(roots))) ?? Data()
        self.progressData = (try? JSONEncoder().encode(OpeningProgress())) ?? Data()
        self.selectionData = (try? JSONEncoder().encode(ColorSelection())) ?? Data()
    }

    // MARK: Decoded accessors

    var serializedRoots: [SNode] {
        (try? JSONDecoder().decode([SNode].self, from: treeData)) ?? []
    }

    /// Rebuilt in-memory tree (recomputed on access).
    func tree() -> [MoveNode] {
        OpeningTree.rebuild(serializedRoots)
    }

    var progress: OpeningProgress {
        get { (try? JSONDecoder().decode(OpeningProgress.self, from: progressData)) ?? OpeningProgress() }
        set { progressData = (try? JSONEncoder().encode(newValue)) ?? progressData }
    }

    var selection: ColorSelection {
        get { (try? JSONDecoder().decode(ColorSelection.self, from: selectionData)) ?? ColorSelection() }
        set { selectionData = (try? JSONEncoder().encode(newValue)) ?? selectionData }
    }

    // MARK: Convenience

    var leafKeys: [String] { OpeningTree.leafKeys(tree()) }

    func mark(for color: PieceColor) -> TrainingMark {
        TrainingMark.compute(progress: progress.progress(for: color), allLeafKeys: leafKeys)
    }

    /// Record the outcome of a completed line for a color.
    func record(lineKey: String, clean: Bool, color: PieceColor) {
        var p = progress
        // Once clean, a later clean run keeps it clean; a mistake run downgrades it.
        p.set(clean ? .clean : .mistake, forLine: lineKey, color: color)
        progress = p
    }
}
