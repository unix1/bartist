import SwiftUI

@main
struct BARTistApp: App {
    init() {
        BartAPI.migrateSharedSettings()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
