import CryptoKit
import Foundation
import Security
import WebKit

@MainActor
final class XboxLiveAuth: ObservableObject {
    static let clientId = "000000004C12AE6F"
    static let redirect = "https://login.live.com/oauth20_desktop.srf"
    static let scope = "service::user.auth.xboxlive.com::MBI_SSL"

    @Published private(set) var signedIn = false
    @Published private(set) var status = "Not signed in"
    @Published var errorMessage: String?
    @Published var signInRequest: MicrosoftSignInRequest?

    private var signInContinuation: CheckedContinuation<URL, Error>?
    private let keychainService = "dev.savegarage.xboxlive"

    func restore(engine: EngineController) async {
        guard let refresh = readKeychain("refresh") else { return }
        do {
            let tokens = try await refreshTokens(refresh)
            try store(tokens)
            _ = try await engine.postXboxCloud(action: "iostoken", body: [
                "accessToken": tokens.access,
                "refreshToken": tokens.refresh ?? refresh
            ])
            signedIn = true
            status = "Signed in"
        } catch {
            status = "Sign in again"
        }
    }

    func signIn(engine: EngineController) async {
        errorMessage = nil
        status = "Waiting for Microsoft"
        do {
            let verifier = Self.pkceVerifier()
            let tokens = try await authorize(verifier: verifier)
            try store(tokens)
            _ = try await engine.postXboxCloud(action: "iostoken", body: [
                "accessToken": tokens.access,
                "refreshToken": tokens.refresh ?? ""
            ])
            signedIn = true
            status = "Signed in"
        } catch {
            signedIn = false
            status = "Not signed in"
            errorMessage = error.localizedDescription
        }
    }

    func signOut(engine: EngineController) async {
        cancelSignIn()
        deleteKeychain("refresh")
        deleteKeychain("access")
        await Self.clearMicrosoftCookies()
        _ = try? await engine.postXboxCloud(action: "iosout")
        signedIn = false
        status = "Not signed in"
    }

    func completeSignIn(_ url: URL) {
        finishSignIn(.success(url))
        signInRequest = nil
    }

    func cancelSignIn() {
        guard signInContinuation != nil else { return }
        finishSignIn(.failure(EngineError.message("Sign-in was cancelled.")))
        signInRequest = nil
    }

    static func isDesktopRedirect(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let liveHost = host == "login.live.com" || host.hasSuffix(".login.live.com")
        return liveHost && url.path.lowercased() == "/oauth20_desktop.srf"
    }

    private struct Tokens {
        let access: String
        let refresh: String?
    }

    private func authorize(verifier: String) async throws -> Tokens {
        var parts = URLComponents(string: "https://login.live.com/oauth20_authorize.srf")!
        parts.queryItems = [
            URLQueryItem(name: "client_id", value: Self.clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirect),
            URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "code_challenge", value: Self.pkceChallenge(verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let url = parts.url else {
            throw EngineError.message("Could not start Microsoft sign-in.")
        }
        let callback = try await presentSignIn(url: url)
        if let error = Self.callbackValue(callback, "error") {
            let detail = Self.callbackValue(callback, "error_description") ?? error
            throw EngineError.message(detail)
        }
        guard let code = Self.callbackValue(callback, "code"), !code.isEmpty else {
            throw EngineError.message("Microsoft did not return a sign-in code.")
        }
        return try await exchange(code: code, verifier: verifier)
    }

    private func presentSignIn(url: URL) async throws -> URL {
        if signInContinuation != nil {
            cancelSignIn()
        }
        return try await withCheckedThrowingContinuation { continuation in
            signInContinuation = continuation
            signInRequest = MicrosoftSignInRequest(url: url)
        }
    }

    private func finishSignIn(_ result: Result<URL, Error>) {
        guard let continuation = signInContinuation else { return }
        signInContinuation = nil
        continuation.resume(with: result)
    }

    private func exchange(code: String, verifier: String) async throws -> Tokens {
        try await tokenRequest([
            "client_id": Self.clientId,
            "code": code,
            "grant_type": "authorization_code",
            "redirect_uri": Self.redirect,
            "scope": Self.scope,
            "code_verifier": verifier
        ])
    }

    private func refreshTokens(_ refresh: String) async throws -> Tokens {
        try await tokenRequest([
            "client_id": Self.clientId,
            "grant_type": "refresh_token",
            "refresh_token": refresh,
            "scope": Self.scope,
            "redirect_uri": Self.redirect
        ])
    }

    private func tokenRequest(_ fields: [String: String]) async throws -> Tokens {
        var request = URLRequest(url: URL(string: "https://login.live.com/oauth20_token.srf")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = fields.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value)"
        }.joined(separator: "&").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let access = json["access_token"] as? String else {
            let detail = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "token exchange failed"
            throw EngineError.message(detail)
        }
        return Tokens(access: access, refresh: json["refresh_token"] as? String)
    }

    private func store(_ tokens: Tokens) throws {
        writeKeychain("access", tokens.access)
        if let refresh = tokens.refresh { writeKeychain("refresh", refresh) }
    }

    static func callbackValue(_ url: URL, _ name: String) -> String? {
        if let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == name })?.value, !value.isEmpty {
            return value
        }
        guard let fragment = url.fragment, !fragment.isEmpty else { return nil }
        var parts = URLComponents()
        parts.query = fragment.hasPrefix("?") ? String(fragment.dropFirst()) : fragment
        return parts.queryItems?.first(where: { $0.name == name })?.value
    }

    private static func pkceVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func pkceChallenge(_ verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func clearMicrosoftCookies() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let doomed = records.filter { record in
            let name = record.displayName.lowercased()
            return name.contains("live.com") || name.contains("microsoftonline.com")
        }
        await store.removeData(ofTypes: types, for: doomed)
    }

    private func writeKeychain(_ account: String, _ value: String) {
        deleteKeychain(account)
        let payload: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(payload as CFDictionary, nil)
    }

    private func readKeychain(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func deleteKeychain(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
