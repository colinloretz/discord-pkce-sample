import Foundation
import AuthenticationServices
import CryptoKit

// MARK: - Configuration

enum DiscordOAuth {
    // Set these from your Discord application at discord.com/developers/applications
    static let clientID = "YOUR_CLIENT_ID"
    // WARNING: In production, never embed the client secret in a shipped app.
    // Move token exchange to a backend server and only pass the authorization code to it.
    static let clientSecret = "YOUR_CLIENT_SECRET"

    static let redirectScheme = "discord-\(clientID)"
    static let redirectURI = "\(redirectScheme)://authorize/callback"

    static let authURL = URL(string: "https://discord.com/api/oauth2/authorize")!
    static let tokenURL = URL(string: "https://discord.com/api/oauth2/token")!
    static let userURL = URL(string: "https://discord.com/api/users/@me")!

    static let scopes = "identify email"

    static func isDiscordAppInstalled() -> Bool {
        guard let url = URL(string: "discord://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    static func discordAppOAuthURL(state: String, codeChallenge: String) -> URL? {
        var components = URLComponents(url: authURL, resolvingAgainstBaseURL: false)!
        components.queryItems = pkceQueryItems(state: state, codeChallenge: codeChallenge)
        var discordComponents = components
        discordComponents.scheme = "discord"
        return discordComponents.url
    }

    // MARK: - PKCE

    static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func codeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func pkceQueryItems(state: String, codeChallenge: String) -> [URLQueryItem] {
        [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: scopes),
            .init(name: "state", value: state),
            .init(name: "code_challenge", value: codeChallenge),
            .init(name: "code_challenge_method", value: "S256"),
        ]
    }
}

// MARK: - Models

struct DiscordTokenResponse: Decodable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    let refreshToken: String
    let scope: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
    }
}

struct DiscordUser: Decodable, Identifiable {
    let id: String
    let username: String
    let discriminator: String
    let globalName: String?
    let avatar: String?
    let email: String?
    let verified: Bool?

    enum CodingKeys: String, CodingKey {
        case id, username, discriminator, avatar, email, verified
        case globalName = "global_name"
    }

    var displayName: String {
        globalName ?? username
    }

    var avatarURL: URL? {
        guard let avatar else { return nil }
        return URL(string: "https://cdn.discordapp.com/avatars/\(id)/\(avatar).png?size=256")
    }
}

// MARK: - Errors

enum OAuthError: LocalizedError {
    case invalidAuthURL
    case authCancelled
    case missingCode
    case tokenExchangeFailed(String)
    case userFetchFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidAuthURL: return "Could not build the authorization URL."
        case .authCancelled: return "Sign-in was cancelled."
        case .missingCode: return "No authorization code in the redirect."
        case .tokenExchangeFailed(let msg): return "Token exchange failed: \(msg)"
        case .userFetchFailed(let msg): return "Could not fetch user info: \(msg)"
        }
    }
}

// MARK: - OAuth Service

@MainActor
final class DiscordOAuthService: NSObject {
    // Keep a strong reference so the session isn't deallocated mid-flow.
    private var activeSession: ASWebAuthenticationSession?

    // Returns the authorization code and the code verifier needed for token exchange.
    func authenticate() async throws -> (code: String, codeVerifier: String) {
        let verifier = DiscordOAuth.generateCodeVerifier()
        let challenge = DiscordOAuth.codeChallenge(from: verifier)
        let state = UUID().uuidString.replacingOccurrences(of: "-", with: "")

        var components = URLComponents(url: DiscordOAuth.authURL, resolvingAgainstBaseURL: false)!
        components.queryItems = DiscordOAuth.pkceQueryItems(state: state, codeChallenge: challenge)
        guard let authURL = components.url else { throw OAuthError.invalidAuthURL }

        let code = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: DiscordOAuth.redirectScheme
            ) { [weak self] callbackURL, error in
                self?.activeSession = nil
                if let error {
                    let asError = error as? ASWebAuthenticationSessionError
                    if asError?.code == .canceledLogin {
                        continuation.resume(throwing: OAuthError.authCancelled)
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                guard
                    let callbackURL,
                    let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                    let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
                    let returnedState = components.queryItems?.first(where: { $0.name == "state" })?.value,
                    returnedState == state
                else {
                    continuation.resume(throwing: OAuthError.missingCode)
                    return
                }
                continuation.resume(returning: code)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            session.start()
        }

        return (code, verifier)
    }

    func exchangeCode(_ code: String, codeVerifier: String) async throws -> DiscordTokenResponse {
        var request = URLRequest(url: DiscordOAuth.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body: [String: String] = [
            "client_id": DiscordOAuth.clientID,
            "client_secret": DiscordOAuth.clientSecret,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": DiscordOAuth.redirectURI,
            "code_verifier": codeVerifier,
        ]
        request.httpBody = body
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown"
            throw OAuthError.tokenExchangeFailed(body)
        }
        return try JSONDecoder().decode(DiscordTokenResponse.self, from: data)
    }

    func fetchUser(accessToken: String) async throws -> DiscordUser {
        var request = URLRequest(url: DiscordOAuth.userURL)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? "unknown"
            throw OAuthError.userFetchFailed(body)
        }
        return try JSONDecoder().decode(DiscordUser.self, from: data)
    }
}

extension DiscordOAuthService: ASWebAuthenticationPresentationContextProviding {
    // Called on the main thread by ASWebAuthenticationSession; safe to access UIApplication here.
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }
}
