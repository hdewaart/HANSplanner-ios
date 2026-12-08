import SwiftUI
import UIKit

private enum AppPalette {
    static let primary = Color(red: 0.145, green: 0.388, blue: 0.922)
    static let lightBackground = Color(red: 0.953, green: 0.957, blue: 0.965)
    static let darkBackground = Color(red: 0.067, green: 0.094, blue: 0.153)
    static let confirmed = Color(red: 0.004, green: 0.400, blue: 0.188)
    static let unconfirmed = Color(red: 0.537, green: 0.294, blue: 0)
}

struct ContentView: View {
    @State private var plannerSession: PlannerSession?

    var body: some View {
        Group {
            if let plannerSession {
                ProjectsView(session: plannerSession) {
                    self.plannerSession = nil
                }
            } else {
                LoginView { plannerSession = $0 }
            }
        }
        .tint(AppPalette.primary)
    }
}

private struct LoginView: View {
    let onLogin: (PlannerSession) -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var verificationCode = ""
    @State private var needsTwoFactor = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let api = PlannerAPI()

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 16) {
                        Image(systemName: "calendar")
                            .font(.system(size: 42, weight: .medium))
                            .foregroundStyle(AppPalette.primary)
                        Text("HANSplanner")
                            .font(.largeTitle.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("login.email")
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("login.password")
                        if needsTwoFactor {
                            TextField("Verification code", text: $verificationCode)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("login.verificationCode")
                        }
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button(action: signIn) {
                            if isLoading {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text("Sign in").frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoading || email.isEmpty || password.isEmpty)
                        .accessibilityIdentifier("login.signIn")
                    }
                    .padding(24)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .background {
                    Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func signIn() {
        Task {
            isLoading = true
            errorMessage = nil
            defer { isLoading = false }
            do {
                let session = try await api.login(
                    email: email,
                    password: password,
                    code: verificationCode.isEmpty ? nil : verificationCode
                )
                onLogin(session)
            } catch let error as PlannerAPIError {
                if case .twoFactorRequired = error {
                    needsTwoFactor = true
                }
                errorMessage = error.localizedDescription
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct ProjectsView: View {
    let session: PlannerSession
    let onSignOut: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedCompanyID: Int?
    @State private var search = ""
    @State private var projects: [PlannerProject] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let api = PlannerAPI()

    init(session: PlannerSession, onSignOut: @escaping () -> Void) {
        self.session = session
        self.onSignOut = onSignOut
        _selectedCompanyID = State(
            initialValue: session.activeCompany?.id ?? session.companies.first?.id
        )
    }

    private var selectedCompany: PlannerCompany? {
        session.companies.first { $0.id == selectedCompanyID }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search projects", text: $search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("projects.search")
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(12)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))

                if session.companies.count > 1 {
                    companyPicker
                }

                if isLoading && projects.isEmpty {
                    ProgressView("Loading projects…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, projects.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load projects", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try again") {
                            Task { await loadProjects() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxHeight: .infinity)
                } else if projects.isEmpty && !isLoading {
                    ContentUnavailableView.search(text: search)
                        .frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(projects) { project in
                                ProjectCard(project: project)
                            }
                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .refreshable { await loadProjects() }
                }
            }
            .padding(.horizontal, 16)
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let selectedCompany {
                        Text(selectedCompany.shortName.isEmpty ? selectedCompany.name : selectedCompany.shortName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", action: onSignOut)
                }
            }
            .background(
                colorScheme == .dark ? AppPalette.darkBackground : AppPalette.lightBackground
            )
            .task(id: "\(selectedCompanyID ?? 0):\(search)") {
                if !search.isEmpty {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                guard !Task.isCancelled else { return }
                await loadProjects()
            }
        }
    }

    private var companyPicker: some View {
        Menu {
            ForEach(session.companies) { company in
                Button {
                    selectedCompanyID = company.id
                } label: {
                    if selectedCompanyID == company.id {
                        Label(company.name, systemImage: "checkmark")
                    } else {
                        Text(company.name)
                    }
                }
            }
        } label: {
            Label(selectedCompany?.name ?? "Select company", systemImage: "building.2")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @MainActor
    private func loadProjects() async {
        guard let selectedCompanyID else {
            projects = []
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await api.getProjects(
                session: session,
                companyID: selectedCompanyID,
                search: search
            )
            projects = page.data
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ProjectCard: View {
    let project: PlannerProject

    private var statusColor: Color {
        project.isConfirmed ? AppPalette.confirmed : AppPalette.unconfirmed
    }

    private var statusLabel: String {
        project.isConfirmed ? "Confirmed" : "Unconfirmed"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Text(project.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(statusLabel)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(statusColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(statusColor)
            }
            Text(project.product.map { "Project #\(project.projectNumber) · \($0)" } ?? "Project #\(project.projectNumber)")
                .font(.body)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                Text(project.accountName ?? "No account")
                    .lineLimit(1)
                Spacer()
                if let created = project.created {
                    Text(created)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }
}
