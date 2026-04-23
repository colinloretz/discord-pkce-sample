import SwiftUI

@main
struct oauth_sampleApp: App {
    @StateObject private var authVM = AuthViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authVM)
                .onOpenURL { url in
                    authVM.handleCallback(url: url)
                }
        }
    }
}
