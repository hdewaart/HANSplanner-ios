import Foundation

struct PlannerSession: Codable {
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

struct PlannerProjectDetails: Decodable, Identifiable {
    struct NamedRelation: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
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
    let projectNumber: Int
    let status: Int?
    let rateID: Int?
    let fixedPrice: String?
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let account: NamedRelation?
    let agency: NamedRelation?
    let productionCompany: NamedRelation?
    let product: String?
    let title: String?
    let description: String?
    let advertiser: String?
    let instructions: String?
    let created: String?
    let dueDate: String?
    let createdBy: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case status
        case rateID = "rate_id"
        case fixedPrice = "fixed_price"
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case account
        case agency
        case productionCompany = "production_company"
        case product
        case title
        case description
        case advertiser
        case instructions
        case created
        case dueDate = "due_date"
        case createdBy = "created_by"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        fixedPrice = try container.decodeFlexibleStringIfPresent(forKey: .fixedPrice)
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID)
        agencyID = try container.decodeFlexibleIntIfPresent(forKey: .agencyID)
        productionCompanyID = try container.decodeFlexibleIntIfPresent(
            forKey: .productionCompanyID
        )
        account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        agency = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)
        productionCompany = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        advertiser = try container.decodeIfPresent(String.self, forKey: .advertiser)
        instructions = try container.decodeIfPresent(String.self, forKey: .instructions)
        created = try container.decodeFlexibleStringIfPresent(forKey: .created)
        dueDate = try container.decodeFlexibleStringIfPresent(forKey: .dueDate)
        createdBy = try container.decodeIfPresent(String.self, forKey: .createdBy)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

struct PlannerRate: Decodable, Identifiable {
    let id: Int
    let name: String
    let isDefault: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case isDefault = "selected"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        isDefault = try container.decodeFlexibleBoolIfPresent(forKey: .isDefault) ?? false
    }
}

struct PlannerClientPage: Decodable {
    let data: [PlannerClient]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerClient].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClient: Decodable, Identifiable {
    let id: Int
    let name: String
    let relationNumber: Int?
    let address: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let email: String?
    let status: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case email
        case status = "enabled"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Client \(id)"
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }
}

struct PlannerContactSummary: Decodable, Identifiable {
    struct Relation: Decodable {
        let name: String?
    }

    let id: Int
    let name: String
    let function: String?
    let firstName: String?
    let lastName: String?
    let email: String?
    let phone: String?
    let fax: String?
    let mobile: String?
    let privatePhone: String?
    let remarks: String?
    let relationID: Int?
    let status: Int?
    let updatedAt: String?
    let clientName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name = "display_name"
        case firstName = "first_name"
        case lastName = "last_name"
        case function
        case email
        case phone = "phone_nr"
        case fax = "fax_nr"
        case mobile = "mobile_nr"
        case privatePhone = "private_nr"
        case remarks
        case relationID = "relation_id"
        case status = "enabled"
        case updatedAt = "updated_at"
        case relation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Contact \(id)"
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName)
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName)
        function = try container.decodeIfPresent(String.self, forKey: .function)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        fax = try container.decodeIfPresent(String.self, forKey: .fax)
        mobile = try container.decodeIfPresent(String.self, forKey: .mobile)
        privatePhone = try container.decodeIfPresent(String.self, forKey: .privatePhone)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        relationID = try container.decodeFlexibleIntIfPresent(forKey: .relationID)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        clientName = try container.decodeIfPresent(Relation.self, forKey: .relation)?.name
    }
}

struct PlannerCountry: Decodable, Identifiable {
    let code: String
    let name: String
    let currencyCode: String?
    let currencySymbol: String?

    var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case currencyCode = "currency_code"
        case currencySymbol = "symbol"
    }
}

struct PlannerContactPage: Decodable {
    let data: [PlannerContactSummary]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerContactSummary].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClientDetails: Decodable, Identifiable {
    let id: Int
    let name: String
    let relationNumber: Int?
    let address: String?
    let addressExt: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let secondPhone: String?
    let email: String?
    let website: String?
    let remarks: String?
    let invoiceAttention: String?
    let iban: String?
    let taxNumber: String?
    let invoiceEmail: String?
    let postAddress: String?
    let postPostalCode: String?
    let postCity: String?
    let postCountryCode: String?
    let alternateCountryCode: String?
    let alternateCurrencyCode: String?
    let rateID: Int?
    let internalAccount: Bool
    let enabled: Int?
    let updatedAt: String?
    let contacts: [PlannerContactSummary]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case addressExt = "address_ext"
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case secondPhone = "phone_nr2"
        case email
        case website = "url"
        case remarks
        case invoiceAttention = "invoice_attention"
        case iban
        case taxNumber = "tax_nr"
        case invoiceEmail = "invoice_email"
        case postAddress = "post_address"
        case postPostalCode = "post_pcode"
        case postCity = "post_city"
        case postCountryCode = "post_country_code"
        case alternateCountryCode = "alternate_country_code"
        case alternateCurrencyCode = "alternate_currency_code"
        case rateID = "rate_id"
        case internalAccount = "internal_account"
        case enabled
        case updatedAt = "updated_at"
        case contacts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Client \(id)"
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        addressExt = try container.decodeIfPresent(String.self, forKey: .addressExt)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        secondPhone = try container.decodeIfPresent(String.self, forKey: .secondPhone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        website = try container.decodeIfPresent(String.self, forKey: .website)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        invoiceAttention = try container.decodeIfPresent(String.self, forKey: .invoiceAttention)
        iban = try container.decodeIfPresent(String.self, forKey: .iban)
        taxNumber = try container.decodeIfPresent(String.self, forKey: .taxNumber)
        invoiceEmail = try container.decodeIfPresent(String.self, forKey: .invoiceEmail)
        postAddress = try container.decodeIfPresent(String.self, forKey: .postAddress)
        postPostalCode = try container.decodeIfPresent(String.self, forKey: .postPostalCode)
        postCity = try container.decodeIfPresent(String.self, forKey: .postCity)
        postCountryCode = try container.decodeIfPresent(String.self, forKey: .postCountryCode)
        alternateCountryCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCountryCode
        )
        alternateCurrencyCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCurrencyCode
        )
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        internalAccount = try container.decodeFlexibleBoolIfPresent(forKey: .internalAccount) ?? false
        enabled = try container.decodeFlexibleIntIfPresent(forKey: .enabled)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        contacts = try container.decodeIfPresent([PlannerContactSummary].self, forKey: .contacts) ?? []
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

    func decodeCalendarEventID(forKey key: Key, isOperatorDuplicate: Bool) throws -> Int {
        if isOperatorDuplicate,
           let number = try? decode(Double.self, forKey: key),
           number.isFinite,
           let integer = Int(exactly: number.rounded(.towardZero)) {
            return integer
        }
        return try decodeFlexibleInt(forKey: key)
    }

    func decodeFlexibleIntIfPresent(forKey key: Key) throws -> Int? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        return try decodeFlexibleInt(forKey: key)
    }

    func decodeFlexibleStringIfPresent(forKey key: Key) throws -> String? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        if let string = try? decode(String.self, forKey: key) {
            return string
        }
        if let number = try? decode(Int.self, forKey: key) {
            return String(number)
        }
        if let number = try? decode(Double.self, forKey: key) {
            return String(number)
        }
        throw DecodingError.typeMismatch(
            String.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected a string or number."
            )
        )
    }

    func decodeFlexibleBoolIfPresent(forKey key: Key) throws -> Bool? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        if let value = try? decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? decode(Int.self, forKey: key) {
            return value != 0
        }
        if let value = try? decode(String.self, forKey: key) {
            switch value.lowercased() {
            case "1", "true", "yes":
                return true
            case "0", "false", "no":
                return false
            default:
                break
            }
        }
        throw DecodingError.typeMismatch(
            Bool.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected a boolean or boolean-like value."
            )
        )
    }
}

struct PlannerCalendarEvent: Decodable, Identifiable {
    private struct ResourceSummary: Decodable {
        let id: Int?
        let name: String?
        let category: Int?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case category
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name)
                category = try container.decodeFlexibleIntIfPresent(forKey: .category)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
                category = nil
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
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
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
    let start: Date
    let end: Date
    let resourceID: Int?
    let resourceName: String?
    let resourceCategory: Int?
    let accountName: String?
    let descriptionText: String?
    let instructions: String?
    let eventType: Int?
    let completed: Bool
    let maintenance: Bool
    let updatedAt: String?

    var displayTitle: String {
        [title, product, advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Calendar item"
    }

    var displayMetadata: [String] {
        [
            bookingNumber.map { "Booking #\($0)" },
            projectNumber.map { "Project #\($0)" },
            accountName,
            resourceName
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case product
        case advertiser
        case bookingNumber = "book_nr"
        case projectNumber = "project_nr"
        case start
        case end
        case resourceID = "resource_id"
        case resource
        case account
        case descriptionText = "description"
        case instructions
        case eventType = "type"
        case completed
        case maintenance
        case updatedAt = "updated_at"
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
        start = try decodePlannerCalendarDate(container, forKey: .start)
        end = try decodePlannerCalendarDate(container, forKey: .end)
        let resource = try container.decodeIfPresent(ResourceSummary.self, forKey: .resource)
        resourceID = try container.decodeFlexibleIntIfPresent(forKey: .resourceID) ?? resource?.id
        resourceName = resource?.name
        resourceCategory = resource?.category
        accountName = try container.decodeIfPresent(NamedRelation.self, forKey: .account)?.name
        descriptionText = try container.decodeFlexibleStringIfPresent(forKey: .descriptionText)
        instructions = try container.decodeFlexibleStringIfPresent(forKey: .instructions)
        completed = try container.decodeFlexibleBoolIfPresent(forKey: .completed) ?? false
        maintenance = try container.decodeFlexibleBoolIfPresent(forKey: .maintenance) ?? false
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

struct PlannerCalendarResource: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let category: Int?
    let position: Int?
    let groupKey: String?
    let groupSortKey: String?
    let groupLabel: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case category
        case position
        case groupKey = "group_key"
        case groupSortKey = "group_sort_key"
        case groupLabel = "group_label"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decodeFlexibleStringIfPresent(forKey: .name) ?? "Resource \(id)"
        category = try container.decodeFlexibleIntIfPresent(forKey: .category)
        position = try container.decodeFlexibleIntIfPresent(forKey: .position)
        groupKey = try container.decodeFlexibleStringIfPresent(forKey: .groupKey)
        groupSortKey = try container.decodeFlexibleStringIfPresent(forKey: .groupSortKey)
        groupLabel = try container.decodeFlexibleStringIfPresent(forKey: .groupLabel)
    }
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

enum PlannerAPIError: LocalizedError {
    case invalidResponse(String)
    case requestFailed(String)
    case twoFactorRequired(String)
    case conflict(String)

    var errorDescription: String? {
        switch self {
        case let .invalidResponse(details):
            return "Could not read the server response: \(details)"
        case let .requestFailed(message), let .twoFactorRequired(message), let .conflict(message):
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

private struct CountriesEnvelope: Decodable {
    let data: [PlannerCountry]
}

private struct MessageEnvelope: Decodable {
    let message: String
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
    private static let baseURL = URL(string: "https://dev.hansplanner.com")!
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
                ?? "Request failed (HTTP \(response.statusCode))."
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
                throw PlannerAPIError.twoFactorRequired(message)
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
