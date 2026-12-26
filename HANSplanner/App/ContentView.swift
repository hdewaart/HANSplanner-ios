import Foundation
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var authStore: AuthStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("applicationLanguage") private var applicationLanguage =
        PlannerApplicationLanguage.followDevice.rawValue
    @AppStorage("rememberSession") private var rememberSession = true
    @AppStorage("biometricUnlockEnabled") private var biometricUnlockEnabled = false
    @AppStorage("defaultCalendarPeriod") private var defaultCalendarPeriod =
        PlannerCalendarPeriod.day.rawValue
    @AppStorage("defaultCalendarStartMinutes") private var defaultCalendarStartMinutes = 8 * 60
    @AppStorage("calendarWorkdayStartMinutes") private var calendarWorkdayStartMinutes = -1
    @AppStorage("calendarWorkdayEndMinutes") private var calendarWorkdayEndMinutes = -1
    @AppStorage("hiddenCalendarResourceIDs") private var hiddenCalendarResourceIDsRaw = ""
    @AppStorage("showDeletedCalendarEvents") private var showDeletedCalendarEvents = false
    @AppStorage("fileLibrarySort") private var fileLibrarySort = "newest"
    @AppStorage("fileLibraryTableSortBy") private var fileLibraryTableSortBy = "none"
    @AppStorage("fileLibrarySortDirection") private var fileLibrarySortDirection = "asc"
    @AppStorage("fileLibraryFoldersOrder") private var fileLibraryFoldersOrder = "separate"
    @State private var biometricUnlocked = false
    @State private var hasRequestedBiometricThisForeground = false
    @State private var isAuthenticatingBiometric = false
    @State private var biometricUnlockError: String?
    @State private var selectedTab = "calendar"
    @State private var fileLibraryTabActivationID = 0
    @State private var previousTab = "calendar"
    @State private var moreDestination: String?
    @State private var moreReturnTab = "more"

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let resetSession = arguments.contains("--uitesting-reset-session")
        let ignoreStoredSession = arguments.contains("--uitesting-show-login")
        _authStore = StateObject(
            wrappedValue: AuthStore(
                resetSession: resetSession,
                ignoreStoredSession: ignoreStoredSession
            )
        )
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
                    TabView(selection: tabSelection) {
                        PlannerCalendarView(
                            session: session,
                            defaultPeriod: PlannerCalendarPeriod(rawValue: defaultCalendarPeriod) ?? .day,
                            defaultStartMinutes: defaultCalendarStartMinutes,
                            calendarWorkdayStartMinutes: validWorkdayMinutes(
                                calendarWorkdayStartMinutes
                            ),
                            calendarWorkdayEndMinutes: validWorkdayMinutes(
                                calendarWorkdayEndMinutes
                            ),
                            hiddenResourceIDs: hiddenCalendarResourceIDs,
                            showDeletedEvents: showDeletedCalendarEvents,
                            onSelectTab: selectTab,
                            isVisible: selectedTab == "calendar"
                        )
                        .tabItem {
                            Label("Calendar", systemImage: "calendar")
                                .accessibilityIdentifier("tab.calendar")
                        }
                        .tag("calendar")

                        FileLibraryView(
                            session: session,
                            isVisible: selectedTab == "files",
                            tabActivationID: fileLibraryTabActivationID,
                            sortOverride: fileLibrarySort,
                            sortByOverride: fileLibraryTableSortBy,
                            sortDirectionOverride: fileLibrarySortDirection,
                            foldersOrderOverride: fileLibraryFoldersOrder,
                            onSelectTab: selectTab
                        )
                        .tabItem {
                            Label("File Library", systemImage: "doc.text")
                                .accessibilityIdentifier("tab.files")
                        }
                        .tag("files")

                        ProjectsView(
                            session: session,
                            isVisible: selectedTab == "projects",
                            onSelectTab: selectTab
                        )
                        .tabItem {
                            Label("Projects", systemImage: "folder")
                                .accessibilityIdentifier("tab.projects")
                        }
                        .tag("projects")

                        RelationsView(
                            session: session,
                            onSelectTab: selectTab
                        )
                            .tabItem {
                                Label("Relations", systemImage: "person.2")
                                .accessibilityIdentifier("tab.relations")
                            }
                            .tag("relations")

                        moreTab(session: session)
                        .tabItem {
                            Label("More", systemImage: "ellipsis")
                            .accessibilityIdentifier("tab.more")
                        }
                        .tag("more")
                    }
                }
            } else {
                LoginView(
                    startupError: authStore.loadError,
                    rememberSession: $rememberSession
                ) { session in
                    try authStore.save(session, rememberSession: rememberSession)
                    selectedTab = "calendar"
                    biometricUnlocked = true
                }
            }
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            previousTab = oldValue
            if newValue == "files" {
                fileLibraryTabActivationID += 1
            }
        }
        .environment(\.locale, PlannerApplicationLanguage.locale(forPreference: applicationLanguage))
        .environment(
            \.plannerCompanyMenu,
            PlannerCompanyMenuContext(
                companies: authStore.session?.companies ?? [],
                activeCompanyID: authStore.session?.activeCompany?.id,
                onSelect: { authStore.selectCompany($0) }
            )
        )
        .tint(PlannerPalette.primary)
        .preferredColorScheme(preferredColorScheme)
        .onAppear(perform: normalizeFileLibrarySettings)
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

    private var tabSelection: Binding<String> {
        Binding(
            get: { selectedTab },
            set: { destination in
                if destination == "files" && selectedTab == "files" {
                    fileLibraryTabActivationID += 1
                }
                selectedTab = destination
            }
        )
    }

    private func normalizeFileLibrarySettings() {
        if !["newest", "oldest", "recently_updated", "id", "id_descending"]
            .contains(fileLibrarySort) {
            fileLibrarySort = "newest"
        }
        if ![
            "none", "file", "category", "resolution", "status", "publication_status",
            "versions", "comments", "uploaded_by", "uploaded_at", "size"
        ].contains(fileLibraryTableSortBy) {
            fileLibraryTableSortBy = "none"
        }
        if !["asc", "desc"].contains(fileLibrarySortDirection) {
            fileLibrarySortDirection = "asc"
        }
        if !["separate", "together"].contains(fileLibraryFoldersOrder) {
            fileLibraryFoldersOrder = "separate"
        }
    }

    @ViewBuilder
    private func moreTab(session: PlannerSession) -> some View {
        if moreDestination == "settings" {
            AppSettingsView(
                session: session,
                onSelectTab: selectTab,
                onBack: returnFromMoreDestination,
                appearanceMode: $appearanceMode,
                applicationLanguage: $applicationLanguage,
                defaultCalendarPeriod: $defaultCalendarPeriod,
                defaultCalendarStartMinutes: $defaultCalendarStartMinutes,
                calendarWorkdayStartMinutes: workdayStartMinutesSetting,
                calendarWorkdayEndMinutes: workdayEndMinutesSetting,
                hiddenResourceIDsRaw: $hiddenCalendarResourceIDsRaw,
                showDeletedEvents: $showDeletedCalendarEvents,
                fileLibrarySort: $fileLibrarySort,
                fileLibraryTableSortBy: $fileLibraryTableSortBy,
                fileLibrarySortDirection: $fileLibrarySortDirection,
                fileLibraryFoldersOrder: $fileLibraryFoldersOrder
            )
        } else if moreDestination == "account" {
            AccountView(
                session: session,
                onSelectTab: selectTab,
                onBack: returnFromMoreDestination
            ) {
                try signOutFromAccount()
            }
        } else {
            MoreHomeView(
                session: session,
                onSelectTab: selectTab
            )
        }
    }

    private func selectTab(_ destination: String) {
        switch destination {
        case "settings", "account":
            moreReturnTab = selectedTab
            moreDestination = destination
            selectedTab = "more"
        default:
            selectedTab = destination
        }
    }

    private func returnFromMoreDestination() {
        let returnTab = moreReturnTab
        moreDestination = nil
        if returnTab != "more" {
            selectedTab = returnTab
        }
    }

    private var workdayStartMinutesSetting: Binding<Int?> {
        Binding(
            get: { validWorkdayMinutes(calendarWorkdayStartMinutes) },
            set: { calendarWorkdayStartMinutes = $0 ?? -1 }
        )
    }

    private var workdayEndMinutesSetting: Binding<Int?> {
        Binding(
            get: { validWorkdayMinutes(calendarWorkdayEndMinutes) },
            set: { calendarWorkdayEndMinutes = $0 ?? -1 }
        )
    }

    private func validWorkdayMinutes(_ minutes: Int) -> Int? {
        (0..<24 * 60).contains(minutes) ? minutes : nil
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
            try await BiometricAuthenticator.authenticate(
                reason: String(
                    localized: "Unlock HANSplanner.",
                    locale: PlannerApplicationLanguage.locale(forPreference: applicationLanguage)
                )
            )
            biometricUnlocked = true
            biometricUnlockError = nil
        } catch {
            biometricUnlockError = error.localizedDescription
        }
    }

    private func signOutFromBiometricLock() {
        do {
            try authStore.signOut()
            selectedTab = "calendar"
            biometricUnlockEnabled = false
            biometricUnlocked = true
            biometricUnlockError = nil
        } catch {
            biometricUnlockError = error.localizedDescription
        }
    }

    private func signOutFromAccount() throws {
        try authStore.signOut()
        selectedTab = "calendar"
    }
}

private struct LoginView: View {
    let startupError: String?
    @Binding var rememberSession: Bool
    let onLogin: (PlannerSession) throws -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var email = ""
    @State private var password = ""
    @State private var verificationCode = ""
    @State private var useRecoveryCode = false
    @State private var needsTwoFactor = false
    @State private var isLoading = false
    @State private var isRegistering = false
    @State private var errorMessage: String?
    @State private var pendingSocialLogin: PendingSocialLogin?
    @State private var pendingPasskeyLoginTicket: String?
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
                            .frame(width: 112, height: 112)
                            .accessibilityLabel("HANSplanner logo")
                        Text("HANSplanner")
                            .font(.largeTitle.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if !needsTwoFactor {
                            socialSignInButtons
                        }
                        PlannerOutlinedTextField(
                            title: "Email",
                            text: $email,
                            keyboardType: .emailAddress,
                            capitalization: .never,
                            autocorrectionDisabled: true,
                            contentType: .username,
                            accessibilityIdentifier: "login.email"
                        )
                        .frame(maxWidth: .infinity)
                        PlannerOutlinedTextField(
                            title: "Password",
                            text: $password,
                            capitalization: .never,
                            autocorrectionDisabled: true,
                            contentType: .password,
                            accessibilityIdentifier: "login.password",
                            isSecure: true
                        )
                        .frame(maxWidth: .infinity)
                        Toggle("Remember me on this device", isOn: $rememberSession)
                            .font(.subheadline)
                            .accessibilityIdentifier("login.rememberSession")
                        if needsTwoFactor {
                            Text("Two-factor authentication")
                                .font(.headline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("login.twoFactorTitle")
                            Picker("Two-factor method", selection: $useRecoveryCode) {
                                Text("Authenticator").tag(false)
                                Text("Recovery code").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("login.twoFactorMethod")
                            PlannerOutlinedTextField(
                                title: useRecoveryCode ? "Recovery code" : "Authentication code",
                                text: $verificationCode,
                                keyboardType: useRecoveryCode ? .default : .numberPad,
                                capitalization: .never,
                                contentType: useRecoveryCode ? nil : .oneTimeCode,
                                accessibilityIdentifier: "login.verificationCode",
                                isSecure: true
                            )
                            .frame(maxWidth: .infinity)
                            .onChange(of: useRecoveryCode) { _, _ in
                                verificationCode = ""
                            }
                        }
                        if let errorMessage {
                            Text(LocalizedStringKey(errorMessage))
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("login.error")
                        }
                        Button(action: signIn) {
                            if isLoading {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text(needsTwoFactor ? "Verify" : "Sign in")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLoading || !canSubmit)
                        .accessibilityIdentifier("login.signIn")
                        Button("Create an account") {
                            isRegistering = true
                        }
                        .disabled(isLoading)
                        .accessibilityIdentifier("login.createAccount")
                    }
                    .padding(24)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .accessibilityIdentifier("login.form")
                .scrollBounceBehavior(.basedOnSize)
                .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $isRegistering) {
            NavigationStack {
                AccountRegistrationView()
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var canSubmit: Bool {
        needsTwoFactor
            ? !verificationCode.isEmpty
            : !email.isEmpty && !password.isEmpty
    }

    private var socialSignInButtons: some View {
        VStack(spacing: 10) {
            Button {
                startPasskeySignIn()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .foregroundStyle(.white)
                        .accessibilityHidden(true)
                    Text("Continue with a passkey")
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("login.passkey")
            .disabled(isLoading)

            Button {
                startSocialSignIn(provider: "google")
            } label: {
                HStack(spacing: 8) {
                    Image("GoogleLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                    Text("Continue with Google")
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("login.google")
            .disabled(isLoading)

            Button {
                startSocialSignIn(provider: "microsoft")
            } label: {
                HStack(spacing: 8) {
                    microsoftLogo
                    Text("Continue with Microsoft")
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("login.microsoft")
            .disabled(isLoading)

            HStack(spacing: 12) {
                Rectangle()
                    .fill(PlannerPalette.outline(for: colorScheme))
                    .frame(height: 1)
                Text("or")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Rectangle()
                    .fill(PlannerPalette.outline(for: colorScheme))
                    .frame(height: 1)
            }
            .padding(.vertical, 4)
        }
    }

    private var microsoftLogo: some View {
        HStack(spacing: 2) {
            VStack(spacing: 2) {
                Rectangle()
                    .fill(Color(red: 242.0 / 255, green: 80.0 / 255, blue: 34.0 / 255))
                    .frame(width: 8, height: 8)
                Rectangle()
                    .fill(Color(red: 0, green: 164.0 / 255, blue: 239.0 / 255))
                    .frame(width: 8, height: 8)
            }
            VStack(spacing: 2) {
                Rectangle()
                    .fill(Color(red: 127.0 / 255, green: 186.0 / 255, blue: 0))
                    .frame(width: 8, height: 8)
                Rectangle()
                    .fill(Color(red: 1, green: 185.0 / 255, blue: 0))
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }

    private func startSocialSignIn(provider: String) {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        needsTwoFactor = false
        verificationCode = ""
        useRecoveryCode = false
        pendingSocialLogin = nil
        pendingPasskeyLoginTicket = nil
        let socialSignIn = NativeSocialSignIn()
        Task {
            defer { isLoading = false }
            do {
                let challenge = try await api.createNativeOAuthChallenge(provider: provider)
                let idToken = try await socialSignIn.idToken(
                    for: provider,
                    challenge: challenge
                )
                pendingSocialLogin = PendingSocialLogin(
                    provider: provider,
                    idToken: idToken,
                    nonce: challenge.nonce
                )
                await completeSocialSignIn()
            } catch {
                errorMessage = loginErrorDescription(for: error)
            }
        }
    }

    private func startPasskeySignIn() {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        needsTwoFactor = false
        verificationCode = ""
        useRecoveryCode = false
        pendingSocialLogin = nil
        pendingPasskeyLoginTicket = nil
        let passkeySignIn = NativePasskeySignIn()
        Task {
            defer { isLoading = false }
            do {
                let options = try await api.createNativePasskeyLoginOptions()
                let credentialJSON = try await passkeySignIn.assertion(for: options.options)
                let session = try await api.loginWithPasskey(
                    challengeID: options.challengeID,
                    credentialJSON: credentialJSON
                )
                try onLogin(session)
            } catch let error as PlannerAPIError {
                if case let .passkeyTwoFactorRequired(_, loginTicket) = error {
                    pendingPasskeyLoginTicket = loginTicket
                    needsTwoFactor = true
                    errorMessage = nil
                } else {
                    errorMessage = loginErrorDescription(for: error)
                }
            } catch {
                errorMessage = loginErrorDescription(for: error)
            }
        }
    }

    private func completeSocialSignIn() async {
        guard let pendingSocialLogin else { return }
        do {
            let result = try await api.loginWithSocialIDToken(
                provider: pendingSocialLogin.provider,
                idToken: pendingSocialLogin.idToken,
                nonce: pendingSocialLogin.nonce,
                code: needsTwoFactor && !useRecoveryCode ? verificationCode : nil,
                recoveryCode: needsTwoFactor && useRecoveryCode ? verificationCode : nil
            )
            switch result {
            case let .authenticated(session):
                self.pendingSocialLogin = nil
                needsTwoFactor = false
                try onLogin(session)
            case let .emailConfirmationRequired(message):
                self.pendingSocialLogin = nil
                needsTwoFactor = false
                errorMessage = message
            }
        } catch {
            if let apiError = error as? PlannerAPIError,
               case .twoFactorRequired = apiError {
                needsTwoFactor = true
                errorMessage = verificationCode.isEmpty
                    ? nil
                    : loginErrorDescription(for: error)
            } else {
                self.pendingSocialLogin = nil
                needsTwoFactor = false
                errorMessage = loginErrorDescription(for: error)
            }
        }
    }

    private func completeNativePasskeyTwoFactor() async {
        guard let pendingPasskeyLoginTicket else { return }
        do {
            let session = try await api.completeNativePasskeyTwoFactor(
                loginTicket: pendingPasskeyLoginTicket,
                code: useRecoveryCode ? nil : verificationCode,
                recoveryCode: useRecoveryCode ? verificationCode : nil
            )
            self.pendingPasskeyLoginTicket = nil
            needsTwoFactor = false
            try onLogin(session)
        } catch let error as PlannerAPIError {
            if case .twoFactorRequired = error {
                errorMessage = loginErrorDescription(for: error)
            } else {
                self.pendingPasskeyLoginTicket = nil
                needsTwoFactor = false
                errorMessage = loginErrorDescription(for: error)
            }
        } catch {
            self.pendingPasskeyLoginTicket = nil
            needsTwoFactor = false
            errorMessage = loginErrorDescription(for: error)
        }
    }

    private func signIn() {
        isLoading = true
        errorMessage = nil
        Task {
            defer { isLoading = false }
            if pendingPasskeyLoginTicket != nil {
                await completeNativePasskeyTwoFactor()
                return
            }
            if pendingSocialLogin != nil {
                await completeSocialSignIn()
                return
            }
            do {
                let session = try await api.login(
                    email: email,
                    password: password,
                    code: useRecoveryCode || verificationCode.isEmpty ? nil : verificationCode,
                    recoveryCode: useRecoveryCode && !verificationCode.isEmpty
                        ? verificationCode
                        : nil
                )
                try onLogin(session)
            } catch let error as PlannerAPIError {
                if case .twoFactorRequired = error {
                    needsTwoFactor = true
                }
                errorMessage = loginErrorDescription(for: error)
            } catch {
                errorMessage = loginErrorDescription(for: error)
            }
        }
    }

    private func loginErrorDescription(for error: Error) -> String {
        let description = error.localizedDescription
        guard ProcessInfo.processInfo.arguments.contains("--uitesting-reset-session") else {
            return description
        }

        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else {
            return description
        }

        let host = PlannerAPI.baseURL.host ?? "unknown"
        return "\(description) [\(nsError.domain) \(nsError.code); host \(host)]"
    }
}

private struct PendingSocialLogin {
    let provider: String
    let idToken: String
    let nonce: String
}

private struct ProjectsView: View {
    let session: PlannerSession
    let isVisible: Bool
    let onSelectTab: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var search = ""
    @State private var projects: [PlannerProject] = []
    @State private var projectPath: [Int] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isCreatingProject = false
    @State private var refreshID = 0
    @State private var detailsRefreshID = 0
    @State private var hasEstablishedProjectRealtime = false
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false
    private let api = PlannerAPI()

    init(
        session: PlannerSession,
        isVisible: Bool,
        onSelectTab: @escaping (String) -> Void = { _ in }
    ) {
        self.session = session
        self.isVisible = isVisible
        self.onSelectTab = onSelectTab
    }

    private var selectedCompanyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var selectedCompany: PlannerCompany? {
        session.companies.first { $0.id == selectedCompanyID }
    }

    private var selectedProjectID: Int? {
        projectPath.last
    }

    var body: some View {
        NavigationStack(path: $projectPath) {
            VStack(spacing: 12) {
                HStack(spacing: 4) {
                    PlannerInlineSearchField(
                        prompt: "Search projects",
                        text: $search,
                        accessibilityIdentifier: "projects.search"
                    )
                    .frame(maxWidth: .infinity)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                    }

                    Button {
                        isCreatingProject = true
                    } label: {
                        PlannerAddIcon()
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create project")
                    .accessibilityIdentifier("projects.create")
                    .disabled(selectedCompanyID == nil)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
                .padding(.vertical, 8)

                if session.companies.count > 1 {
                    companyHeader
                }

                if isLoading && projects.isEmpty {
                    ProgressView("Loading projects…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, projects.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load projects", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(LocalizedStringKey(errorMessage))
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
                                Text(LocalizedStringKey(errorMessage))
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
            .safeAreaInset(edge: .top, spacing: 0) {
                PlannerAppHeader(
                    title: Text("Projects"),
                    company: selectedCompany,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab
                ) {
                    EmptyView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Int.self) { projectID in
                ProjectDetailsView(
                    api: api,
                    session: session,
                    companyID: selectedCompanyID,
                    projectID: projectID,
                    realtimeRefreshID: detailsRefreshID,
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
                Text(LocalizedStringKey(conflictMessage))
            }
            .background(PlannerPalette.background(for: colorScheme))
            .task(id: "\(selectedCompanyID ?? 0):\(search):\(refreshID)") {
                if !search.isEmpty {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                guard !Task.isCancelled else { return }
                await loadProjects()
            }
            .task(id: "\(selectedCompanyID ?? 0):\(isVisible):\(scenePhase == .active)") {
                guard isVisible,
                      scenePhase == .active,
                      let companyID = selectedCompanyID,
                      let url = PlannerCalendarRealtimeConfiguration.currentURL() else {
                    return
                }
                if hasEstablishedProjectRealtime {
                    refreshID += 1
                    detailsRefreshID += 1
                } else {
                    hasEstablishedProjectRealtime = true
                }
                await listenForProjectChanges(url: url) { change in
                    await applyProjectChange(change, companyID: companyID)
                }
            }
        }
    }

    private var companyHeader: some View {
        HStack(spacing: 6) {
            PlannerCompanyLogo(company: selectedCompany)
            if let selectedCompany {
                Text(verbatim: selectedCompany.name)
            } else {
                Text("Select company")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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

    @MainActor
    private func applyProjectChange(
        _ change: PlannerProjectBroadcastChange?,
        companyID: Int
    ) async {
        guard selectedCompanyID == companyID else { return }
        guard let change else {
            refreshID += 1
            detailsRefreshID += 1
            return
        }

        if change.action == .deleted {
            projects.removeAll { $0.id == change.projectID }
            if selectedProjectID == change.projectID {
                detailsRefreshID += 1
            }
            errorMessage = nil
            return
        }

        do {
            let details = try await api.getProjectDetails(
                session: session,
                companyID: companyID,
                projectID: change.projectID
            )
            guard selectedCompanyID == companyID else { return }
            let updatedProject = PlannerProject(details: details)
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            projects.removeAll { $0.id == change.projectID }
            if matchesProjectSearch(updatedProject, query: query) {
                projects.append(updatedProject)
                projects.sort {
                    if $0.projectNumber == $1.projectNumber {
                        return $0.id > $1.id
                    }
                    return $0.projectNumber > $1.projectNumber
                }
            }
            if selectedProjectID == change.projectID {
                detailsRefreshID += 1
            }
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func matchesProjectSearch(_ project: PlannerProject, query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return [
            String(project.projectNumber),
            project.product,
            project.title,
            project.accountName
        ]
        .compactMap { $0 }
        .contains { $0.localizedCaseInsensitiveContains(query) }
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

    private var statusLabel: LocalizedStringKey {
        project.isConfirmed ? "Confirmed" : "Unconfirmed"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                if let title = project.title ?? project.product {
                    Text(verbatim: title)
                        .font(.headline)
                        .lineLimit(1)
                } else {
                    Text("Untitled project")
                        .font(.headline)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(statusLabel)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(statusColor, in: Capsule())
                    .foregroundStyle(statusTextColor)
            }
            if let product = project.product {
                Text("Project #\(String(project.projectNumber)) · \(product)")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("Project #\(String(project.projectNumber))")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack {
                if let accountName = project.accountName {
                    Text(verbatim: accountName)
                        .lineLimit(1)
                } else {
                    Text("No account")
                        .lineLimit(1)
                }
                Spacer()
                if let created = PlannerDateFormatting.displayDate(project.created, locale: locale) {
                    Text(created)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        Image(systemName: "chevron.right")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }
}
