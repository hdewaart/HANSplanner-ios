import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

@MainActor
final class NativeSocialSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private struct ProviderTokenResponse: Decodable {
        let idToken: String?
        let error: String?
        let errorDescription: String?

        enum CodingKeys: String, CodingKey {
            case idToken = "id_token"
            case error
            case errorDescription = "error_description"
        }
    }

    private var webAuthenticationSession: ASWebAuthenticationSession?
    private var authorizationContinuation: CheckedContinuation<URL, Error>?

    func idToken(for provider: String, challenge: NativeOAuthChallenge) async throws -> String {
        let configuration: (
            clientID: String,
            redirectURI: String,
            authorizationEndpoint: URL,
            tokenEndpoint: URL,
            scopes: String,
            prompt: String
        )

        switch provider {
        case "google":
            configuration = try googleConfiguration()
        case "microsoft":
            configuration = (
                clientID: challenge.clientID,
                redirectURI: "msauth.com.hansplanner.ios://auth",
                authorizationEndpoint: URL(
                    string: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize"
                )!,
                tokenEndpoint: URL(
                    string: "https://login.microsoftonline.com/common/oauth2/v2.0/token"
                )!,
                scopes: "openid profile email User.Read",
                prompt: "select_account"
            )
        default:
            throw NativeSocialSignInError.configuration("Unsupported sign-in provider.")
        }

        guard !configuration.clientID.isEmpty,
              let callbackScheme = URLComponents(
                string: configuration.redirectURI
              )?.scheme else {
            throw NativeSocialSignInError.configuration(
                "The sign-in provider is missing its iOS client configuration."
            )
        }

        let state = try secureRandomString(byteCount: 24)
        let verifier = try secureRandomString(byteCount: 32)
        let codeChallenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLString
        let authorizationURL = try makeAuthorizationURL(
            endpoint: configuration.authorizationEndpoint,
            clientID: configuration.clientID,
            redirectURI: configuration.redirectURI,
            scopes: configuration.scopes,
            nonce: challenge.nonce,
            state: state,
            codeChallenge: codeChallenge,
            prompt: configuration.prompt
        )
        let callbackURL = try await authenticate(
            at: authorizationURL,
            callbackScheme: callbackScheme
        )
        let callback = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)
        guard callback?.queryItems?.first(where: { $0.name == "state" })?.value == state else {
            throw NativeSocialSignInError.authorization("The sign-in response could not be verified.")
        }
        if let providerError = callback?.queryItems?.first(where: { $0.name == "error" })?.value {
            throw NativeSocialSignInError.authorization(
                callback?.queryItems?.first(where: { $0.name == "error_description" })?.value
                    ?? providerError
            )
        }
        guard let authorizationCode = callback?.queryItems?
            .first(where: { $0.name == "code" })?.value,
              !authorizationCode.isEmpty else {
            throw NativeSocialSignInError.authorization(
                "The provider did not return an authorization code."
            )
        }

        return try await exchangeAuthorizationCode(
            authorizationCode,
            verifier: verifier,
            configuration: configuration
        )
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? UIWindow(frame: .zero)
    }

    private func googleConfiguration() throws -> (
        clientID: String,
        redirectURI: String,
        authorizationEndpoint: URL,
        tokenEndpoint: URL,
        scopes: String,
        prompt: String
    ) {
        let clientID = Bundle.main.object(forInfoDictionaryKey: "GOOGLE_IOS_CLIENT_ID") as? String
        let reversedClientID = Bundle.main.object(
            forInfoDictionaryKey: "GOOGLE_IOS_REVERSED_CLIENT_ID"
        ) as? String
        guard let clientID, !clientID.isEmpty,
              let reversedClientID, !reversedClientID.isEmpty,
              clientID.hasSuffix(".apps.googleusercontent.com") else {
            throw NativeSocialSignInError.configuration(
                "Set GOOGLE_IOS_CLIENT_ID and GOOGLE_IOS_REVERSED_CLIENT_ID in the iOS app configuration."
            )
        }
        let expectedReversedClientID = "com.googleusercontent.apps."
            + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        guard reversedClientID == expectedReversedClientID else {
            throw NativeSocialSignInError.configuration(
                "The Google iOS client ID and reversed client ID do not match."
            )
        }
        return (
            clientID: clientID,
            redirectURI: "\(reversedClientID):/oauth2redirect",
            authorizationEndpoint: URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!,
            tokenEndpoint: URL(string: "https://oauth2.googleapis.com/token")!,
            scopes: "openid email profile",
            prompt: "select_account"
        )
    }

    private func makeAuthorizationURL(
        endpoint: URL,
        clientID: String,
        redirectURI: String,
        scopes: String,
        nonce: String,
        state: String,
        codeChallenge: String,
        prompt: String
    ) throws -> URL {
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw NativeSocialSignInError.configuration("The provider authorization URL is invalid.")
        }
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: prompt)
        ]
        guard let url = components.url else {
            throw NativeSocialSignInError.configuration(
                "Could not create the provider authorization URL."
            )
        }
        return url
    }

    private func authenticate(at url: URL, callbackScheme: String) async throws -> URL {
        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<URL, Error>) in
            authorizationContinuation = continuation
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme
            ) { [weak self] callbackURL, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.finishAuthorization(with: .failure(error))
                    } else if let callbackURL {
                        self.finishAuthorization(with: .success(callbackURL))
                    } else {
                        self.finishAuthorization(
                            with: .failure(
                                NativeSocialSignInError.authorization(
                                    "The provider returned no sign-in response."
                                )
                            )
                        )
                    }
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            webAuthenticationSession = session
            if !session.start() {
                finishAuthorization(
                    with: .failure(
                        NativeSocialSignInError.authorization(
                            "Could not open the provider sign-in page."
                        )
                    )
                )
            }
        }
    }

    private func finishAuthorization(with result: Result<URL, Error>) {
        guard let continuation = authorizationContinuation else { return }
        authorizationContinuation = nil
        webAuthenticationSession = nil
        continuation.resume(with: result)
    }

    private func exchangeAuthorizationCode(
        _ authorizationCode: String,
        verifier: String,
        configuration: (
            clientID: String,
            redirectURI: String,
            authorizationEndpoint: URL,
            tokenEndpoint: URL,
            scopes: String,
            prompt: String
        )
    ) async throws -> String {
        var request = URLRequest(url: configuration.tokenEndpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue(
            "application/x-www-form-urlencoded",
            forHTTPHeaderField: "Content-Type"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "code", value: authorizationCode),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURI)
        ]
        guard let body = form.percentEncodedQuery?.data(using: .utf8) else {
            throw NativeSocialSignInError.authorization("Could not prepare the sign-in request.")
        }
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw NativeSocialSignInError.authorization(
                "The provider returned an invalid token response."
            )
        }
        let tokenResponse = try? JSONDecoder().decode(ProviderTokenResponse.self, from: data)
        guard (200..<300).contains(response.statusCode) else {
            throw NativeSocialSignInError.authorization(
                tokenResponse?.errorDescription
                    ?? tokenResponse?.error
                    ?? "The provider could not complete sign-in."
            )
        }
        guard let idToken = tokenResponse?.idToken, !idToken.isEmpty else {
            throw NativeSocialSignInError.authorization(
                "The provider did not return an identity token."
            )
        }
        return idToken
    }

    private func secureRandomString(byteCount: Int) throws -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw NativeSocialSignInError.authorization(
                "Could not generate secure sign-in state."
            )
        }
        return Data(bytes).base64URLString
    }
}

private enum NativeSocialSignInError: LocalizedError {
    case configuration(String)
    case authorization(String)

    var errorDescription: String? {
        switch self {
        case let .configuration(message), let .authorization(message):
            return message
        }
    }
}

private extension Data {
    var base64URLString: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
