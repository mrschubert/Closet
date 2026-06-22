//
//  ClosetApp.swift
//  Closet
//
//  Created by 白鸽 on 2026/6/22.
//

import SwiftUI
import SwiftData

@main
struct ClosetApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            HosieryItem.self,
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
        }
        .modelContainer(sharedModelContainer)
    }
}
