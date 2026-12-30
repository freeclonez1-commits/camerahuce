import SwiftUI

@main
struct CamGuideLUTApp: App {
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            CameraScreenView()
                .preferredColorScheme(.dark)
                .environmentObject(settings)
                .statusBarHidden(true)
        }
    }
}
