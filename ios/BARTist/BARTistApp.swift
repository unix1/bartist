import SwiftUI

@main
struct BARTistApp: App {
    init() {
        BartSettings.migrateSharedSettings()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
