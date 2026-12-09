import SwiftUI

struct AccountRegistrationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var passwordConfirmation = ""
    @State private var validationError: String?
    @State private var requestError: String?
    @State private var successMessage: String?
    @State private var isSubmitting = false

    private let api = PlannerAPI()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let successMessage {
                    Label("Check your email", systemImage: "envelope.badge")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(PlannerPalette.primary)
                    Text(successMessage)
                        .font(.body)
                        .foregroundStyle(.secondary)
                    Text("Verify your email address before signing in.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Back to sign in") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("registration.backToSignIn")
                } else {
                    Text("Create your HANSplanner account.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    PlannerOutlinedTextField(
                        title: "Name",
                        text: $name,
                        contentType: .name,
                        accessibilityIdentifier: "registration.name"
                    )
                    PlannerOutlinedTextField(
                        title: "Email",
                        text: $email,
                        keyboardType: .emailAddress,
                        capitalization: .never,
                        autocorrectionDisabled: true,
                        contentType: .emailAddress,
                        accessibilityIdentifier: "registration.email"
                    )
                    SecureField("Password", text: $password)
                        .textContentType(.newPassword)
                        .registrationPasswordStyle(colorScheme: colorScheme)
                        .accessibilityIdentifier("registration.password")
                    SecureField("Confirm password", text: $passwordConfirmation)
                        .textContentType(.newPassword)
                        .registrationPasswordStyle(colorScheme: colorScheme)
                        .accessibilityIdentifier("registration.passwordConfirmation")

                    Text("Use at least 8 characters. We’ll email you a verification link.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    if let validationError {
                        Text(LocalizedStringKey(validationError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let requestError {
                        Text(LocalizedStringKey(requestError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button(action: submit) {
                        if isSubmitting {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else {
                            Text("Create account")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSubmitting)
                    .accessibilityIdentifier("registration.submit")
                }
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .navigationTitle("Create account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") {
                    dismiss()
                }
                .disabled(isSubmitting)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
        .onChange(of: name) { _, _ in clearErrors() }
        .onChange(of: email) { _, _ in clearErrors() }
        .onChange(of: password) { _, _ in clearErrors() }
        .onChange(of: passwordConfirmation) { _, _ in clearErrors() }
    }

    private func submit() {
        guard !isSubmitting else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            validationError = "Enter your name."
            return
        }
        guard !trimmedEmail.isEmpty else {
            validationError = "Enter your email address."
            return
        }
        guard password.count >= 8 else {
            validationError = "Password must be at least 8 characters."
            return
        }
        guard password == passwordConfirmation else {
            validationError = "Passwords do not match."
            return
        }

        validationError = nil
        requestError = nil
        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                successMessage = try await api.registerAccount(
                    name: trimmedName,
                    email: trimmedEmail,
                    password: password,
                    passwordConfirmation: passwordConfirmation
                )
            } catch {
                requestError = error.localizedDescription
            }
        }
    }

    private func clearErrors() {
        validationError = nil
        requestError = nil
    }
}

private extension View {
    func registrationPasswordStyle(colorScheme: ColorScheme) -> some View {
        padding(.horizontal, 12)
            .frame(height: 56)
            .background(
                PlannerPalette.surface(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
    }
}
