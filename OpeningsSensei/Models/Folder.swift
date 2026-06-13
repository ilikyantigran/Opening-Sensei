//
//  Folder.swift
//  OpeningsSensei
//
//  A simple named container for grouping openings. Folders carry no training
//  status — just a name and the openings inside them.
//

import Foundation
import SwiftData

@Model
final class Folder {
    var name: String = ""
    var dateAdded: Date = Date()

    /// Openings filed under this folder. Many-to-many: an opening may belong to
    /// several folders. Deleting a folder leaves the openings intact (it is
    /// simply removed from their `folders`).
    @Relationship(deleteRule: .nullify, inverse: \Opening.folders)
    var openings: [Opening] = []

    init(name: String) {
        self.name = name
        self.dateAdded = Date()
    }
}
