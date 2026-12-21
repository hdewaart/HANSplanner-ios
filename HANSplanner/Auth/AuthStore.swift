import Combine
import Foundation

@MainActor
final class AuthStore: ObservableObject {
    @Published private(set) var session: PlannerSession?
    @Published private(set) var loadError: String?

    private let secureStore: SecureSessionStore

    init(
        secureStore: SecureSessionStore = SecureSessionStore(),
        resetSession: Bool = false,
        ignoreStoredSession: Bool = false
    ) {
        self.secureStore = secureStore
        if resetSession {
            do {
                try secureStore.delete()
            } catch {
                loadError = error.localizedDescription
                return
            }
        }
        guard !ignoreStoredSession else { return }
        do {
            session = try secureStore.load().map(Self.applySelectedCompany)
        } catch {
            loadError = error.localizedDescription
        }
    }

    func save(_ session: PlannerSession, rememberSession: Bool = true) throws {
        if rememberSession {
            try secureStore.save(session)
        } else {
            try secureStore.delete()
        }
        self.session = Self.applySelectedCompany(to: session)
        loadError = nil
    }

    func selectCompany(_ company: PlannerCompany) {
        guard let current = session, current.companies.contains(company) else { return }
        if let user = current.user {
            UserDefaults.standard.set(company.id, forKey: Self.activeCompanyKey(userID: user.id))
        }
        session = PlannerSession(
            token: current.token,
            tokenType: current.tokenType,
            user: current.user,
            companies: current.companies,
            activeCompany: company
        )
    }

    func signOut() throws {
        let revokedSession = session
        try secureStore.delete()
        session = nil
        loadError = nil
        // Revoke the server token best-effort; local sign-out never depends on the network.
        if let revokedSession {
            Task { try? await PlannerAPI().logout(for: revokedSession) }
        }
    }

    private static func activeCompanyKey(userID: Int) -> String {
        "activeCompanyID.\(userID)"
    }

    private static func applySelectedCompany(to session: PlannerSession) -> PlannerSession {
        guard let user = session.user,
              let storedID = UserDefaults.standard.object(
                forKey: Self.activeCompanyKey(userID: user.id)
              ) as? Int,
              let company = session.companies.first(where: { $0.id == storedID })
        else {
            return session
        }
        return PlannerSession(
            token: session.token,
            tokenType: session.tokenType,
            user: session.user,
            companies: session.companies,
            activeCompany: company
        )
    }
}
