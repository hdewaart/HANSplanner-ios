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
            session = try secureStore.load()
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
        self.session = session
        loadError = nil
    }

    func signOut() throws {
        try secureStore.delete()
        session = nil
        loadError = nil
    }
}
