import Foundation

enum PlannerAPIError: LocalizedError {
    case invalidResponse(String)
    case requestFailed(String)
    case retryableRequestFailed(String)
    case twoFactorRequired(String)
    case passkeyTwoFactorRequired(String, loginTicket: String)
    case conflict(String)

    var errorDescription: String? {
        switch self {
        case let .invalidResponse(details):
            return "Could not read the server response: \(details)"
        case let .requestFailed(message),
             let .retryableRequestFailed(message),
             let .twoFactorRequired(message),
             let .passkeyTwoFactorRequired(message, _),
             let .conflict(message):
            return message
        }
    }
}

private struct ClientDetailsEnvelope: Decodable {
    let data: PlannerClientDetails
}

private struct ProjectDetailsEnvelope: Decodable {
    let data: PlannerProjectDetails
}

private struct ContactDetailsEnvelope: Decodable {
    let data: PlannerContactSummary
}

private struct MediaLibraryItemEnvelope: Decodable {
    let mediaLibraryItem: PlannerMediaLibraryItem
}

private struct MediaLibraryItemUpdateEnvelope: Decodable {
    let success: Bool
    let mediaLibraryItem: PlannerMediaLibraryItem
}

private struct MediaLibraryRelationsEnvelope: Decodable {
    let data: [PlannerMediaLibraryRelation]
    let currentPage: Int
    let lastPage: Int

    private enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerMediaLibraryRelation].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

private struct AdvertiserSuggestionsEnvelope: Decodable {
    struct Option: Decodable {
        let value: String
    }

    let data: [Option]
}

private struct MediaLibraryFolderEnvelope: Decodable {
    let folder: PlannerMediaLibraryFolder
}

struct PlannerMediaLibraryExport: Decodable {
    let id: Int
    let status: String
    let downloadURL: String?
    let errorMessage: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case status
        case downloadURL = "download_url"
        case errorMessage = "error_message"
    }
}

private struct MediaLibraryExportEnvelope: Decodable {
    let data: PlannerMediaLibraryExport
}

private struct MediaLibraryFolderTreeReply: Decodable {
    let folders: [PlannerMediaLibraryFolder]
}

struct PlannerMediaLibraryShareLink: Decodable, Identifiable {
    let id: Int
    let title: String
    let itemCount: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case itemCount = "item_count"
    }
}

private struct MediaLibraryShareLinksEnvelope: Decodable {
    let items: [PlannerMediaLibraryShareLink]
}

private struct MediaLibraryShareLinkAddReply: Decodable {
    let itemCount: Int

    private enum CodingKeys: String, CodingKey {
        case itemCount = "item_count"
    }
}

private struct MediaLibraryQueuedReply: Decodable {
    let queued: Bool
    let message: String?
}

private struct MediaLibraryMutationReply: Decodable {
    let success: Bool
    let message: String?
}

private struct MediaLibraryBulkDeleteReply: Decodable {
    let count: Int?
    let message: String?
}

private struct MediaLibraryUploadReply: Decodable {
    let success: Bool
    let fileUUID: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case success
        case fileUUID = "file_uuid"
        case message
    }
}

private struct BroadcastChannelAuthorizationEnvelope: Decodable {
    let auth: String
}

private struct CountriesEnvelope: Decodable {
    let data: [PlannerCountry]
}

private struct MessageEnvelope: Decodable {
    let message: String
}

private struct VerificationStatusEnvelope: Decodable {
    let status: String
}

private struct PlannerUserEnvelope: Decodable {
    let user: PlannerUser
}

struct NativeOAuthChallenge: Decodable {
    let clientID: String
    let nonce: String

    enum CodingKeys: String, CodingKey {
        case clientID = "client_id"
        case nonce
    }
}

struct NativePasskeyCredentialDescriptor: Decodable {
    let id: String
}

struct NativePasskeyRequestOptions: Decodable {
    let challenge: String
    let relyingPartyID: String
    let allowedCredentials: [NativePasskeyCredentialDescriptor]?
    let userVerification: String?

    enum CodingKeys: String, CodingKey {
        case challenge
        case relyingPartyID = "rpId"
        case allowedCredentials = "allowCredentials"
        case userVerification
    }
}

struct NativePasskeyLoginOptions: Decodable {
    let challengeID: String
    let options: NativePasskeyRequestOptions

    enum CodingKeys: String, CodingKey {
        case challengeID = "challenge_id"
        case options
    }
}

enum NativeSocialLoginResult {
    case authenticated(PlannerSession)
    case emailConfirmationRequired(String)
}

private struct NativeSocialLoginResponse: Decodable {
    let code: String?
    let message: String?
    let tokenType: String?
    let token: String?
    let user: PlannerUser?
    let companies: [PlannerCompany]?
    let activeCompany: PlannerCompany?

    enum CodingKeys: String, CodingKey {
        case code
        case message
        case tokenType = "token_type"
        case token
        case user
        case companies
        case activeCompany = "active_company"
    }

    func authenticatedSession() throws -> PlannerSession {
        guard let tokenType, let token, let user, let companies, let activeCompany else {
            throw PlannerAPIError.invalidResponse(
                "The server returned an incomplete social sign-in session."
            )
        }
        return PlannerSession(
            token: token,
            tokenType: tokenType,
            user: user,
            companies: companies,
            activeCompany: activeCompany
        )
    }
}

private struct PlannerEventValidationEnvelope: Decodable {
    let status: String
}

private struct ContactMutationEnvelope: Decodable {
    let status: String
    let message: String
}

private struct SavedRecordEnvelope: Decodable {
    struct Data: Decodable {
        let id: Int

        enum CodingKeys: String, CodingKey {
            case id
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decodeFlexibleInt(forKey: .id)
        }
    }

    let data: Data
}

struct PlannerAPI {
    static var baseURL: URL {
        resolveBaseURL(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }

    static func resolveBaseURL(arguments: [String], environment: [String: String]) -> URL {
#if DEBUG
        let useRelease = arguments.contains("--release")
            || environment["HANSPLANNER_USE_RELEASE"] == "true"
        let url = useRelease ? "https://hansplanner.com" : "https://dev.hansplanner.com"
#else
        let url = "https://hansplanner.com"
#endif
        return URL(string: url)!
    }

    private var baseURL: URL { Self.baseURL }
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    static func companyImageURL(filename: String) -> URL {
        baseURL
            .appendingPathComponent("images")
            .appendingPathComponent("company")
            .appendingPathComponent(filename)
    }

    func login(
        email: String,
        password: String,
        code: String?,
        recoveryCode: String? = nil
    ) async throws -> PlannerSession {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/login"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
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
        if let recoveryCode, !recoveryCode.isEmpty {
            body["recovery_code"] = recoveryCode
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func createNativeOAuthChallenge(provider: String) async throws -> NativeOAuthChallenge {
        guard ["google", "microsoft"].contains(provider) else {
            throw PlannerAPIError.requestFailed("Unsupported sign-in provider.")
        }
        var request = URLRequest(
            url: try makeURL(path: "api/v1/auth/\(provider)/challenge")
        )
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await perform(request)
    }

    func loginWithSocialIDToken(
        provider: String,
        idToken: String,
        nonce: String,
        code: String?,
        recoveryCode: String?
    ) async throws -> NativeSocialLoginResult {
        guard ["google", "microsoft"].contains(provider) else {
            throw PlannerAPIError.requestFailed("Unsupported sign-in provider.")
        }
        var request = URLRequest(
            url: try makeURL(path: "api/v1/auth/\(provider)/login")
        )
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var body: [String: String] = [
            "id_token": idToken,
            "nonce": nonce,
            "device_name": "iOS"
        ]
        if let code, !code.isEmpty {
            body["code"] = code
        }
        if let recoveryCode, !recoveryCode.isEmpty {
            body["recovery_code"] = recoveryCode
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let response: NativeSocialLoginResponse = try await perform(request)
        if response.code == "social_email_confirmation_required" {
            return .emailConfirmationRequired(
                response.message ?? "Check your email to finish signing in."
            )
        }
        return .authenticated(try response.authenticatedSession())
    }

    func createNativePasskeyLoginOptions() async throws -> NativePasskeyLoginOptions {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/passkey/options"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await perform(request)
    }

    func loginWithPasskey(
        challengeID: String,
        credentialJSON: String
    ) async throws -> PlannerSession {
        guard let credentialData = credentialJSON.data(using: .utf8),
              let credential = try? JSONSerialization.jsonObject(
                with: credentialData
              ) as? [String: Any] else {
            throw PlannerAPIError.invalidResponse(
                "The passkey provider returned an invalid credential."
            )
        }
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/passkey/login"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "challenge_id": challengeID,
            "device_name": "iOS",
            "credential": credential
        ])
        return try await perform(request)
    }

    func completeNativePasskeyTwoFactor(
        loginTicket: String,
        code: String?,
        recoveryCode: String?
    ) async throws -> PlannerSession {
        var body: [String: String] = [
            "login_ticket": loginTicket,
            "device_name": "iOS"
        ]
        if let code, !code.isEmpty {
            body["code"] = code
        }
        if let recoveryCode, !recoveryCode.isEmpty {
            body["recovery_code"] = recoveryCode
        }
        var request = URLRequest(
            url: try makeURL(path: "api/v1/auth/passkey/two-factor")
        )
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func registerAccount(
        name: String,
        email: String,
        password: String,
        passwordConfirmation: String
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let language = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
        let body = [
            "name": name,
            "email": email,
            "password": password,
            "password_confirmation": passwordConfirmation,
            "browser_timezone": TimeZone.current.identifier,
            "browser_language": language,
            "browser_regional_format": language
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let response: MessageEnvelope = try await perform(request)
        return response.message
    }

    func resendVerificationEmail(for session: PlannerSession) async throws -> String {
        var request = URLRequest(
            url: try makeURL(path: "api/v1/auth/email/verification-notification")
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        let response: VerificationStatusEnvelope = try await perform(request)
        guard response.status == "verification-link-sent" ||
            response.status == "already_verified" else {
            throw PlannerAPIError.invalidResponse(
                "The server returned an unexpected email verification status."
            )
        }
        return response.status
    }

    func logout(for session: PlannerSession) async throws {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/logout"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await self.session.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw PlannerAPIError.requestFailed("The server could not revoke the session.")
        }
    }

    func getCurrentUser(for session: PlannerSession) async throws -> PlannerUser {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/user"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        if let companyID = session.activeCompany?.id {
            request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        }
        let response: PlannerUserEnvelope = try await perform(request)
        return response.user
    }

    func getCalendarEvents(
        session: PlannerSession,
        companyID: Int,
        start: Date,
        end: Date,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "start", value: Self.apiDateString(start)),
                    URLQueryItem(name: "end", value: Self.apiDateString(end)),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func getCalendarEventsByBookingNumber(
        session: PlannerSession,
        companyID: Int,
        bookingNumber: Int,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        guard bookingNumber > 0 else {
            throw PlannerAPIError.requestFailed("Enter a valid booking number.")
        }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "book_nr", value: String(bookingNumber)),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func getCalendarEventsBySearch(
        session: PlannerSession,
        companyID: Int,
        query: String,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            throw PlannerAPIError.requestFailed("Enter a calendar search term.")
        }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "search", value: normalizedQuery),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func saveCalendarAgendaEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent?,
        title: String,
        description: String,
        start: Date,
        end: Date,
        resourceIDs: [Int],
        maintenance: Bool,
        blockOperator: Bool,
        hideRemarks: Bool
    ) async throws {
        if let event, event.eventType != 2 {
            throw PlannerAPIError.requestFailed("Only agenda events can be edited here.")
        }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PlannerAPIError.requestFailed("Enter a title for the Calendar agenda event.")
        }

        var selectedResourceIDs: [Int] = []
        for resourceID in resourceIDs where resourceID > 0 {
            if !selectedResourceIDs.contains(resourceID) {
                selectedResourceIDs.append(resourceID)
            }
        }
        guard let resourceID = selectedResourceIDs.first else {
            throw PlannerAPIError.requestFailed("Select at least one Calendar resource.")
        }

        let payload: [String: Any] = [
            "title": title,
            "description": description,
            "type": 2,
            "resource_id": resourceID,
            "resources": selectedResourceIDs.map(String.init).joined(separator: ","),
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "maintenance": maintenance,
            "block_operator": blockOperator,
            "hide": hideRemarks
        ]
        let requestPayload = try event.map {
            try versionedMutationPayload(
                payload,
                updatedAt: $0.updatedAt,
                recordName: "Calendar agenda event"
            )
        } ?? payload
        let body = try JSONSerialization.data(withJSONObject: requestPayload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event?.id ?? 0)/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The agenda event could not be validated.")
        }

        var saveRequest = URLRequest(
            url: try makeURL(
                path: event.map { "api/v1/planner/events/\($0.id)" } ?? "api/v1/planner/events"
            )
        )
        saveRequest.httpMethod = event == nil ? "POST" : "PUT"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func saveCalendarEmployeeEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent?,
        start: Date,
        end: Date,
        resourceID: Int,
        worktype: Int
    ) async throws {
        if let event, event.eventType != 3 {
            throw PlannerAPIError.requestFailed("Only employee events can be edited here.")
        }
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Select an employee resource.")
        }
        guard (0...3).contains(worktype) else {
            throw PlannerAPIError.requestFailed("Select a valid employee event type.")
        }
        guard end > start else {
            throw PlannerAPIError.requestFailed("The employee event end must be after its start.")
        }

        let payload = plannerCalendarEmployeeEventRequestFields(
            event: event,
            start: start,
            end: end,
            resourceID: resourceID,
            worktype: worktype
        )
        let requestPayload = try event.map {
            try versionedMutationPayload(
                payload,
                updatedAt: $0.updatedAt,
                recordName: "Calendar employee event"
            )
        } ?? payload
        let body = try JSONSerialization.data(withJSONObject: requestPayload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event?.id ?? 0)/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The employee event could not be validated.")
        }

        var saveRequest = URLRequest(
            url: try makeURL(
                path: event.map { "api/v1/planner/events/\($0.id)" } ?? "api/v1/planner/events"
            )
        )
        saveRequest.httpMethod = event == nil ? "POST" : "PUT"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func saveCalendarBookingEvent(
        session: PlannerSession,
        companyID: Int,
        eventType: Int,
        bookingNumber: Int,
        projectNumber: Int,
        projectID: Int?,
        facilityID: Int?,
        resourceID: Int,
        start: Date,
        end: Date,
        title: String,
        product: String,
        advertiser: String,
        description: String,
        option: Bool,
        maintenance: Bool,
        leadTimeMinutes: Int,
        bumperTimeMinutes: Int,
        cleanupTimeMinutes: Int,
        incrementBookingNumber: Bool,
        accountID: Int?,
        agencyID: Int?,
        productionCompanyID: Int?,
        rateID: Int?
    ) async throws {
        guard eventType == 1 || eventType == 5 else {
            throw PlannerAPIError.requestFailed("Choose a room booking or equipment event.")
        }
        guard bookingNumber > 0, projectNumber > 0 else {
            throw PlannerAPIError.requestFailed("Enter valid booking and project numbers.")
        }
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Select a Calendar resource.")
        }
        guard end > start else {
            throw PlannerAPIError.requestFailed("The event end must be after its start.")
        }

        func nullableText(_ value: String) -> Any {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? NSNull() : trimmed
        }

        var payload: [String: Any] = [
            "type": eventType,
            "book_nr": bookingNumber,
            "project_nr": projectNumber,
            "resource_id": resourceID,
            "resources": String(resourceID),
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "title": nullableText(title),
            "product": nullableText(product),
            "advertiser": nullableText(advertiser),
            "description": nullableText(description),
            "option": option,
            "maintenance": maintenance,
            "leadtime": Self.apiDurationString(leadTimeMinutes),
            "bumpertime": Self.apiDurationString(bumperTimeMinutes),
            "cleanuptime": Self.apiDurationString(cleanupTimeMinutes)
        ]
        if let projectID, projectID > 0 {
            payload["project_id"] = projectID
        }
        if let facilityID, facilityID > 0 {
            payload["facility_id"] = facilityID
        }
        if let accountID, accountID > 0 {
            payload["account_id"] = accountID
        }
        if let agencyID, agencyID > 0 {
            payload["agency_id"] = agencyID
        }
        if let productionCompanyID, productionCompanyID > 0 {
            payload["production_company_id"] = productionCompanyID
        }
        if let rateID, rateID > 0 {
            payload["rate_id"] = rateID
        }
        if incrementBookingNumber {
            payload["incrementLastNr"] = true
        }
        let body = try JSONSerialization.data(withJSONObject: payload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/0/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The booking event could not be validated.")
        }

        var saveRequest = URLRequest(url: try makeURL(path: "api/v1/planner/events"))
        saveRequest.httpMethod = "POST"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func updateCalendarEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent,
        start: Date,
        end: Date,
        resourceID: Int? = nil,
        assignedResources: String? = nil
    ) async throws {
        guard let resourceID = resourceID ?? event.resourceID else {
            throw PlannerAPIError.requestFailed("This Calendar item has no resource assignment; reload before changing it.")
        }

        var payload: [String: Any] = [
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "type": event.eventType ?? 0,
            "resource_id": resourceID,
            "resources": assignedResources
                ?? event.assignedResources.flatMap { $0.isEmpty ? nil : $0 }
                ?? String(resourceID),
            "leadtime": Self.apiDurationString(event.leadTimeMinutes),
            "bumpertime": Self.apiDurationString(event.bumperTimeMinutes),
            "cleanuptime": Self.apiDurationString(event.cleanupTimeMinutes)
        ]
        if event.eventType == 3 {
            payload["worktype"] = event.worktype
        }
        if (event.eventType ?? -1) == 1 || (event.eventType ?? -1) == 5 {
            guard let bookingNumber = event.bookingNumber.flatMap({ Int($0) }),
                  bookingNumber > 0,
                  let projectNumber = event.projectNumber.flatMap({ Int($0) }),
                  projectNumber > 0 else {
                throw PlannerAPIError.requestFailed(
                    "This booking is missing a required reference number; reload before changing it."
                )
            }
            payload["book_nr"] = bookingNumber
            payload["project_nr"] = projectNumber
        }
        let body = try versionedMutationPayload(
            payload,
            updatedAt: event.updatedAt,
            recordName: "Calendar item"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/events/\(event.id)"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func deleteCalendarEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: event.updatedAt,
            recordName: "Calendar item"
        )
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event.id)")
        )
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func getCalendarResources(
        session: PlannerSession,
        companyID: Int
    ) async throws -> [PlannerCalendarResource] {
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/resources"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func getCalendarSubFacilities(
        session: PlannerSession,
        companyID: Int,
        resourceID: Int
    ) async throws -> [PlannerFacility] {
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Choose a room before loading facilities.")
        }
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/resources/\(resourceID)/sub-facilities")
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

    func getCalendarBookingChoices(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerBookingChoices {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events/bookings",
                queryItems: [
                    URLQueryItem(name: "search", value: search),
                    URLQueryItem(name: "page", value: String(max(1, page)))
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

    func getCalendarOperatorChoices(
        session: PlannerSession,
        companyID: Int,
        eventID: Int,
        startDate: String?,
        endDate: String?
    ) async throws -> [PlannerCalendarOperatorChoice] {
        var queryItems: [URLQueryItem] = []
        if let startDate { queryItems.append(URLQueryItem(name: "startDate", value: startDate)) }
        if let endDate { queryItems.append(URLQueryItem(name: "endDate", value: endDate)) }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events/\(eventID)/jobs-for-operator/operators",
                queryItems: queryItems
            )
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let reply: PlannerCalendarOperatorChoicesReply = try await perform(request)
        return reply.operators
    }

    func getCalendarProjectMedia(
        session: PlannerSession,
        companyID: Int,
        projectID: Int
    ) async throws -> [PlannerCalendarProjectMediaItem] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/projects/\(projectID)",
            session: session,
            companyID: companyID
        )
        let reply: PlannerCalendarProjectMediaReply = try await perform(request)
        return reply.items
    }

    func sendCalendarEventEmail(
        session: PlannerSession,
        companyID: Int,
        payload: [String: Any]
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/events/send-email"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let reply: PlannerCalendarEmailReply = try await perform(request)
        guard reply.success == true else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The calendar email could not be sent.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
        return reply.message ?? String(
            localized: "The calendar email was sent.",
            locale: PlannerApplicationLanguage.currentLocale
        )
    }

    func getCalendarNextBookingNumber(
        session: PlannerSession,
        companyID: Int
    ) async throws -> Int {
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/bookings/next-number")
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let response: [String: Int] = try await perform(request)
        guard let number = response["book_nr"], number > 0 else {
            throw PlannerAPIError.invalidResponse("The next booking number preview was invalid.")
        }
        return number
    }

    func getProjects(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerProjectPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/projects",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(max(1, page)))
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

    func getProjectDeadlines(
        session: PlannerSession,
        companyID: Int,
        page: Int = 1,
        perPage: Int = 20
    ) async throws -> PlannerProjectDeadlinesPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/projects/deadlines",
                queryItems: [
                    URLQueryItem(name: "page", value: String(max(1, page))),
                    URLQueryItem(name: "per_page", value: String(min(100, max(1, perPage))))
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

    func getProjectDetails(
        session: PlannerSession,
        companyID: Int,
        projectID: Int
    ) async throws -> PlannerProjectDetails {
        var request = URLRequest(url: try makeURL(path: "api/v1/projects/\(projectID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ProjectDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func getRates(session: PlannerSession, companyID: Int) async throws -> [PlannerRate] {
        var request = URLRequest(url: try makeURL(path: "api/v1/rates"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func saveProject(
        session: PlannerSession,
        companyID: Int,
        projectID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws -> Int {
        var body = payload
        if projectID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "project"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: projectID.map { "api/v1/projects/\($0)" } ?? "api/v1/projects"
            )
        )
        request.httpMethod = projectID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: SavedRecordEnvelope = try await perform(request)
        return envelope.data.id
    }

    func deleteProject(
        session: PlannerSession,
        companyID: Int,
        projectID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "project"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/projects/\(projectID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func getMediaLibraryPage(
        session: PlannerSession,
        companyID: Int,
        search: String,
        folderID: Int?,
        page: Int = 1,
        perPage: Int = 30,
        sortOverride: String? = nil,
        sortByOverride: String? = nil,
        sortDirectionOverride: String? = nil,
        foldersInItemOrderOverride: Bool? = nil
    ) async throws -> PlannerMediaLibraryPage {
        var queryItems = [
            URLQueryItem(name: "page", value: String(max(1, page))),
            URLQueryItem(name: "per_page", value: String(max(1, perPage)))
        ]
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "q", value: search))
        }
        if let folderID {
            queryItems.append(URLQueryItem(name: "folder_id", value: String(folderID)))
        }
        if let sortOverride {
            queryItems.append(URLQueryItem(name: "sort", value: sortOverride))
        }
        if let sortByOverride {
            queryItems.append(URLQueryItem(name: "sort_by", value: sortByOverride))
        }
        if let sortDirectionOverride {
            queryItems.append(URLQueryItem(name: "sort_dir", value: sortDirectionOverride))
        }
        if let foldersInItemOrderOverride {
            queryItems.append(
                URLQueryItem(name: "folders_in_item_order", value: foldersInItemOrderOverride ? "1" : "0")
            )
        }
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library",
            queryItems: queryItems,
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func getMediaLibraryShareLinks(
        session: PlannerSession,
        companyID: Int,
        search: String = ""
    ) async throws -> [PlannerMediaLibraryShareLink] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links",
            queryItems: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "sortBy", value: "created_at"),
                URLQueryItem(name: "sortDir", value: "desc"),
                URLQueryItem(name: "search", value: search.trimmingCharacters(in: .whitespacesAndNewlines))
            ],
            session: session,
            companyID: companyID
        )
        let envelope: MediaLibraryShareLinksEnvelope = try await perform(request)
        return envelope.items
    }

    func addMediaLibraryItemsToShareLink(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int,
        itemIDs: [Int]
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/items",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["item_ids": itemIDs])
        let _: MediaLibraryShareLinkAddReply = try await perform(request)
    }

    func getRecentlyDeletedMediaLibraryPage(
        session: PlannerSession,
        companyID: Int,
        page: Int = 1
    ) async throws -> PlannerMediaLibraryRecentlyDeletedPage {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/recently-deleted",
            queryItems: [URLQueryItem(name: "page", value: String(max(1, page)))],
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func restoreMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/restore",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let _: MessageEnvelope = try await perform(request)
    }

    func restoreMediaLibraryItem(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/restore",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let _: MessageEnvelope = try await perform(request)
    }

    func permanentlyDeleteMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/permanently",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: MessageEnvelope = try await perform(request)
    }

    func permanentlyDeleteMediaLibraryItem(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/permanently",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: MessageEnvelope = try await perform(request)
    }

    func createMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        name: String,
        parentFolderID: Int?
    ) async throws -> PlannerMediaLibraryFolder {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["name": name.trimmingCharacters(in: .whitespacesAndNewlines)]
        if let parentFolderID {
            body["parent_id"] = parentFolderID
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: MediaLibraryFolderEnvelope = try await perform(request)
        return envelope.folder
    }

    func renameMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        name: String
    ) async throws -> PlannerMediaLibraryFolder {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        let envelope: MediaLibraryFolderEnvelope = try await perform(request)
        return envelope.folder
    }

    func deleteMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let reply: MediaLibraryMutationReply = try await perform(request)
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    /// Moves the selected items, and the version groups they belong to, to Recently Deleted.
    func deleteMediaLibraryItemsBulk(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        deleteMode: String? = nil
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/bulk-delete",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["item_ids": itemIDs]
        if let deleteMode {
            payload["delete_mode"] = deleteMode
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let reply: MediaLibraryBulkDeleteReply = try await perform(request)
        guard reply.count != nil else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The selected files could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func getMediaLibraryFolderTree(
        session: PlannerSession,
        companyID: Int
    ) async throws -> [PlannerMediaLibraryFolder] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folder-tree",
            session: session,
            companyID: companyID
        )
        let reply: MediaLibraryFolderTreeReply = try await perform(request)
        return reply.folders
    }

    func moveMediaLibraryItems(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        destinationFolderID: Int?
    ) async throws {
        let reply: MediaLibraryMutationReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/move",
            body: [
                "item_ids": itemIDs,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull()
            ],
            session: session,
            companyID: companyID
        )
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The file could not be moved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func moveMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        destinationFolderID: Int?
    ) async throws {
        let reply: MediaLibraryMutationReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/move",
            body: [
                "folder_id": folderID,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull()
            ],
            session: session,
            companyID: companyID
        )
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be moved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    /// Copies run asynchronously on the server; a successful call only means the copy was queued.
    func copyMediaLibraryItems(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        destinationFolderID: Int?,
        copyComments: Bool
    ) async throws {
        let reply: MediaLibraryQueuedReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/copy",
            body: [
                "item_ids": itemIDs,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull(),
                "copy_comments": copyComments
            ],
            session: session,
            companyID: companyID
        )
        guard reply.queued else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The file could not be copied.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func copyMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        destinationFolderID: Int?,
        copyComments: Bool
    ) async throws {
        let reply: MediaLibraryQueuedReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/copy",
            body: [
                "folder_id": folderID,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull(),
                "copy_comments": copyComments
            ],
            session: session,
            companyID: companyID
        )
        guard reply.queued else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be copied.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    private func postMediaLibraryTransfer<Reply: Decodable>(
        path: String,
        body: [String: Any],
        session: PlannerSession,
        companyID: Int
    ) async throws -> Reply {
        var request = try authenticatedMediaLibraryRequest(
            path: path,
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func startMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        folderID: Int?
    ) async throws {
        var body: [String: Any] = [
            "fileUuid": fileUUID,
            "fileName": fileName,
            "fileSize": fileSize
        ]
        if let folderID {
            body["folderId"] = folderID
        }
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/upload-start",
            session: session,
            companyID: companyID,
            body: body
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not start this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func uploadMediaLibraryChunk(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        chunkIndex: Int,
        totalChunks: Int,
        mimeType: String,
        chunk: Data
    ) async throws {
        let boundary = "HANSplanner-\(UUID().uuidString)"
        var body = Data()
        for (name, value) in [
            ("chunkIndex", String(chunkIndex)),
            ("totalChunks", String(totalChunks)),
            ("fileUuid", fileUUID),
            ("fileName", fileName),
            ("fileSize", String(fileSize)),
            ("mimeType", mimeType)
        ] {
            body.append(Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8
            ))
        }
        body.append(Data(
            "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"chunk\"\r\nContent-Type: \(safeMediaLibraryMimeType(mimeType))\r\n\r\n".utf8
        ))
        body.append(chunk)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/upload-chunk",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = body
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not receive a file-upload chunk.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func completeMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        totalChunks: Int,
        mimeType: String
    ) async throws {
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/complete-chunked-upload",
            session: session,
            companyID: companyID,
            body: [
                "fileUuid": fileUUID,
                "fileName": fileName,
                "fileSize": fileSize,
                "totalChunks": totalChunks,
                "mimeType": mimeType
            ]
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success, reply.fileUUID == fileUUID else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not finish this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func saveMediaLibraryUploads(
        session: PlannerSession,
        companyID: Int,
        fileUUIDs: [String],
        folderID: Int?,
        folderPaths: [String] = [],
        versionOf: Int? = nil
    ) async throws -> String {
        var body: [String: Any] = [
            "staged_files": fileUUIDs,
            "tags": ""
        ]
        if let folderID {
            body["folder_id"] = folderID
        }
        if let versionOf {
            body["version_of"] = versionOf
            body["version_source"] = versionOf
        }
        if folderPaths.contains(where: { !$0.isEmpty }) {
            body["folder_paths"] = folderPaths
        }
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library",
            session: session,
            companyID: companyID,
            body: body
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not save the uploaded files.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
        return reply.message ?? String(
            localized: "Files uploaded successfully.",
            locale: PlannerApplicationLanguage.currentLocale
        )
    }

    func cancelMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String
    ) async throws {
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/cancel-upload",
            session: session,
            companyID: companyID,
            body: ["fileUuid": fileUUID]
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not cancel this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func getMediaLibraryDetails(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> PlannerMediaLibraryItem {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)",
            session: session,
            companyID: companyID
        )
        let envelope: MediaLibraryItemEnvelope = try await perform(request)
        return envelope.mediaLibraryItem
    }

    func getMediaLibraryRelations(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> [PlannerMediaLibraryRelation] {
        var currentPage = max(1, page)
        var lastPage = currentPage
        var relations: [PlannerMediaLibraryRelation] = []
        repeat {
            try Task.checkCancellation()
            var request = URLRequest(
                url: try makeURL(
                    path: "api/v1/relations",
                    queryItems: [
                        URLQueryItem(name: "q", value: search),
                        URLQueryItem(name: "page", value: String(currentPage)),
                        URLQueryItem(name: "per_page", value: "100")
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
            let response: MediaLibraryRelationsEnvelope = try await perform(request)
            relations.append(contentsOf: response.data)
            lastPage = response.lastPage
            currentPage = response.currentPage + 1
        } while currentPage <= lastPage
        return relations
    }

    func getMediaLibraryVersions(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> [PlannerMediaLibraryVersion] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/versions",
            session: session,
            companyID: companyID
        )
        let envelope: PlannerMediaLibraryVersionsEnvelope = try await perform(request)
        return envelope.versions
    }

    func setMediaLibraryVersionActive(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/set-active",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        let _: [String: Bool] = try await perform(request)
    }

    func getMediaLibraryComments(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> [PlannerMediaLibraryComment] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments",
            session: session,
            companyID: companyID
        )
        let envelope: PlannerMediaLibraryCommentsEnvelope = try await perform(request)
        return envelope.comments
    }

    func createMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        body: String,
        visibility: String,
        parentID: Int?,
        timeSeconds: Double? = nil,
        annotation: [PlannerMediaLibraryCommentAnnotation] = []
    ) async throws -> PlannerMediaLibraryComment {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "body": body,
            "visibility": visibility
        ]
        if let parentID {
            payload["parent_id"] = parentID
        } else if let timeSeconds {
            payload["time_seconds"] = timeSeconds
        }
        if !annotation.isEmpty {
            payload["annotation"] = annotation.map { shape in
                [
                    "type": shape.type,
                    "color": shape.color,
                    "filled": shape.filled,
                    "points": shape.points.map { ["x": $0.x, "y": $0.y] as [String: Double] }
                ] as [String: Any]
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let envelope: PlannerMediaLibraryCommentEnvelope = try await perform(request)
        return envelope.comment
    }

    func updateMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        commentID: Int,
        body: String? = nil,
        visibility: String? = nil,
        isCompleted: Bool? = nil,
        annotation: [PlannerMediaLibraryCommentAnnotation]? = nil
    ) async throws -> PlannerMediaLibraryComment {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments/\(commentID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [:]
        if let body {
            payload["body"] = body
        }
        if let visibility {
            payload["visibility"] = visibility
        }
        if let isCompleted {
            payload["is_completed"] = isCompleted
        }
        if let annotation {
            payload["annotation"] = annotation.map { shape in
                [
                    "type": shape.type,
                    "color": shape.color,
                    "filled": shape.filled,
                    "points": shape.points.map { ["x": $0.x, "y": $0.y] as [String: Double] }
                ] as [String: Any]
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let envelope: PlannerMediaLibraryCommentEnvelope = try await perform(request)
        return envelope.comment
    }

    func deleteMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        commentID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments/\(commentID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: [String: Int] = try await perform(request)
    }

    func updateMediaLibraryDetails(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        edit: PlannerMediaLibraryEditData
    ) async throws -> PlannerMediaLibraryItem {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/details",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "filename": edit.filename,
            "description": edit.description,
            "title": edit.title,
            "product": edit.product,
            "advertiser": edit.advertiser,
            "project_id": edit.projectID.map { $0 as Any } ?? NSNull(),
            "project_nr": Int(edit.projectNumber).map { $0 as Any } ?? NSNull(),
            "account_id": edit.accountID.map { $0 as Any } ?? NSNull(),
            "agency_id": edit.agencyID.map { $0 as Any } ?? NSNull(),
            "production_company_id": edit.productionCompanyID.map { $0 as Any } ?? NSNull(),
            "display_category": edit.displayCategory.isEmpty ? NSNull() : edit.displayCategory as Any,
            "content": edit.content.isEmpty ? NSNull() : edit.content as Any,
            "status": edit.status.isEmpty ? NSNull() : edit.status as Any,
            "approved_by": edit.approvedBy,
            "broadcasters": edit.broadcasters,
            "exchange": edit.exchange,
            "tag_on": edit.tagOn,
            "comment": edit.comment,
            "tags": edit.tags
        ])

        let envelope: MediaLibraryItemUpdateEnvelope = try await perform(request)
        guard envelope.success else {
            throw PlannerAPIError.invalidResponse(String(
                localized: "The file details could not be saved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
        return envelope.mediaLibraryItem
    }

    func getMediaLibraryPreviewURLBytes(
        _ urlString: String,
        session: PlannerSession,
        companyID: Int?
    ) async -> Data? {
        guard let url = URL(string: urlString, relativeTo: baseURL)?.absoluteURL,
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        if let companyID {
            request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        }
        guard let result = try? await self.session.data(for: request),
              let httpResponse = result.1 as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            return nil
        }
        return result.0
    }

    func getMediaLibraryPreview(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> Data {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "image/*",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file preview response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        return data
    }

    func mediaLibraryPreviewRequest(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        previewSources: [PlannerMediaLibraryPreviewSource] = []
    ) throws -> PlannerMediaLibraryPreviewRequest {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "*/*",
            session: session,
            companyID: companyID
        )
        guard let url = request.url else {
            throw PlannerAPIError.invalidResponse("The file preview URL was invalid.")
        }
        let timelineRequest = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/timeline-preview.vtt",
            accept: "text/vtt",
            session: session,
            companyID: companyID
        )
        guard let timelinePreviewURL = timelineRequest.url else {
            throw PlannerAPIError.invalidResponse("The video timeline preview URL was invalid.")
        }
        return PlannerMediaLibraryPreviewRequest(
            url: url,
            headers: request.allHTTPHeaderFields ?? [:],
            timelinePreviewURL: timelinePreviewURL,
            previewSources: previewSources
        )
    }

    func getMediaLibraryDocumentPreview(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> PlannerMediaLibraryDocumentPreview {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "application/pdf, text/html",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file preview response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if contentType.contains("application/pdf") {
            return .pdf(data)
        }
        if contentType.contains("text/html"), let html = String(data: data, encoding: .utf8) {
            return .html(html)
        }
        throw PlannerAPIError.invalidResponse("The file preview format is not supported.")
    }

    func getMediaLibraryThumbnail(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> Data {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/thumbnail",
            accept: "image/*",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file thumbnail response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        return data
    }

    func downloadMediaLibraryFile(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        filename: String
    ) async throws -> URL {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/download",
            queryItems: [URLQueryItem(name: "download", value: "1")],
            session: session,
            companyID: companyID
        )
        return try await downloadMediaLibraryAsset(
            request,
            fallbackFilename: filename,
            emptyFilenameFallback: "file-\(itemID)"
        )
    }

    func downloadMediaLibraryDerivative(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        method: String,
        params: String?,
        type: String?
    ) async throws -> URL {
        var queryItems = [URLQueryItem(name: "method", value: method)]
        if let params {
            queryItems.append(URLQueryItem(name: "params", value: params))
        }
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/derivative-download",
            queryItems: queryItems,
            accept: "*/*",
            session: session,
            companyID: companyID
        )
        let extensionName = type.flatMap { $0.isEmpty ? nil : $0 } ?? "bin"
        return try await downloadMediaLibraryAsset(
            request,
            fallbackFilename: "file-\(itemID)-\(method)-\(params ?? "derivative").\(extensionName)",
            emptyFilenameFallback: "file-\(itemID)-\(method).\(extensionName)"
        )
    }

    private func downloadMediaLibraryAsset(
        _ request: URLRequest,
        fallbackFilename: String,
        emptyFilenameFallback: String
    ) async throws -> URL {
        let (temporaryURL, response) = try await self.session.download(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file download response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let data = (try? Data(contentsOf: temporaryURL)) ?? Data()
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }

        let suggestedFilename = httpResponse.suggestedFilename ?? fallbackFilename
        let safeFilename = URL(fileURLWithPath: suggestedFilename).lastPathComponent
        let downloadDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HANSplannerDownloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: downloadDirectory,
            withIntermediateDirectories: true
        )
        let destination = downloadDirectory.appendingPathComponent(
            safeFilename.isEmpty ? emptyFilenameFallback : safeFilename
        )
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    /// Queues a server-side zip of the folder tree. Poll `getMediaLibraryExport` until it is ready.
    func queueMediaLibraryFolderExport(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws -> PlannerMediaLibraryExport {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/exports",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let envelope: MediaLibraryExportEnvelope = try await perform(request)
        return envelope.data
    }

    func getMediaLibraryExport(
        session: PlannerSession,
        companyID: Int,
        exportID: Int
    ) async throws -> PlannerMediaLibraryExport {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/exports/\(exportID)",
            session: session,
            companyID: companyID
        )
        let envelope: MediaLibraryExportEnvelope = try await perform(request)
        return envelope.data
    }

    func downloadMediaLibraryExport(
        session: PlannerSession,
        companyID: Int,
        downloadURL: String,
        filename: String
    ) async throws -> URL {
        guard let url = URL(string: downloadURL) else {
            throw PlannerAPIError.invalidResponse("The export download link is invalid.")
        }
        var request = URLRequest(url: url)
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let (temporaryURL, response) = try await self.session.download(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The export download response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let data = (try? Data(contentsOf: temporaryURL)) ?? Data()
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }

        let suggestedFilename = httpResponse.suggestedFilename ?? filename
        let safeFilename = URL(fileURLWithPath: suggestedFilename).lastPathComponent
        let downloadDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HANSplannerDownloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: downloadDirectory,
            withIntermediateDirectories: true
        )
        let destination = downloadDirectory.appendingPathComponent(
            safeFilename.isEmpty ? "folder.zip" : safeFilename
        )
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    func authorizeBroadcastChannel(
        session: PlannerSession,
        companyID: Int,
        channelName: String,
        socketID: String
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/broadcasting/auth"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "channel_name": channelName,
            "socket_id": socketID
        ])
        let envelope: BroadcastChannelAuthorizationEnvelope = try await perform(request)
        return envelope.auth
    }

    private func authenticatedMediaLibraryRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        accept: String = "application/json",
        session: PlannerSession,
        companyID: Int
    ) throws -> URLRequest {
        var request = URLRequest(
            url: try makeURL(path: path, queryItems: queryItems)
        )
        request.httpMethod = "GET"
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return request
    }

    private func authenticatedMediaLibraryUploadRequest(
        path: String,
        session: PlannerSession,
        companyID: Int,
        body: [String: Any]
    ) throws -> URLRequest {
        var request = try authenticatedMediaLibraryRequest(
            path: path,
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func withMediaLibraryUploadRetry<Response>(
        _ operation: () async throws -> Response
    ) async throws -> Response {
        var retries = 0
        while true {
            do {
                return try await operation()
            } catch {
                if error is CancellationError {
                    throw error
                }
                let retryable: Bool
                if let apiError = error as? PlannerAPIError,
                   case .retryableRequestFailed = apiError {
                    retryable = true
                } else if let urlError = error as? URLError {
                    retryable = urlError.code != .cancelled
                } else {
                    retryable = false
                }
                guard retryable, retries < 4 else {
                    throw error
                }
                try await Task.sleep(
                    nanoseconds: UInt64(1_000_000_000 * (1 << retries))
                )
                retries += 1
            }
        }
    }

    private func safeMediaLibraryMimeType(_ mimeType: String) -> String {
        let validMimeType = mimeType.range(
            of: #"^[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+$"#,
            options: .regularExpression
        ) != nil
        return validMimeType ? mimeType : "application/octet-stream"
    }

    private func mediaLibraryRequestFailure(statusCode: Int, data: Data) -> PlannerAPIError {
        let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let message = payload?["message"] as? String
            ?? String(
                localized: "Request failed (HTTP \(statusCode)).",
                locale: PlannerApplicationLanguage.currentLocale
            )
        return .requestFailed(message)
    }

    func getClients(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1,
        perPage: Int = 20
    ) async throws -> PlannerClientPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/relations",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "per_page", value: String(perPage))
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

    func getAdvertiserSuggestions(
        session: PlannerSession,
        companyID: Int,
        search: String,
        limit: Int = 20
    ) async throws -> [String] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/advertisers/find",
                queryItems: [
                    URLQueryItem(name: "search", value: search),
                    URLQueryItem(name: "limit", value: String(min(50, max(1, limit))))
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
        let response: AdvertiserSuggestionsEnvelope = try await perform(request)
        return response.data.map(\.value)
    }

    func getClientDetails(
        session: PlannerSession,
        companyID: Int,
        clientID: Int
    ) async throws -> PlannerClientDetails {
        var request = URLRequest(url: try makeURL(path: "api/v1/relations/\(clientID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ClientDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func getCountries(session: PlannerSession, companyID: Int) async throws -> [PlannerCountry] {
        var request = URLRequest(url: try makeURL(path: "api/v1/countries"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: CountriesEnvelope = try await perform(request)
        return envelope.data
    }

    func getContactFunctionSuggestions(
        session: PlannerSession,
        companyID: Int,
        query: String
    ) async throws -> [String] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/contact-functions",
                queryItems: [URLQueryItem(name: "q", value: query)]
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

    func saveClient(
        session: PlannerSession,
        companyID: Int,
        clientID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws -> Int {
        var body = payload
        if clientID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "client"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: clientID.map { "api/v1/relations/\($0)" } ?? "api/v1/relations"
            )
        )
        request.httpMethod = clientID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: SavedRecordEnvelope = try await perform(request)
        return envelope.data.id
    }

    func deleteClient(
        session: PlannerSession,
        companyID: Int,
        clientID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "client"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/relations/\(clientID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func getContacts(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerContactPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/contacts",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "per_page", value: "20")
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

    func getContactDetails(
        session: PlannerSession,
        companyID: Int,
        contactID: Int
    ) async throws -> PlannerContactSummary {
        var request = URLRequest(url: try makeURL(path: "api/v1/contacts/\(contactID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ContactDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func saveContact(
        session: PlannerSession,
        companyID: Int,
        contactID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws {
        var body = payload
        if contactID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "contact"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: contactID.map { "api/v1/contacts/\($0)" } ?? "api/v1/contacts"
            )
        )
        request.httpMethod = contactID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: ContactMutationEnvelope = try await perform(request)
        guard envelope.status == "success" else {
            throw PlannerAPIError.requestFailed(envelope.message)
        }
    }

    func deleteContact(
        session: PlannerSession,
        companyID: Int,
        contactID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "contact"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/contacts/\(contactID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func versionedMutationPayload(
        _ payload: [String: Any],
        updatedAt: String?,
        recordName: String
    ) throws -> [String: Any] {
        guard let updatedAt else {
            throw PlannerAPIError.requestFailed(
                "The \(recordName) version is missing; reload before mutating it."
            )
        }
        var body = payload
        body["updated_at"] = updatedAt
        return body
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

    static func apiDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        return formatter.string(from: date)
    }

    private static func apiDurationString(_ minutes: Int) -> String {
        let duration = max(0, minutes)
        return String(format: "%02d:%02d", duration / 60, duration % 60)
    }

    private func perform<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The server response was not HTTP.")
        }
        guard (200..<300).contains(response.statusCode) else {
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let errors = payload?["errors"] as? [String: Any]
            let message = payload?["message"] as? String
                ?? validationMessage(errors)
                ?? String(
                    localized: "Request failed (HTTP \(String(response.statusCode))).",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            if isConflict(statusCode: response.statusCode, payload: payload) {
                throw PlannerAPIError.conflict(formatBackendMessage(message))
            }
            let messageLowercased = message.lowercased()
            let needsTwoFactor = errors?["code"] != nil
                || errors?["recovery_code"] != nil
                || payload?["requires_two_factor"] as? Bool == true
                || payload?["two_factor_required"] as? Bool == true
                || messageLowercased.contains("two-factor")
                || messageLowercased.contains("two factor")
            if needsTwoFactor {
                if let loginTicket = payload?["login_ticket"] as? String,
                   !loginTicket.isEmpty {
                    throw PlannerAPIError.passkeyTwoFactorRequired(
                        message,
                        loginTicket: loginTicket
                    )
                }
                throw PlannerAPIError.twoFactorRequired(message)
            }
            if response.statusCode == 408
                || response.statusCode == 429
                || response.statusCode >= 500 {
                throw PlannerAPIError.retryableRequestFailed(message)
            }
            throw PlannerAPIError.requestFailed(message)
        }
        let responsePayload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if isConflict(statusCode: response.statusCode, payload: responsePayload) {
            let message = responsePayload?["message"] as? String
                ?? "This record was changed elsewhere."
            throw PlannerAPIError.conflict(formatBackendMessage(message))
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch let error as DecodingError {
            throw PlannerAPIError.invalidResponse(describeDecodingError(error))
        } catch {
            throw PlannerAPIError.invalidResponse(error.localizedDescription)
        }
    }

    func isConflict(statusCode: Int, payload: [String: Any]?) -> Bool {
        let errors = payload?["errors"] as? [String: Any]
        return payload?["status"] as? String == "conflict"
            || errors?["optimistic_lock"] != nil
            || (statusCode == 409 && errors?["updated_at"] != nil)
    }

    func formatBackendMessage(_ message: String) -> String {
        message.replacingOccurrences(
            of: "<br\\s*/?>",
            with: "\n",
            options: .regularExpression
        )
    }

    private func validationMessage(_ errors: [String: Any]?) -> String? {
        guard let errors else { return nil }
        let messages = errors.keys.sorted().flatMap { key -> [String] in
            guard let value = errors[key] else { return [] }
            if let values = value as? [String] {
                return values
            }
            if let value = value as? String {
                return [value]
            }
            return []
        }
        return messages.isEmpty ? nil : messages.joined(separator: "\n")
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
