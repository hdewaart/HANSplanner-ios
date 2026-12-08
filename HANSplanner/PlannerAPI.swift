import Foundation

struct PlannerSession: Decodable {
    let token: String
    let tokenType: String
    let companies: [PlannerCompany]
    let activeCompany: PlannerCompany?

    enum CodingKeys: String, CodingKey {
        case token
        case tokenType = "token_type"
        case companies
        case activeCompany = "active_company"
    }
}

struct PlannerCompany: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let shortName: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
    }
}

struct PlannerProjectPage: Decodable {
    let data: [PlannerProject]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }
}

struct PlannerProject: Decodable, Identifiable {
    struct Account: Decodable {
        let name: String?
    }

    let id: Int
    let projectNumber: Int
    let created: String?
    let dueDate: String?
    let product: String?
    let title: String?
    let account: Account?
    let status: Int?

    var accountName: String? { account?.name }
    var displayTitle: String { title ?? product ?? "Untitled project" }
    var isConfirmed: Bool { status == 1 }

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case created
        case dueDate = "due_date"
        case product
        case title
        case account
        case status
    }
}

enum PlannerAPIError: LocalizedError {
    case invalidResponse
    case requestFailed(String)
    case twoFactorRequired(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The server returned an unexpected response."
        case let .requestFailed(message), let .twoFactorRequired(message):
            return message
        }
    }
}

struct PlannerAPI {
    private let baseURL = URL(string: "https://dev.hansplanner.com")!
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func login(email: String, password: String, code: String?) async throws -> PlannerSession {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/login"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var body: [String: String] = [
            "email": email,
            "password": password,
            "device_name": "iOS"
        ]
        if let code, !code.isEmpty {
            body["code"] = code
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func getProjects(
        session: PlannerSession,
        companyID: Int,
        search: String
    ) async throws -> PlannerProjectPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/projects",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: "1")
                ]
            )
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    private func makeURL(
        path: String,
        queryItems: [URLQueryItem] = []
    ) throws -> URL {
        guard var components = URLComponents(
            url: baseURL,
            resolvingAgainstBaseURL: false
        ) else {
            throw PlannerAPIError.invalidResponse
        }
        components.path += "/" + path
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else {
            throw PlannerAPIError.invalidResponse
        }
        return url
    }

    private func perform<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse
        }
        guard (200..<300).contains(response.statusCode) else {
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let message = payload?["message"] as? String
                ?? "Request failed (HTTP \(response.statusCode))."
            let errors = payload?["errors"] as? [String: Any]
            let messageLowercased = message.lowercased()
            let needsTwoFactor = errors?["code"] != nil
                || errors?["recovery_code"] != nil
                || payload?["requires_two_factor"] as? Bool == true
                || payload?["two_factor_required"] as? Bool == true
                || messageLowercased.contains("two-factor")
                || messageLowercased.contains("two factor")
            if needsTwoFactor {
                throw PlannerAPIError.twoFactorRequired(message)
            }
            throw PlannerAPIError.requestFailed(message)
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw PlannerAPIError.invalidResponse
        }
    }
}
