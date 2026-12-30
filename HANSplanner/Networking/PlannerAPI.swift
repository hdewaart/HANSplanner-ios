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

    var baseURL: URL { Self.baseURL }
    let session: URLSession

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

    func makeURL(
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

    func perform<Response: Decodable>(_ request: URLRequest) async throws -> Response {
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
