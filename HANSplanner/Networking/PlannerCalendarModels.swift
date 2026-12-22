import Foundation

enum PlannerCalendarEventAppearance: Equatable {
    case invoiced
    case option
    case completed
    case createdToday
    case scheduled
    case agenda
    case sharedAgenda
    case maintenance
    case employee
    case employeeAbsence
    case employeeBirthday
    case deleted
}

private func plannerCalendarDurationMinutes(_ value: String?) -> Int {
    guard let value else { return 0 }
    let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = trimmedValue.split(separator: ":")
    let minutes: Double?
    if parts.count == 2 || parts.count == 3 {
        guard let hours = Double(parts[0]), let minutePart = Double(parts[1]) else { return 0 }
        minutes = hours * 60 + minutePart
    } else {
        minutes = Double(trimmedValue)
    }
    guard let minutes,
          minutes.isFinite,
          minutes >= 0,
          minutes < Double(Int.max) else {
        return 0
    }
    return Int(minutes)
}

struct PlannerCalendarOperatorChoice: Decodable, Identifiable, Hashable {
    let value: String
    let label: String

    var id: String { value }
}

struct PlannerCalendarOperatorChoicesReply: Decodable {
    let operators: [PlannerCalendarOperatorChoice]
}

struct PlannerCalendarProjectMediaItem: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String
    let extensionName: String?
    let sizeBytes: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case displayTitle = "display_title"
        case filename
        case originalFilename = "original_filename"
        case extensionName = "extension"
        case size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleIntIfPresent(forKey: .id) ?? 0
        let names = [
            try container.decodeFlexibleStringIfPresent(forKey: .displayTitle),
            try container.decodeFlexibleStringIfPresent(forKey: .filename),
            try container.decodeFlexibleStringIfPresent(forKey: .originalFilename)
        ]
        title = names.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "File \(id)"
        extensionName = try container.decodeFlexibleStringIfPresent(forKey: .extensionName)
        sizeBytes = try container.decodeFlexibleIntIfPresent(forKey: .size).flatMap { $0 > 0 ? $0 : nil }
    }
}

struct PlannerCalendarProjectMediaReply: Decodable {
    let items: [PlannerCalendarProjectMediaItem]
}

struct PlannerCalendarEmailReply: Decodable {
    let success: Bool?
    let message: String?
}

struct PlannerCalendarEvent: Decodable, Identifiable {
    private struct ResourceSummary: Decodable {
        let id: Int?
        let name: String?
        let category: Int?
        let birthday: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case category
            case birthday
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name)
                category = try container.decodeFlexibleIntIfPresent(forKey: .category)
                birthday = try container.decodeFlexibleStringIfPresent(forKey: .birthday)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
                category = nil
                birthday = nil
            } else {
                throw DecodingError.typeMismatch(
                    ResourceSummary.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a resource object or array."
                    )
                )
            }
        }
    }

    private struct NamedRelation: Decodable {
        let id: Int?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let title: String?
    let product: String?
    let advertiser: String?
    let bookingNumber: String?
    let projectNumber: String?
    let rateID: Int?
    let start: Date
    let end: Date
    let resourceID: Int?
    let assignedResources: String?
    let resourceName: String?
    let resourceCategory: Int?
    let accountID: Int?
    let accountName: String?
    let agencyName: String?
    let productionCompanyName: String?
    let descriptionText: String?
    let instructions: String?
    let trafficInfo: String?
    let invoiceInfo: String?
    let bookedBy: String?
    let clientPresent: String?
    let bookedOperator: String?
    let createdBy: String?
    let eventType: Int?
    let completed: Bool
    let maintenance: Bool
    let bookingOption: Bool
    let blockOperator: Bool
    let hideRemarks: Bool
    let invoiceStatus: String?
    let created: Date?
    let worktype: Int
    let resourceBirthday: Date?
    let bookedOperatorID: Int?
    let enabled: Bool
    let updatedAt: String?
    let leadTimeMinutes: Int
    let bumperTimeMinutes: Int
    let cleanupTimeMinutes: Int
    let projectID: Int?
    let mailTo: String?
    let mailCc: String?
    let mailBcc: String?
    let mailInfo: String?

    var displayTitle: String {
        [title, product, advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Calendar item"
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case product
        case advertiser
        case bookingNumber = "book_nr"
        case projectNumber = "project_nr"
        case rateID = "rate_id"
        case start
        case end
        case resourceID = "resource_id"
        case assignedResources = "resources"
        case resource
        case accountID = "account_id"
        case account
        case agency
        case productionCompany = "production_company"
        case descriptionText = "description"
        case instructions
        case trafficInfo = "traffic_info"
        case invoiceInfo = "invoice_info"
        case bookedBy = "booked_by"
        case clientPresent = "client_present"
        case bookedOperator = "booked_operator"
        case createdBy = "created_by"
        case eventType = "type"
        case completed
        case maintenance
        case bookingOption = "option"
        case blockOperator = "block_operator"
        case hideRemarks = "hide"
        case invoiceStatus = "invoice_status"
        case created
        case worktype
        case bookedOperatorID = "booked_operator_id"
        case enabled
        case updatedAt = "updated_at"
        case leadtime
        case bumpertime
        case cleanuptime
        case projectID = "project_id"
        case mailTo = "mail_to"
        case mailCc = "mail_cc"
        case mailBcc = "mail_bcc"
        case mailInfo = "mail_info"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        eventType = try container.decodeFlexibleIntIfPresent(forKey: .eventType)
        id = try container.decodeCalendarEventID(
            forKey: .id,
            isOperatorDuplicate: eventType == 0
        )
        title = try container.decodeFlexibleStringIfPresent(forKey: .title)
        product = try container.decodeFlexibleStringIfPresent(forKey: .product)
        advertiser = try container.decodeFlexibleStringIfPresent(forKey: .advertiser)
        bookingNumber = try container.decodeFlexibleStringIfPresent(forKey: .bookingNumber)
        projectNumber = try container.decodeFlexibleStringIfPresent(forKey: .projectNumber)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        start = try decodePlannerCalendarDate(container, forKey: .start)
        end = try decodePlannerCalendarDate(container, forKey: .end)
        let resource = try container.decodeIfPresent(ResourceSummary.self, forKey: .resource)
        resourceID = try container.decodeFlexibleIntIfPresent(forKey: .resourceID) ?? resource?.id
        assignedResources = try container.decodeFlexibleStringIfPresent(forKey: .assignedResources)
        resourceName = resource?.name
        resourceCategory = resource?.category
        let account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID) ?? account?.id
        accountName = account?.name
        agencyName = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)?.name
        productionCompanyName = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )?.name
        descriptionText = try container.decodeFlexibleStringIfPresent(forKey: .descriptionText)
        instructions = try container.decodeFlexibleStringIfPresent(forKey: .instructions)
        trafficInfo = try container.decodeFlexibleStringIfPresent(forKey: .trafficInfo)
        invoiceInfo = try container.decodeFlexibleStringIfPresent(forKey: .invoiceInfo)
        bookedBy = try container.decodeFlexibleStringIfPresent(forKey: .bookedBy)
        clientPresent = try container.decodeFlexibleStringIfPresent(forKey: .clientPresent)
        bookedOperator = try container.decodeFlexibleStringIfPresent(forKey: .bookedOperator)
        createdBy = try container.decodeFlexibleStringIfPresent(forKey: .createdBy)
        completed = try container.decodeFlexibleBoolIfPresent(forKey: .completed) ?? false
        maintenance = try container.decodeFlexibleBoolIfPresent(forKey: .maintenance) ?? false
        bookingOption = try container.decodeFlexibleBoolIfPresent(forKey: .bookingOption) ?? false
        blockOperator = try container.decodeFlexibleBoolIfPresent(forKey: .blockOperator) ?? false
        hideRemarks = try container.decodeFlexibleBoolIfPresent(forKey: .hideRemarks) ?? false
        invoiceStatus = try container.decodeFlexibleStringIfPresent(forKey: .invoiceStatus)
        created = try decodeOptionalPlannerCalendarDate(container, forKey: .created)
        worktype = try container.decodeFlexibleIntIfPresent(forKey: .worktype) ?? 0
        resourceBirthday = resource?.birthday.flatMap(plannerCalendarDate)
        bookedOperatorID = try container.decodeFlexibleIntIfPresent(forKey: .bookedOperatorID)
        enabled = try container.decodeFlexibleBoolIfPresent(forKey: .enabled) ?? true
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        leadTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .leadtime)
        )
        bumperTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .bumpertime)
        )
        cleanupTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .cleanuptime)
        )
        projectID = try container.decodeFlexibleIntIfPresent(forKey: .projectID)
        mailTo = Self.decodeMailText(container, forKey: .mailTo)
        mailCc = Self.decodeMailText(container, forKey: .mailCc)
        mailBcc = Self.decodeMailText(container, forKey: .mailBcc)
        mailInfo = Self.decodeMailText(container, forKey: .mailInfo)
    }

    /// Mail fields may arrive as a plain string, a string array, or a JSON-array string.
    private static func decodeMailText(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let text = try? container.decodeIfPresent(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("["),
               let data = trimmed.data(using: .utf8),
               let values = try? JSONSerialization.jsonObject(with: data) as? [String] {
                return values.joined(separator: ", ")
            }
            return text
        }
        if let values = try? container.decodeIfPresent([String].self, forKey: key) {
            return values.joined(separator: ", ")
        }
        return nil
    }

    var assignedResourceIDs: Set<Int> {
        var ids = Set([resourceID].compactMap { $0 })
        let additionalIDs = (assignedResources ?? "")
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        ids.formUnion(additionalIDs)
        return ids
    }

    var plainInstructions: String? {
        plainText(instructions)
    }

    var plainTrafficInfo: String? {
        plainText(trafficInfo)
    }

    var plainInvoiceInfo: String? {
        plainText(invoiceInfo)
    }

    private func plainText(_ value: String?) -> String? {
        guard let value else { return nil }
        let text = plannerPlainCalendarText(value)
        return text.isEmpty ? nil : text
    }

    var displayBookingTitle: String {
        let eventTitle = [title, product, advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " / ")
        let bookingReference = bookingNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "B#\(number)"
        }
        let projectReference = projectNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "P#\(number)"
        }
        let mainTitle = eventTitle.isEmpty ? (bookingReference ?? "Calendar item") : eventTitle
        let additionalBookingReference = eventTitle.isEmpty ? nil : bookingReference
        return ([mainTitle, additionalBookingReference, projectReference]
            .compactMap { $0 })
            .joined(separator: " ")
    }

    var timelineTitle: String? {
        switch eventType ?? -1 {
        case 1:
            return displayBookingTitle
        case 2, 3, 5:
            return nil
        default:
            return displayTitle
        }
    }

    var timelineDetail: String? {
        switch eventType ?? -1 {
        case 1:
            return accountName
        case 2:
            return plainInstructions ?? "Calendar item"
        case 3:
            let name = resourceName ?? "Calendar item"
            let status: String?
            if let resourceBirthday, plannerCalendarDatesShareMonthAndDay(resourceBirthday, start) {
                status = "Birthday"
            } else {
                switch worktype {
                case 0: status = nil
                case 1: status = "Vacation"
                case 2: status = "Ill"
                default: status = "Other"
                }
            }
            return status.map { "\(name) · \($0)" } ?? name
        case 5:
            return displayBookingTitle
        default:
            return descriptionText
        }
    }

    var detailsTitle: String {
        switch eventType ?? -1 {
        case 1, 5:
            return displayBookingTitle
        case 3:
            return resourceName ?? displayTitle
        default:
            return displayTitle
        }
    }

    func calendarAppearance(today: Date) -> PlannerCalendarEventAppearance? {
        guard enabled else { return .deleted }
        switch eventType ?? -1 {
        case 1, 5:
            if let invoiceStatus, invoiceStatus != "not_invoiced" { return .invoiced }
            if bookingOption && !completed { return .option }
            if completed { return .completed }
            if let created, Calendar.current.isDate(created, inSameDayAs: today) { return .createdToday }
            return .scheduled
        case 2:
            if maintenance { return .maintenance }
            if (assignedResources ?? "").contains(",") { return .sharedAgenda }
            return .agenda
        case 3:
            if let resourceBirthday, plannerCalendarDatesShareMonthAndDay(resourceBirthday, start) {
                return .employeeBirthday
            }
            return worktype == 0 ? .employee : .employeeAbsence
        default:
            return nil
        }
    }

    func calendarStatusText(today: Date) -> String {
        guard let appearance = calendarAppearance(today: today) else {
            return "Scheduled"
        }
        switch appearance {
        case .invoiced:
            return "Invoiced"
        case .option:
            return "Option"
        case .completed:
            return "Completed"
        case .createdToday:
            return "Created today"
        case .scheduled:
            return "Scheduled"
        case .agenda:
            return "Agenda"
        case .sharedAgenda:
            return "Shared agenda"
        case .maintenance:
            return "Maintenance"
        case .employee:
            return "Employee"
        case .employeeAbsence:
            return "Employee absence"
        case .employeeBirthday:
            return "Birthday"
        case .deleted:
            return "Deleted"
        }
    }
}

struct PlannerCalendarResource: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let category: Int?
    let allowEditing: Bool?
    let checkAvailability: Bool?
    let position: Int?
    let groupKey: String?
    let groupSortKey: String?
    let groupLabel: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case category
        case allowEditing = "allow_editing"
        case checkAvailability = "check_availability"
        case position
        case groupKey = "group_key"
        case groupSortKey = "group_sort_key"
        case groupLabel = "group_label"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeFlexibleStringIfPresent(forKey: .name)
        name = decodedName ?? "Resource \(id)"
        nameIsFallback = decodedName == nil
        category = try container.decodeFlexibleIntIfPresent(forKey: .category)
        allowEditing = try container.decodeFlexibleBoolIfPresent(forKey: .allowEditing)
        checkAvailability = try container.decodeFlexibleBoolIfPresent(forKey: .checkAvailability)
        position = try container.decodeFlexibleIntIfPresent(forKey: .position)
        groupKey = try container.decodeFlexibleStringIfPresent(forKey: .groupKey)
        groupSortKey = try container.decodeFlexibleStringIfPresent(forKey: .groupSortKey)
        groupLabel = try container.decodeFlexibleStringIfPresent(forKey: .groupLabel)
    }
}

func plannerCalendarEmployeeEventRequestFields(
    event: PlannerCalendarEvent?,
    start: Date,
    end: Date,
    resourceID: Int,
    worktype: Int
) -> [String: Any] {
    let startText = PlannerAPI.apiDateString(start)
    let endText = PlannerAPI.apiDateString(end)
    return [
        "type": 3,
        "resource_id": resourceID,
        "resources": String(resourceID),
        "booked_start": startText,
        "booked_end": endText,
        "org_booked_start": event.map { PlannerAPI.apiDateString($0.start) } ?? startText,
        "org_booked_end": event.map { PlannerAPI.apiDateString($0.end) } ?? endText,
        "worktype": worktype
    ]
}

struct PlannerCalendarEventsEnvelope: Decodable {
    let events: [PlannerCalendarEvent]

    private enum CodingKeys: String, CodingKey {
        case data
        case events
    }

    init(from decoder: Decoder) throws {
        if (try? decoder.unkeyedContainer()) != nil {
            let container = try decoder.singleValueContainer()
            events = try container.decode([PlannerCalendarEvent].self)
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let events = try? container.decode([PlannerCalendarEvent].self, forKey: .data) {
            self.events = events
            return
        }
        if let events = try? container.decode([PlannerCalendarEvent].self, forKey: .events) {
            self.events = events
            return
        }
        if let nested = try? container.decode(Self.self, forKey: .data) {
            self.events = nested.events
            return
        }
        throw DecodingError.typeMismatch(
            [PlannerCalendarEvent].self,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Expected a Calendar event array or data/events envelope."
            )
        )
    }
}

private func decodePlannerCalendarDate<Key: CodingKey>(
    _ container: KeyedDecodingContainer<Key>,
    forKey key: Key
) throws -> Date {
    guard let value = try container.decodeFlexibleStringIfPresent(forKey: key) else {
        throw DecodingError.valueNotFound(
            Date.self,
            DecodingError.Context(
                codingPath: container.codingPath + [key],
                debugDescription: "Expected an ISO-8601 date string."
            )
        )
    }

    let pattern = #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?(?:Z|[+-]\d{2}:\d{2})$"#
    guard value.range(of: pattern, options: .regularExpression) != nil else {
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "Expected an ISO-8601 datetime with milliseconds or seconds and an explicit offset."
        )
    }

    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "yyyy-MM-dd'T'HH:mm:ssXXX"] {
        formatter.dateFormat = format
        if let date = formatter.date(from: value) {
            return date
        }
    }

    throw DecodingError.dataCorruptedError(
        forKey: key,
        in: container,
        debugDescription: "Expected an ISO-8601 date string."
    )
}

private func decodeOptionalPlannerCalendarDate<Key: CodingKey>(
    _ container: KeyedDecodingContainer<Key>,
    forKey key: Key
) throws -> Date? {
    guard let value = try container.decodeFlexibleStringIfPresent(forKey: key) else {
        return nil
    }
    return plannerCalendarDate(value)
}

private func plannerCalendarDate(_ value: String) -> Date? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    if value.range(
        of: #"^\d{4}-\d{2}-\d{2}(?: \d{2}:\d{2}:\d{2})?$"#,
        options: .regularExpression
    ) != nil {
        formatter.timeZone = .current
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) {
                return date
            }
        }
        return nil
    }
    guard value.range(
        of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?(?:Z|[+-]\d{2}:\d{2})$"#,
        options: .regularExpression
    ) != nil else {
        return nil
    }
    for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "yyyy-MM-dd'T'HH:mm:ssXXX"] {
        formatter.dateFormat = format
        if let date = formatter.date(from: value) {
            return date
        }
    }
    return nil
}

private func plannerPlainCalendarText(_ value: String) -> String {
    let breaks = value.replacingOccurrences(
        of: #"(?i)<br\s*/?>|</(?:p|div|li)\s*>"#,
        with: "\n",
        options: .regularExpression
    )
    let withoutTags = breaks.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
    let decoded = withoutTags
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .replacingOccurrences(of: "&amp;", with: "&")
        .replacingOccurrences(of: "&lt;", with: "<")
        .replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&quot;", with: "\"")
        .replacingOccurrences(of: "&#39;", with: "'")
    return decoded
        .components(separatedBy: .newlines)
        .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        .joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func plannerCalendarDatesShareMonthAndDay(_ lhs: Date, _ rhs: Date) -> Bool {
    let calendar = Calendar.current
    return calendar.component(.month, from: lhs) == calendar.component(.month, from: rhs)
        && calendar.component(.day, from: lhs) == calendar.component(.day, from: rhs)
}

