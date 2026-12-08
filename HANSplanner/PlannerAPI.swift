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

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerProject].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerProject: Decodable, Identifiable {
    struct Account: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
                return
            }
            if (try? decoder.unkeyedContainer()) != nil {
                name = nil
                return
            }
            throw DecodingError.typeMismatch(
                Account.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected an account object or array."
                )
            )
        }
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

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        created = try container.decodeIfPresent(String.self, forKey: .created)
        dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        account = try container.decodeIfPresent(Account.self, forKey: .account)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleInt(forKey key: Key) throws -> Int {
        if let integer = try? decode(Int.self, forKey: key) {
            return integer
        }
        if let string = try? decode(String.self, forKey: key),
           let integer = Int(string) {
            return integer
        }
        throw DecodingError.typeMismatch(
            Int.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected an integer or a numeric string."
            )
        )
    }

    func decodeFlexibleIntIfPresent(forKey key: Key) throws -> Int? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        return try decodeFlexibleInt(forKey: key)
    }
}

enum PlannerAPIError: LocalizedError {
    case invalidResponse(String)
    case requestFailed(String)
    case twoFactorRequired(String)

    var errorDescription: String? {
        switch self {
        case let .invalidResponse(details):
            return "Could not read the server response: \(details)"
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
            throw PlannerAPIError.invalidResponse("The API URL is invalid.")
        }
        components.path += "/" + path
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else {
            throw PlannerAPIError.invalidResponse("The API URL is invalid.")
        }
        return url
    }

    private func perform<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The server response was not HTTP.")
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
        } catch let error as DecodingError {
            throw PlannerAPIError.invalidResponse(describeDecodingError(error))
        } catch {
            throw PlannerAPIError.invalidResponse(error.localizedDescription)
        }
    }

    private func describeDecodingError(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case let .dataCorrupted(value),
             let .keyNotFound(_, value),
             let .typeMismatch(_, value),
             let .valueNotFound(_, value):
            context = value
        @unknown default:
            return error.localizedDescription
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        let location = path.isEmpty ? "response" : path
        return "\(location): \(context.debugDescription)"
    }
}
