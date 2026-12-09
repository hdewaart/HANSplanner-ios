import SwiftUI

struct BiometricLockView: View {
    let error: String?
    let isAuthenticating: Bool
    let onUnlock: () -> Void
    let onSignOut: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 40))
                .foregroundStyle(PlannerPalette.primary)
                .accessibilityHidden(true)

            Text("HANSplanner is locked")
                .font(.title2.weight(.semibold))

            Text("Use Face ID or Touch ID to continue.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let error {
                Text(LocalizedStringKey(error))
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button(action: onUnlock) {
                if isAuthenticating {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Label("Unlock with biometrics", systemImage: "lock.open.fill")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isAuthenticating)
            .accessibilityIdentifier("account.biometric.unlock")

            Button("Sign out and disable biometric unlock", role: .destructive, action: onSignOut)
                .disabled(isAuthenticating)
                .accessibilityIdentifier("account.biometric.signOut")
        }
        .padding(24)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }
}
