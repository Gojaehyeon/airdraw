import SwiftUI

@main
struct AirDrawApp: App {
    @StateObject private var store = OverlayStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
