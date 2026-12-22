import AuthenticationServices
import Foundation
import UIKit

@MainActor
final class NativePasskeySignIn: NSObject,
    ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    private var authorizationController: ASAuthorizationController?
    private var assertionContinuation: CheckedContinuation<String, Error>?

    func assertion(for options: NativePasskeyRequestOptions) async throws -> String {
        let challenge = try Data(base64URLString: options.challenge)
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
            relyingPartyIdentifier: options.relyingPartyID
        )
        let request = provider.createCredentialAssertionRequest(challenge: challenge)
        if let allowedCredentials = options.allowedCredentials, !allowedCredentials.isEmpty {
            request.allowedCredentials = try allowedCredentials.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(
                    credentialID: try Data(base64URLString: $0.id)
                )
            }
        }
        switch options.userVerification {
        case "required":
            request.userVerificationPreference = .required
        case "discouraged":
            request.userVerificationPreference = .discouraged
        default:
            request.userVerificationPreference = .preferred
        }

        return try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<String, Error>) in
            assertionContinuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            authorizationController = controller
            controller.performRequests()
        }
    }

    func presentationAnchor(
        for controller: ASAuthorizationController
    ) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? UIWindow(frame: .zero)
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let assertion = authorization.credential
            as? ASAuthorizationPlatformPublicKeyCredentialAssertion else {
            finish(
                with: .failure(
                    NativePasskeySignInError.invalidCredential
                )
            )
            return
        }
        do {
            finish(with: .success(try assertionJSON(from: assertion)))
        } catch {
            finish(with: .failure(error))
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        finish(with: .failure(error))
    }

    private func assertionJSON(
        from assertion: ASAuthorizationPlatformPublicKeyCredentialAssertion
    ) throws -> String {
        let userHandle: Any
        if assertion.userID.isEmpty {
            userHandle = NSNull()
        } else {
            userHandle = assertion.userID.base64URLString
        }
        let credential: [String: Any] = [
            "id": assertion.credentialID.base64URLString,
            "rawId": assertion.credentialID.base64URLString,
            "type": "public-key",
            "response": [
                "clientDataJSON": assertion.rawClientDataJSON.base64URLString,
                "authenticatorData": assertion.rawAuthenticatorData.base64URLString,
                "signature": assertion.signature.base64URLString,
                "userHandle": userHandle
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: credential)
        guard let json = String(data: data, encoding: .utf8) else {
            throw NativePasskeySignInError.invalidCredential
        }
        return json
    }

    private func finish(with result: Result<String, Error>) {
        guard let continuation = assertionContinuation else { return }
        assertionContinuation = nil
        authorizationController = nil
        continuation.resume(with: result)
    }
}

private enum NativePasskeySignInError: LocalizedError {
    case invalidCredential

    var errorDescription: String? {
        "Passkey sign-in returned an invalid credential."
    }
}

private extension Data {
    init(base64URLString: String) throws {
        var base64 = base64URLString
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder != 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64), !data.isEmpty else {
            throw NativePasskeySignInError.invalidCredential
        }
        self = data
    }

    var base64URLString: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
