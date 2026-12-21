import SwiftUI

struct AccountView: View {
    let session: PlannerSession
    var onSelectTab: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    let onSignOut: () throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @AppStorage("biometricUnlockEnabled") private var biometricUnlockEnabled = false
    @State private var isConfirmingSignOut = false
    @State private var signOutError: String?
    @State private var biometricSettingsError: String?
    @State private var isUpdatingBiometricSetting = false
    @State private var emailVerified: Bool?
    @State private var accountUser: PlannerUser?
    @State private var isLoadingAccountProfile = false
    @State private var accountProfileError: String?
    @State private var isCheckingEmailVerification = false
    @State private var isSendingVerification = false
    @State private var verificationMessage: LocalizedStringKey?
    @State private var verificationError: String?

    var body: some View {
        NavigationStack {
            Form {
                if let user = accountUser {
                    Section("Profile") {
                        LabeledContent("Name", value: user.name)
                        LabeledContent("Email", value: user.email)
                        LabeledContent("Email verification") {
                            Text((emailVerified ?? user.emailVerified) ? "Verified" : "Not verified")
                        }
                        if !(emailVerified ?? user.emailVerified) {
                            Button(action: checkEmailVerification) {
                                if isCheckingEmailVerification {
                                    ProgressView()
                                } else {
                                    Text("Check verification status")
                                }
                            }
                            .disabled(isSendingVerification || isCheckingEmailVerification)
                            Button(action: resendVerificationEmail) {
                                if isSendingVerification {
                                    ProgressView()
                                } else {
                                    Text("Resend verification email")
                                }
                            }
                            .disabled(isSendingVerification || isCheckingEmailVerification)
                        }
                        if let verificationMessage {
                            Text(verificationMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        if let verificationError {
                            Text(LocalizedStringKey(verificationError))
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                } else if isLoadingAccountProfile {
                    Section("Profile") {
                        ProgressView("Loading account details")
                    }
                } else if let accountProfileError {
                    Section("Profile") {
                        Text(LocalizedStringKey(accountProfileError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Retry") {
                            Task { await loadAccountProfile() }
                        }
                        .disabled(isLoadingAccountProfile)
                    }
                }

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
                        Text(LocalizedStringKey(biometricSettingsError))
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
            .safeAreaInset(edge: .top, spacing: 0) {
                PlannerAppHeader(
                    title: Text("Account"),
                    company: session.activeCompany ?? session.companies.first,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab,
                    onBack: onBack
                ) {
                    EmptyView()
                }
            }
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .task(id: session.token) {
                accountUser = session.user
                emailVerified = session.user?.emailVerified
                guard session.user == nil else { return }
                await loadAccountProfile()
            }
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
                Text(LocalizedStringKey(signOutError ?? ""))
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

    private func checkEmailVerification() {
        guard !isCheckingEmailVerification && !isSendingVerification else { return }
        isCheckingEmailVerification = true
        verificationMessage = nil
        verificationError = nil
        Task {
            defer { isCheckingEmailVerification = false }
            do {
                let user = try await PlannerAPI().getCurrentUser(for: session)
                accountUser = user
                emailVerified = user.emailVerified
                verificationMessage = user.emailVerified
                    ? "Your email address is verified."
                    : "Your email address is not verified yet."
            } catch {
                verificationError = error.localizedDescription
            }
        }
    }

    @MainActor
    private func loadAccountProfile() async {
        guard !isLoadingAccountProfile else { return }
        accountProfileError = nil
        isLoadingAccountProfile = true
        defer { isLoadingAccountProfile = false }
        do {
            let user = try await PlannerAPI().getCurrentUser(for: session)
            accountUser = user
            emailVerified = user.emailVerified
        } catch {
            accountProfileError = error.localizedDescription
        }
    }

    private func resendVerificationEmail() {
        guard !isSendingVerification && !isCheckingEmailVerification else { return }
        isSendingVerification = true
        verificationMessage = nil
        verificationError = nil
        Task {
            defer { isSendingVerification = false }
            do {
                let status = try await PlannerAPI().resendVerificationEmail(for: session)
                if status == "already_verified" {
                    emailVerified = true
                    verificationMessage = "Your email address is already verified."
                } else {
                    if let email = accountUser?.email {
                        verificationMessage = "A verification link has been sent to \(email)."
                    } else {
                        verificationMessage = "A verification link has been sent."
                    }
                }
            } catch {
                verificationError = error.localizedDescription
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
                    reason: String(
                        localized: enabled
                            ? "Enable biometric unlock for HANSplanner."
                            : "Disable biometric unlock for HANSplanner.",
                        locale: locale
                    )
                )
                biometricUnlockEnabled = enabled
            } catch {
                biometricSettingsError = error.localizedDescription
            }
        }
    }
}
