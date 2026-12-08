import SwiftUI

struct AccountView: View {
    let session: PlannerSession
    let onSignOut: () throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("biometricUnlockEnabled") private var biometricUnlockEnabled = false
    @State private var isConfirmingSignOut = false
    @State private var signOutError: String?
    @State private var biometricSettingsError: String?
    @State private var isUpdatingBiometricSetting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Session") {
                    Label("Signed in", systemImage: "checkmark.shield")
                    Text("Your session is stored securely on this device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !session.companies.isEmpty {
                    Section("Companies") {
                        ForEach(session.companies) { company in
                            companyRow(company)
                        }
                    }
                } else if let activeCompany = session.activeCompany {
                    Section("Active company") {
                        companyRow(activeCompany)
                    }
                }

                Section("Biometric unlock") {
                    Toggle(
                        "Require biometrics to open",
                        isOn: Binding(
                            get: { biometricUnlockEnabled },
                            set: { updateBiometricUnlock($0) }
                        )
                    )
                    .disabled(isUpdatingBiometricSetting)
                    Text("Use Face ID or Touch ID when returning to HANSplanner.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let biometricSettingsError {
                        Text(biometricSettingsError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button(
                        "Sign out",
                        systemImage: "rectangle.portrait.and.arrow.right",
                        role: .destructive
                    ) {
                        isConfirmingSignOut = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PlannerPalette.background(for: colorScheme))
            .navigationTitle("Account")
            .confirmationDialog(
                "Sign out of HANSplanner?",
                isPresented: $isConfirmingSignOut,
                titleVisibility: .visible
            ) {
                Button("Sign out", role: .destructive) {
                    do {
                        try onSignOut()
                    } catch {
                        signOutError = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert(
                "Couldn’t sign out",
                isPresented: Binding(
                    get: { signOutError != nil },
                    set: { if !$0 { signOutError = nil } }
                )
            ) {
                Button("OK", role: .cancel) {
                    signOutError = nil
                }
            } message: {
                Text(signOutError ?? "")
            }
        }
    }

    private func companyRow(_ company: PlannerCompany) -> some View {
        HStack(spacing: 10) {
            PlannerCompanyLogo(company: company)
            Text(company.name)
                .foregroundStyle(.primary)
            if company.id == session.activeCompany?.id {
                Spacer()
                Text("Active")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @MainActor
    private func updateBiometricUnlock(_ enabled: Bool) {
        guard !isUpdatingBiometricSetting else { return }
        isUpdatingBiometricSetting = true
        biometricSettingsError = nil
        Task {
            defer { isUpdatingBiometricSetting = false }
            if let error = BiometricAuthenticator.availabilityError() {
                if enabled {
                    biometricSettingsError = error
                } else {
                    biometricUnlockEnabled = false
                }
                return
            }

            do {
                try await BiometricAuthenticator.authenticate(
                    reason: enabled
                        ? "Enable biometric unlock for HANSplanner."
                        : "Disable biometric unlock for HANSplanner."
                )
                biometricUnlockEnabled = enabled
            } catch {
                biometricSettingsError = error.localizedDescription
            }
        }
    }
}
