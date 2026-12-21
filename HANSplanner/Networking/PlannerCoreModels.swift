import Foundation

struct PlannerSession: Codable {
    let token: String
    let tokenType: String
    let user: PlannerUser?
    let companies: [PlannerCompany]
    let activeCompany: PlannerCompany?

    enum CodingKeys: String, CodingKey {
        case token
        case tokenType = "token_type"
        case user
        case companies
        case activeCompany = "active_company"
    }
}

struct PlannerUser: Codable {
    let id: Int
    let name: String
    let email: String
    let emailVerified: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case email
        case emailVerified = "email_verified"
    }
}

struct PlannerCompany: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let shortName: String
    let imageFilename: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case imageFilename = "company_image_filename"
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

