import SwiftUI

@main
struct MyPiApp: App {
    @State private var appState = AppState()

    init() {
        APIClient.purgeLegacyURLCache()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
        }
    }
}
