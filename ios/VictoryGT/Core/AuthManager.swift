import AuthenticationServices
import Observation
import UIKit

enum AuthError: LocalizedError {
    case couldNotStart
    case badCallback

    var errorDescription: String? {
        switch self {
        case .couldNotStart: return "לא הצלחנו לפתוח את חלון ההתחברות"
        case .badCallback: return "ההתחברות לא הושלמה"
        }
    }
}

/// Google sign-in through the web app.
///
/// Opens /api/mobile/session in Safari's sign-in sheet (ASWebAuthenticationSession).
/// The web app runs its normal NextAuth Google flow and redirects to
/// victorygt://auth?name=<cookie name>&token=<session token>. We keep that token in
/// the Keychain and send it as a cookie, so the existing API routes see a normal session.
@MainActor
@Observable
final class AuthManager {
    private(set) var isSignedIn: Bool
    private(set) var user: SessionUser?
    private(set) var isSigningIn = false

    @ObservationIgnored private var webSession: ASWebAuthenticationSession?
    private let anchorProvider = PresentationAnchorProvider()

    init() {
        isSignedIn = APIClient.shared.sessionCookie != nil
    }

    func signIn() async throws {
        guard !isSigningIn else { return }
        isSigningIn = true
        defer { isSigningIn = false }

        let start = AppConfig.baseURL.appending(path: "api/mobile/session")
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let completion: ASWebAuthenticationSession.CompletionHandler = { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: error ?? AuthError.badCallback)
                }
            }

            let session: ASWebAuthenticationSession
            if #available(iOS 17.4, *) {
                session = ASWebAuthenticationSession(url: start, callback: .customScheme(AppConfig.callbackScheme), completionHandler: completion)
            } else {
                session = ASWebAuthenticationSession(url: start, callbackURLScheme: AppConfig.callbackScheme, completionHandler: completion)
            }
            // Share Safari's cookies, so being signed in on the website makes this instant.
            session.prefersEphemeralWebBrowserSession = false
            session.presentationContextProvider = anchorProvider
            webSession = session
            if !session.start() {
                webSession = nil
                continuation.resume(throwing: AuthError.couldNotStart)
            }
        }
        webSession = nil

        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let name = items.first(where: { $0.name == "name" })?.value, !name.isEmpty,
              let token = items.first(where: { $0.name == "token" })?.value, !token.isEmpty else {
            throw AuthError.badCallback
        }

        APIClient.shared.sessionCookie = SessionCookie(name: name, value: token)
        isSignedIn = true
        await refresh()
    }

    /// Loads the signed-in user and lets NextAuth extend the session token.
    func refresh() async {
        guard APIClient.shared.sessionCookie != nil else {
            isSignedIn = false
            user = nil
            return
        }
        do {
            if let user = try await APIClient.shared.authSession() {
                self.user = user
                isSignedIn = true
            } else {
                // The token expired or was rejected.
                signOut()
            }
        } catch APIError.unauthorized {
            signOut()
        } catch {
            // Offline or server trouble: keep the token and try again later.
        }
    }

    func signOut() {
        APIClient.shared.sessionCookie = nil
        user = nil
        isSignedIn = false
    }

    static func isCancellation(_ error: Error) -> Bool {
        (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
    }
}

private final class PresentationAnchorProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
            if let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first {
                return window
            }
            if let scene {
                return ASPresentationAnchor(windowScene: scene)
            }
            return ASPresentationAnchor()
        }
    }
}
