import SwiftUI
import AuthenticationServices

enum AuthState {
    case loggedOut
    case loading
    case loggedIn(DiscordUser)
    case error(String)
}

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var state: AuthState = .loggedOut

    private let oauthService = DiscordOAuthService()
    private var pendingState: String?
    private var pendingCodeVerifier: String?

    var isLoading: Bool {
        if case .loading = state { return true }
        return false
    }

    func signIn() {
        state = .loading
        if DiscordOAuth.isDiscordAppInstalled() {
            signInWithDiscordApp()
        } else {
            signInWithBrowser()
        }
    }

    func signOut() {
        pendingState = nil
        pendingCodeVerifier = nil
        state = .loggedOut
    }

    // Called by onOpenURL when the Discord app redirects back to us.
    func handleCallback(url: URL) {
        guard
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
            let returnedState = components.queryItems?.first(where: { $0.name == "state" })?.value,
            returnedState == pendingState,
            let verifier = pendingCodeVerifier
        else {
            if case .loading = state {
                state = .error("Invalid or mismatched callback URL.")
            }
            return
        }
        pendingState = nil
        pendingCodeVerifier = nil
        exchangeAndFetch(code: code, codeVerifier: verifier)
    }

    // MARK: - Private

    private func signInWithDiscordApp() {
        let verifier = DiscordOAuth.generateCodeVerifier()
        let challenge = DiscordOAuth.codeChallenge(from: verifier)
        let state = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        pendingState = state
        pendingCodeVerifier = verifier

        guard let url = DiscordOAuth.discordAppOAuthURL(state: state, codeChallenge: challenge) else {
            self.state = .error("Could not build Discord app URL.")
            return
        }
        UIApplication.shared.open(url) { [weak self] success in
            if !success {
                self?.signInWithBrowser()
            }
        }
    }

    private func signInWithBrowser() {
        Task {
            do {
                let (code, verifier) = try await oauthService.authenticate()
                exchangeAndFetch(code: code, codeVerifier: verifier)
            } catch OAuthError.authCancelled {
                state = .loggedOut
            } catch {
                state = .error(error.localizedDescription)
            }
        }
    }

    private func exchangeAndFetch(code: String, codeVerifier: String) {
        Task {
            do {
                let tokenResponse = try await oauthService.exchangeCode(code, codeVerifier: codeVerifier)
                let user = try await oauthService.fetchUser(accessToken: tokenResponse.accessToken)
                state = .loggedIn(user)
            } catch {
                state = .error(error.localizedDescription)
            }
        }
    }
}
