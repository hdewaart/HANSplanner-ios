import LocalAuthentication

@MainActor
enum BiometricAuthenticator {
    static func availabilityError() -> String? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return error?.localizedDescription
                ?? "Biometric authentication is unavailable on this device."
        }
        return nil
    }

    static func authenticate(reason: String) async throws {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw BiometricAuthenticationError.unavailable(
                error?.localizedDescription
                    ?? "Biometric authentication is unavailable on this device."
            )
        }
        guard try await context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: reason
        ) else {
            throw BiometricAuthenticationError.notAuthenticated
        }
    }
}

private enum BiometricAuthenticationError: LocalizedError {
    case unavailable(String)
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case let .unavailable(message):
            return message
        case .notAuthenticated:
            return "Biometric authentication was not completed."
        }
    }
}
