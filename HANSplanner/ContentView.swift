import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var authStore: AuthStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("biometricUnlockEnabled") private var biometricUnlockEnabled = false
    @AppStorage("defaultCalendarPeriod") private var defaultCalendarPeriod =
        PlannerCalendarPeriod.week.rawValue
    @AppStorage("defaultCalendarStartMinutes") private var defaultCalendarStartMinutes = 8 * 60
    @AppStorage("hiddenCalendarResourceIDs") private var hiddenCalendarResourceIDsRaw = ""
    @AppStorage("showDeletedCalendarEvents") private var showDeletedCalendarEvents = false
    @State private var biometricUnlocked = false
    @State private var hasRequestedBiometricThisForeground = false
    @State private var isAuthenticatingBiometric = false
    @State private var biometricUnlockError: String?

    init() {
        let resetSession = ProcessInfo.processInfo.arguments.contains("--uitesting-reset-session")
        _authStore = StateObject(wrappedValue: AuthStore(resetSession: resetSession))
    }

    var body: some View {
        Group {
            if let session = authStore.session {
                if biometricUnlockEnabled && !biometricUnlocked {
                    BiometricLockView(
                        error: biometricUnlockError,
                        isAuthenticating: isAuthenticatingBiometric,
                        onUnlock: requestBiometricUnlock,
                        onSignOut: signOutFromBiometricLock
                    )
                } else {
                    TabView {
                        PlannerCalendarView(
                            session: session,
                            defaultPeriod: PlannerCalendarPeriod(rawValue: defaultCalendarPeriod) ?? .week,
                            defaultStartMinutes: defaultCalendarStartMinutes,
                            hiddenResourceIDs: hiddenCalendarResourceIDs,
                            showDeletedEvents: showDeletedCalendarEvents
                        )
                        .tabItem {
                            Label("Calendar", systemImage: "calendar")
                        }

                        ProjectsView(session: session) {
                            try authStore.signOut()
                        }
                        .tabItem {
                            Label("Projects", systemImage: "folder")
                        }

                        RelationsView(session: session)
                            .tabItem {
                                Label("Relations", systemImage: "person.2")
                            }

                        AppSettingsView(
                            session: session,
                            appearanceMode: $appearanceMode,
                            defaultCalendarPeriod: $defaultCalendarPeriod,
                            defaultCalendarStartMinutes: $defaultCalendarStartMinutes,
                            hiddenResourceIDsRaw: $hiddenCalendarResourceIDsRaw,
                            showDeletedEvents: $showDeletedCalendarEvents
                        )
                        .tabItem {
                            Label("Settings", systemImage: "gearshape")
                        }

                        AccountView(session: session) {
                            try authStore.signOut()
                        }
                        .tabItem {
                            Label("Account", systemImage: "person.crop.circle")
                        }
                    }
                }
            } else {
                LoginView(startupError: authStore.loadError) { session in
                    try authStore.save(session)
                    biometricUnlocked = true
                }
            }
        }
        .tint(PlannerPalette.primary)
        .preferredColorScheme(preferredColorScheme)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background && biometricUnlockEnabled {
                biometricUnlocked = false
                hasRequestedBiometricThisForeground = false
                biometricUnlockError = nil
            } else if phase == .active {
                requestAutomaticBiometricUnlock()
            }
        }
        .onChange(of: biometricUnlockEnabled) { _, _ in
            biometricUnlocked = true
            hasRequestedBiometricThisForeground = false
            biometricUnlockError = nil
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return nil
        }
    }

    private var hiddenCalendarResourceIDs: Set<Int> {
        Set(
            hiddenCalendarResourceIDsRaw
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        )
    }

    private func requestAutomaticBiometricUnlock() {
        guard authStore.session != nil,
              biometricUnlockEnabled,
              !biometricUnlocked,
              !hasRequestedBiometricThisForeground,
              !isAuthenticatingBiometric else {
            return
        }
        hasRequestedBiometricThisForeground = true
        Task { await authenticateForBiometricUnlock() }
    }

    private func requestBiometricUnlock() {
        guard !isAuthenticatingBiometric else { return }
        hasRequestedBiometricThisForeground = true
        Task { await authenticateForBiometricUnlock() }
    }

    @MainActor
    private func authenticateForBiometricUnlock() async {
        guard !isAuthenticatingBiometric else { return }
        isAuthenticatingBiometric = true
        biometricUnlockError = nil
        defer { isAuthenticatingBiometric = false }
        do {
            try await BiometricAuthenticator.authenticate(reason: "Unlock HANSplanner.")
            biometricUnlocked = true
            biometricUnlockError = nil
        } catch {
            biometricUnlockError = error.localizedDescription
        }
    }

    private func signOutFromBiometricLock() {
        do {
            try authStore.signOut()
            biometricUnlockEnabled = false
            biometricUnlocked = true
            biometricUnlockError = nil
        } catch {
            biometricUnlockError = error.localizedDescription
        }
    }
}

private struct LoginView: View {
    let startupError: String?
    let onLogin: (PlannerSession) throws -> Void

    @Environment(\.colorScheme) private var colorScheme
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
                        if let startupError {
                            Text("Could not restore your saved sign-in: \(startupError)")
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Image("HANSplannerLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 88, height: 88)
                            .accessibilityLabel("HANSplanner logo")
                        Text("HANSplanner")
                            .font(.largeTitle.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        PlannerOutlinedTextField(
                            title: "Email",
                            text: $email,
                            keyboardType: .emailAddress,
                            capitalization: .never,
                            autocorrectionDisabled: true,
                            contentType: .username,
                            accessibilityIdentifier: "login.email"
                        )
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .padding(.horizontal, 12)
                            .frame(height: 56)
                            .background(
                                PlannerPalette.surface(for: colorScheme),
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                            }
                            .accessibilityIdentifier("login.password")
                        if needsTwoFactor {
                            PlannerOutlinedTextField(
                                title: "Verification code",
                                text: $verificationCode,
                                keyboardType: .numberPad,
                                capitalization: .never,
                                contentType: .oneTimeCode,
                                accessibilityIdentifier: "login.verificationCode"
                            )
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
                .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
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
                try onLogin(session)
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
    let onSignOut: () throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedCompanyID: Int?
    @State private var search = ""
    @State private var projects: [PlannerProject] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isCreatingProject = false
    @State private var refreshID = 0
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false
    private let api = PlannerAPI()

    init(session: PlannerSession, onSignOut: @escaping () throws -> Void) {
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
                .background(
                    PlannerPalette.surface(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                }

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
                                NavigationLink(value: project.id) {
                                    ProjectCard(project: project)
                                }
                                .buttonStyle(.plain)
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
                        HStack(spacing: 6) {
                            PlannerCompanyLogo(company: selectedCompany)
                            Text(selectedCompany.shortName.isEmpty ? selectedCompany.name : selectedCompany.shortName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreatingProject = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Create project")
                    .disabled(selectedCompanyID == nil)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") {
                        do {
                            try onSignOut()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            }
            .navigationDestination(for: Int.self) { projectID in
                ProjectDetailsView(
                    api: api,
                    session: session,
                    companyID: selectedCompanyID,
                    projectID: projectID,
                    onMutation: { refreshID += 1 }
                )
            }
            .sheet(isPresented: $isCreatingProject) {
                NavigationStack {
                    ProjectEditorView(
                        api: api,
                        session: session,
                        companyID: selectedCompanyID,
                        project: nil,
                        onSaved: { _ in refreshID += 1 },
                        onConflict: { message in
                            conflictMessage = message
                            showConflictAlert = true
                        }
                    )
                }
            }
            .alert("Project changed", isPresented: $showConflictAlert) {
                Button("OK") {
                    Task { await loadProjects() }
                }
            } message: {
                Text(conflictMessage)
            }
            .background(PlannerPalette.background(for: colorScheme))
            .task(id: "\(selectedCompanyID ?? 0):\(search):\(refreshID)") {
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
            HStack(spacing: 6) {
                PlannerCompanyLogo(company: selectedCompany)
                Text(selectedCompany?.name ?? "Select company")
            }
            .accessibilityLabel(selectedCompany?.name ?? "Select company")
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

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    private var statusColor: Color {
        project.isConfirmed ? PlannerPalette.confirmedFill : PlannerPalette.unconfirmedFill
    }

    private var statusTextColor: Color {
        project.isConfirmed ? PlannerPalette.confirmedText : PlannerPalette.unconfirmedText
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
                    .background(statusColor, in: Capsule())
                    .foregroundStyle(statusTextColor)
            }
            Text(project.product.map { "Project #\(project.projectNumber) · \($0)" } ?? "Project #\(project.projectNumber)")
                .font(.body)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                Text(project.accountName ?? "No account")
                    .lineLimit(1)
                Spacer()
                if let created = PlannerDateFormatting.displayDate(project.created, locale: locale) {
                    Text(created)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }
}
