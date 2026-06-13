//
//  OpeningsSenseiApp.swift
//  OpeningsSensei
//
//  Created by 1234 on 13.06.2026.
//

import SwiftUI
import SwiftData

@main
struct OpeningsSenseiApp: App {
    init() { Theme.applyAppearance() }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Opening.self,
            Folder.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(Theme.goldDeep)
                .preferredColorScheme(.light)
        }
        .modelContainer(sharedModelContainer)
    }
}
