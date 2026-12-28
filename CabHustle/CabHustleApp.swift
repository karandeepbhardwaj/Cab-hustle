import SwiftUI

@main
struct CabHustleApp: App {
    init() {
        // Before launch finishes, so a tapped notification isn't missed.
        LiveMode.shared.listenForNotificationTaps()
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
